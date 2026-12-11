package com.snapmedia.snapmedia;

import android.content.Context;
import android.util.Log;

import java.io.File;
import java.io.IOException;

/**
 * A download that needs two streams: the video-only stream in the task itself, plus its audio-only
 * partner. Both are fetched with the ordinary engine (so ranges, resume, pause and the speed limit
 * all apply), then joined into one MP4 and published as a single file.
 *
 * The user sees one task: progress is the sum of both streams, and the state the service hears
 * about is the mux, not the individual transfers.
 */
public final class MuxDownload implements Download, DownloadEngine.Listener {

    private static final String TAG = "SnapMediaMux";

    private final Context context;
    private final DownloadTask task;
    private final DownloadEngine.Listener listener;

    private volatile Download current;
    private volatile boolean paused;
    private volatile boolean canceled;
    /** Per-stream completion, kept apart from the parent task's state. */
    private volatile boolean videoFinished;
    private volatile boolean audioFinished;
    /** The streams' own byte totals, so the aggregate never overwrites them. */
    private volatile long videoTotal;
    private volatile long audioTotal;

    public MuxDownload(Context context, DownloadTask task, DownloadEngine.Listener listener) {
        this.context = context.getApplicationContext();
        this.task = task;
        this.listener = listener;
    }

    @Override
    public DownloadTask task() {
        return task;
    }

    @Override
    public void pause() {
        paused = true;
        Download running = current;
        if (running != null) {
            running.pause();
        }
    }

    @Override
    public void cancel() {
        canceled = true;
        Download running = current;
        if (running != null) {
            running.cancel();
        }
    }

    @Override
    public void start() {
        try {
            task.deferPublish = true;
            DownloadTask videoTrack = task.video;
            DownloadTask audioTrack = task.audio;
            if (videoTrack == null || audioTrack == null) {
                fail(DownloadError.MUX_FAILED,
                        context.getString(R.string.download_error_mux_missing_audio));
                return;
            }
            videoTrack.temporary = true;
            videoTrack.deferPublish = true;
            audioTrack.temporary = true;
            audioTrack.deferPublish = true;
            if (videoTrack.state == DownloadTask.STATE_DONE) {
                videoFinished = true;
            }
            if (audioTrack.state == DownloadTask.STATE_DONE) {
                audioFinished = true;
            }
            if (!audioFinished && !runTrack(audioTrack, false)) {
                return;
            }
            if (!videoFinished && !runTrack(videoTrack, true)) {
                return;
            }
            if (canceled) {
                cleanupParts();
                task.state = DownloadTask.STATE_CANCELED;
                listener.onState(task);
                return;
            }
            mux();
        } catch (Throwable t) {
            Log.e(TAG, "mux download failed", t);
            fail(DownloadError.UNKNOWN, t.getMessage() == null ? "" : t.getMessage());
        }
    }

    /** Runs one stream to the end. @return true when it finished, false when it stopped. */
    private boolean runTrack(DownloadTask track, boolean isVideo) {
        Download download = isSegmentTrack(track)
                ? new SegmentDownload(context, track, this)
                : new DownloadEngine(context, track, this);
        current = download;
        download.start();
        current = null;
        return isVideo ? videoFinished : audioFinished;
    }

    private boolean isSegmentTrack(DownloadTask track) {
        return !android.text.TextUtils.isEmpty(track.manifestUrl) || !track.segmentUrls.isEmpty();
    }

