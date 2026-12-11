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

    private volatile DownloadEngine current;
    private volatile boolean paused;
    private volatile boolean canceled;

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
        DownloadEngine running = current;
        if (running != null) {
            running.pause();
        }
    }

    @Override
    public void cancel() {
        canceled = true;
        DownloadEngine running = current;
        if (running != null) {
            running.cancel();
        }
    }

    @Override
    public void start() {
        try {
            task.deferPublish = true;
            if (task.audio != null) {
                task.audio.temporary = true;
                task.audio.deferPublish = true;
                if (task.audio.state != DownloadTask.STATE_DONE && !runTrack(task.audio)) {
                    return;
                }
            }
            if (task.state != DownloadTask.STATE_DONE && !runTrack(task)) {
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
    private boolean runTrack(DownloadTask track) {
        DownloadEngine engine = new DownloadEngine(context, track, this);
        current = engine;
        engine.start();
        current = null;
        return track.state == DownloadTask.STATE_DONE;
    }

    private void mux() {
        if (task.audio == null) {
            fail(DownloadError.MUX_FAILED, context.getString(R.string.download_error_mux_missing_audio));
            return;
        }
        int mode = MuxPolicy.modeFor(task.mime, task.extension,
                task.audio.mime, task.audio.extension);
        if (mode != MuxPolicy.MP4_MUXER) {
            String videoCodec = MuxPolicy.codecLabel(task.mime, task.extension);
            String audioCodec = MuxPolicy.codecLabel(task.audio.mime, task.audio.extension);
            cleanupParts();
            fail(DownloadError.MUX_UNSUPPORTED,
                    context.getString(R.string.download_error_mux_codec, videoCodec, audioCodec));
            return;
        }

        File video = new File(task.partPath);
        File audio = new File(task.audio.partPath);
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

    private void cleanupParts() {
        DownloadStorage.deletePart(task);
        if (task.audio != null) {
            DownloadStorage.deletePart(task.audio);
        }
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
        aggregate();
        listener.onProgress(task, bytesPerSecond, secondsLeft);
    }

    @Override
    public void onState(DownloadTask track) {
        if (track == task) {
            if (track.state == DownloadTask.STATE_DONE) {
                // The video stream is only half the download; the mux decides when it is done.
                task.state = DownloadTask.STATE_RUNNING;
                return;
            }
            if (track.state == DownloadTask.STATE_SAVING) {
                return;
            }
            if (track.state == DownloadTask.STATE_RUNNING) {
                listener.onState(task);
                return;
            }
            // Paused, canceled or failed: the whole job stops with the same reason.
            listener.onState(task);
            return;
        }
        if (track.state == DownloadTask.STATE_DONE) {
            return;
        }
        if (track.state == DownloadTask.STATE_RUNNING || track.state == DownloadTask.STATE_SAVING) {
            listener.onState(task);
            return;
        }
        // The audio stream stopped: carry its state and message up to the task the user sees.
        task.state = track.state;
        task.errorCode = track.errorCode;
        task.errorMessage = track.errorMessage;
        task.doneBytes = task.audio == null ? track.doneBytes : 0;
        aggregate();
        listener.onState(task);
    }

    /** The user's progress bar covers both streams. */
    private void aggregate() {
        long videoDone = task.state == DownloadTask.STATE_DONE && task.audio == null
                ? task.doneBytes : taskDone(task);
        long audioDone = task.audio == null ? 0 : taskDone(task.audio);
        long videoTotal = task.totalBytes;
        long audioTotal = task.audio == null ? 0 : task.audio.totalBytes;
        if (videoTotal > 0 && (task.audio == null || audioTotal > 0)) {
            task.totalBytes = videoTotal + audioTotal;
        }
        task.doneBytes = videoDone + audioDone;
    }

    private long taskDone(DownloadTask track) {
        if (track.totalBytes > 0 && track.state == DownloadTask.STATE_DONE) {
            return track.totalBytes;
        }
        return Math.max(0, track.doneBytes);
    }
}