    private void mux() {
        DownloadTask videoTrack = task.video;
        DownloadTask audioTrack = task.audio;
        if (videoTrack == null || audioTrack == null) {
            fail(DownloadError.MUX_FAILED, context.getString(R.string.download_error_mux_missing_audio));
            return;
        }
        File videoFile = new File(videoTrack.partPath);
        File audioFile = new File(audioTrack.partPath);
        if (!audioFile.exists() || audioFile.length() == 0) {
            // The stream keeps its audio inside the video track after all: nothing to join.
            publishSingle(videoTrack, videoFile);
            return;
        }
        // Ask the files what they actually hold: an HLS segment is "video/mp2t" whether the codec
        // inside is H.264 or not, so the container mime cannot decide this. When the probe cannot
        // read a track, the declared mime is the fallback.
        String[] videoMimes = Mp4Muxer.trackMimes(videoFile);
        String[] audioMimes = Mp4Muxer.trackMimes(audioFile);
        String videoMime = videoMimes[0].isEmpty() ? videoTrack.mime : videoMimes[0];
        String audioMime = audioMimes[0].isEmpty() ? audioTrack.mime : audioMimes[0];
        int mode = MuxPolicy.modeFor(videoMime, videoTrack.extension,
                audioMime, audioTrack.extension);
        if (mode != MuxPolicy.MP4_MUXER) {
            String videoCodec = MuxPolicy.codecLabel(videoMime, videoTrack.extension);
            String audioCodec = MuxPolicy.codecLabel(audioMime, audioTrack.extension);
            cleanupParts();
            fail(DownloadError.MUX_UNSUPPORTED,
                    context.getString(R.string.download_error_mux_codec, videoCodec, audioCodec));
            return;
        }

        File video = videoFile;
        File audio = audioFile;
        if (!video.exists() || !audio.exists()) {
            fail(DownloadError.MUX_FAILED, context.getString(R.string.download_error_mux_missing_file));
            return;
        }
        File out = new File(video.getParentFile(), task.fileName + ".mux.mp4");
        task.state = DownloadTask.STATE_SAVING;
        task.updatedAt = System.currentTimeMillis();
        listener.onState(task);

        try {
            Mp4Muxer.mux(video, audio, out, percent -> {
                task.doneBytes = (task.totalBytes * percent) / 100L;
                listener.onProgress(task, 0L, -1L);
            });
            if (canceled) {
                // The user cancelled while the mux ran; nothing should land in Downloads.
                if (out.exists() && !out.delete()) {
                    Log.w(TAG, "could not delete the muxed file after a cancel");
                }
                cleanupParts();
                task.state = DownloadTask.STATE_CANCELED;
                task.bytesPerSecond = 0;
                listener.onState(task);
                return;
            }
            if (!Mp4Muxer.hasBothTracks(out)) {
                // The whole point of this path is that no format is saved without sound.
                if (out.exists() && !out.delete()) {
                    Log.w(TAG, "could not delete the muxed file");
                }
                fail(DownloadError.MUX_FAILED, context.getString(R.string.download_error_mux_verify));
                return;
            }
            task.extension = "mp4";
            task.mime = "video/mp4";
            task.totalBytes = out.length();
            task.doneBytes = task.totalBytes;
            DownloadStorage.publish(context, task, out, (copied, total) -> {
                task.doneBytes = copied;
                listener.onProgress(task, 0L, -1L);
            });
            cleanupParts();
            if (out.exists() && !out.delete()) {
                Log.w(TAG, "could not delete the temporary muxed file");
            }
            task.doneBytes = task.totalBytes;
            task.state = DownloadTask.STATE_DONE;
            task.errorCode = "";
            task.errorMessage = "";
            task.bytesPerSecond = 0;
            task.updatedAt = System.currentTimeMillis();
            listener.onState(task);
        } catch (IOException e) {
            if (out.exists() && !out.delete()) {
                Log.w(TAG, "could not delete the failed mux output");
            }
            fail(DownloadError.MUX_FAILED,
                    context.getString(R.string.download_error_mux_failed, describe(e)));
        }
    }

    /** Publishes a single track's file, for a stream whose audio was already inside it. */
    private void publishSingle(DownloadTask track, File file) {
        if (!file.exists() || file.length() == 0) {
            fail(DownloadError.STREAM_EMPTY, context.getString(R.string.download_error_stream_empty));
            return;
        }
        task.extension = track.extension;
        task.mime = track.mime;
        task.state = DownloadTask.STATE_SAVING;
        task.updatedAt = System.currentTimeMillis();
        listener.onState(task);
        try {
            long written = file.length();
            DownloadStorage.publish(context, task, file, (copied, total) -> {
                task.doneBytes = copied;
                listener.onProgress(task, 0L, -1L);
            });
            cleanupParts();
            task.totalBytes = written;
            task.doneBytes = written;
            task.state = DownloadTask.STATE_DONE;
            task.errorCode = "";
            task.errorMessage = "";
            task.bytesPerSecond = 0;
            task.updatedAt = System.currentTimeMillis();
            listener.onState(task);
        } catch (IOException e) {
            fail(DownloadError.PUBLISH,
                    context.getString(R.string.download_error_publish, describe(e)));
        }
    }

    private void cleanupParts() {
        if (task.video != null) {
            DownloadStorage.deletePart(task.video);
        }
        if (task.audio != null) {
            DownloadStorage.deletePart(task.audio);
        }
        DownloadStorage.deletePart(task);
    }

    private void fail(String code, String detail) {
        task.fail(code, DownloadError.message(context, code, detail));
        listener.onState(task);
    }

    private String describe(Throwable t) {
        if (t == null) {
            return "";
        }
        String message = t.getMessage();
        return message == null || message.length() == 0 ? t.getClass().getSimpleName() : message;
    }

    // ---------------------------------------------------------------- engine callbacks

    @Override
    public void onProgress(DownloadTask track, long bytesPerSecond, long secondsLeft) {
        noteTotals(track);
        aggregate();
        listener.onProgress(task, bytesPerSecond, secondsLeft);
    }

    /** Remembers each stream's own size once, so the aggregate never feeds back into it. */
    private void noteTotals(DownloadTask track) {
        if (track == task.video && videoTotal <= 0 && track.totalBytes > 0) {
            videoTotal = track.totalBytes;
        } else if (track == task.audio && audioTotal <= 0 && track.totalBytes > 0) {
            audioTotal = track.totalBytes;
        }
    }

    @Override
    public void onState(DownloadTask track) {
        if (track == task.video) {
            if (track.state == DownloadTask.STATE_DONE) {
                // The video stream is only half the download; the mux decides when it is done.
                videoFinished = true;
                noteTotals(track);
                aggregate();
                listener.onState(task);
                return;
            }
            forwardStop(track);
            return;
        }
        if (track == task.audio) {
            if (track.state == DownloadTask.STATE_DONE) {
                audioFinished = true;
                noteTotals(track);
                aggregate();
                return;
            }
            forwardStop(track);
            return;
        }
        listener.onState(task);
    }

    /** A stream stopped for a reason the user should see on the task. */
    private void forwardStop(DownloadTask track) {
        if (track.state == DownloadTask.STATE_RUNNING || track.state == DownloadTask.STATE_SAVING) {
            listener.onState(task);
            return;
        }
        task.state = track.state;
        task.errorCode = track.errorCode;
        task.errorMessage = track.errorMessage;
        aggregate();
        listener.onState(task);
    }

    /**
     * The user's progress bar covers both streams. The per-stream totals live in their own tasks
     * and are never written back into, so a resumed stream cannot size its file from an inflated
     * number.
     */
    private void aggregate() {
        long done = doneOf(task.video) + doneOf(task.audio);
        long total = totalOf(task.video) + totalOf(task.audio);
        if (total > 0) {
            task.totalBytes = total;
        }
        task.doneBytes = done;
    }

    private long doneOf(DownloadTask track) {
        if (track == null) {
            return 0;
        }
        if (track.totalBytes > 0 && track.state == DownloadTask.STATE_DONE) {
            return track.totalBytes;
        }
        return Math.max(0, track.doneBytes);
    }

    private long totalOf(DownloadTask track) {
        if (track == null) {
            return 0;
        }
        if (track == task.video && videoTotal > 0) {
            return videoTotal;
        }
        if (track == task.audio && audioTotal > 0) {
            return audioTotal;
        }
        return Math.max(0, track.totalBytes);
    }
}
