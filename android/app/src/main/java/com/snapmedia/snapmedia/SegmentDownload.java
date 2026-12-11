package com.snapmedia.snapmedia;

import android.content.Context;
import android.text.TextUtils;
import android.util.Log;

import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.io.RandomAccessFile;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.List;

/**
 * Downloads an HLS stream: fetch the playlist, pick the variant, pull the segments in order into
 * one file, then publish it.
 *
 * Segments are fetched one after another (the same connection budget as a single file) and
 * appended to a part file, so pause, cancel and resume work on segment boundaries: a paused
 * mid-segment download truncates the half-written segment and starts it again on resume, which is
 * always valid because segments are independent units.
 */
public final class SegmentDownload implements Download, DownloadEngine.Listener {

    private static final String TAG = "SnapMediaHls";
    private static final int CONNECT_TIMEOUT_MS = 15000;
    private static final int READ_TIMEOUT_MS = 30000;
    private static final int CHUNK = 64 * 1024;
    private static final int MAX_RETRIES = 3;

    private final Context context;
    private final DownloadTask task;
    private final DownloadEngine.Listener listener;
    private final RateLimiter limiter;

    private volatile boolean paused;
    private volatile boolean canceled;
    private HttpURLConnection openConnection;
    private RandomAccessFile file;

    public SegmentDownload(Context context, DownloadTask task, DownloadEngine.Listener listener) {
        this.context = context.getApplicationContext();
        this.task = task;
        this.listener = listener;
        this.limiter = DownloadSettings.limiter(this.context);
    }

    @Override
    public DownloadTask task() {
        return task;
    }

    @Override
    public void pause() {
        paused = true;
        closeConnection();
    }

    @Override
    public void cancel() {
        canceled = true;
        closeConnection();
    }

    @Override
    public void start() {
        try {
            run();
        } catch (IOException e) {
            fail(e instanceof StreamException
                    ? ((StreamException) e).code : DownloadError.NETWORK,
                    DownloadError.message(context,
                            e instanceof StreamException ? ((StreamException) e).code
                                    : DownloadError.NETWORK, describe(e)));
        } catch (Throwable t) {
            Log.e(TAG, "stream download failed", t);
            fail(DownloadError.UNKNOWN, describe(t));
        } finally {
            closeFile();
        }
    }

    private void run() throws IOException {
        if (task.segmentUrls.isEmpty()) {
            resolvePlaylist();
        }
        if (paused) {
            finishPaused();
            return;
        }
        if (canceled) {
            abort();
            return;
        }
        if (task.segmentUrls.isEmpty()) {
            throw new StreamException(DownloadError.STREAM_EMPTY,
                    context.getString(R.string.download_error_stream_empty));
        }

        File part = new File(task.partPath);
        File parent = part.getParentFile();
        if (parent != null && !parent.exists() && !parent.mkdirs()) {
            throw new IOException(context.getString(R.string.download_error_no_folder));
        }
        file = new RandomAccessFile(part, "rw");
        if (task.segmentDone == 0 && file.length() > 0) {
            // A previous attempt died before it recorded anything: start clean.
            file.setLength(0);
        } else if (file.length() < task.segmentStartOffset) {
            // The part file lost bytes (or went away) while the queue still claims finished
            // segments. Starting again is the only way to avoid publishing a file with a hole.
            file.setLength(0);
            task.segmentDone = 0;
        }
        task.segmentStartOffset = file.length();
        task.state = DownloadTask.STATE_RUNNING;
        task.updatedAt = System.currentTimeMillis();
        listener.onState(task);

        if (task.segmentDone == 0 && !TextUtils.isEmpty(task.initUrl)) {
            downloadOne(task.initUrl, true);
            if (paused || canceled) {
                stopCleanly(part);
                return;
            }
        }

        List<String> segments = task.segmentUrls;
        while (task.segmentDone < segments.size()) {
            if (paused || canceled) {
                stopCleanly(part);
                return;
            }
            task.segmentStartOffset = file.length();
            downloadOne(segments.get(task.segmentDone), false);
            if (paused || canceled) {
                stopCleanly(part);
                return;
            }
            task.segmentDone++;
            task.segmentStartOffset = file.length();
            task.doneBytes = file.length();
            task.updatedAt = System.currentTimeMillis();
            DownloadQueue.get(context).save();
            listener.onProgress(task, 0L, -1L);
        }

        closeFile();
        publish(part);
    }

    /** Fetches and parses the playlist, following a master playlist to the chosen variant. */
    private void resolvePlaylist() throws IOException {
        String manifestUrl = task.manifestUrl;
        if (TextUtils.isEmpty(manifestUrl)) {
            throw new StreamException(DownloadError.STREAM_EMPTY,
                    context.getString(R.string.download_error_stream_empty));
        }
        String text = fetchText(manifestUrl);
        if (isDash(manifestUrl, text)) {
            resolveDash(text, manifestUrl);
            return;
        }
        StreamPlaylist.Playlist playlist = StreamPlaylist.parse(text, manifestUrl);
        StreamPlaylist.Variant chosenVariant = null;
        if (playlist.master) {
            StreamPlaylist.Variant variant = StreamPlaylist.pick(playlist, task.height);
            chosenVariant = variant;
            if (variant == null) {
                throw new StreamException(DownloadError.STREAM_EMPTY,
                        context.getString(R.string.download_error_stream_empty));
            }
            if (task.audioTrackOnly) {
                // The audio side of a split stream: follow the variant's audio rendition.
                String rendition = playlist.audioRenditionFor(variant);
                if (rendition.isEmpty()) {
                    // The variant carries its own audio; there is nothing extra to fetch.
                    task.state = DownloadTask.STATE_DONE;
                    task.savedPath = "";
                    task.updatedAt = System.currentTimeMillis();
                    listener.onState(task);
                    return;
                }
                task.manifestUrl = rendition;
                text = fetchText(rendition);
                playlist = StreamPlaylist.parse(text, rendition);
            } else {
                task.mime = "application/vnd.apple.mpegurl";
                task.manifestUrl = variant.uri;
                text = fetchText(variant.uri);
                playlist = StreamPlaylist.parse(text, variant.uri);
            }
        }
        if (playlist.segments.isEmpty()) {
            throw new StreamException(DownloadError.STREAM_EMPTY,
                    context.getString(R.string.download_error_stream_empty));
        }
        if (!playlist.ended) {
            throw new StreamException(DownloadError.STREAM_LIVE,
                    context.getString(R.string.download_error_stream_live));
        }
        if (playlist.encrypted) {
            // The bytes would be ciphertext; a file that will not play is worse than a refusal.
            throw new StreamException(DownloadError.STREAM_ENCRYPTED,
                    context.getString(R.string.download_error_stream_encrypted));
        }
        if (!task.audioTrackOnly && !task.allowSplitAudio && playlist.splitAudio(chosenVariant)) {
            // This variant's audio lives in its own playlist; saving the video alone would be a
            // silent download, which this app does not do.
            throw new StreamException(DownloadError.STREAM_UNSUPPORTED,
                    context.getString(R.string.download_error_stream_split_audio));
        }
        task.initUrl = playlist.initUri;
        task.segmentUrls.clear();
        for (StreamPlaylist.Segment segment : playlist.segments) {
            task.segmentUrls.add(segment.encode());
        }
        // fMP4 segments (with an init segment) are a plain MP4 once joined; TS segments are a
        // transport stream, which is what the file honestly is.
        boolean fmp4 = !TextUtils.isEmpty(playlist.initUri);
        if (task.audioTrackOnly) {
            task.extension = fmp4 ? "m4a" : "aac";
            task.mime = fmp4 ? "audio/mp4" : "audio/aac";
        } else {
            task.extension = fmp4 ? "mp4" : "ts";
            task.mime = fmp4 ? "video/mp4" : "video/mp2t";
        }
        if (playlist.totalDuration() > 0 && task.totalBytes <= 0) {
            // Rough estimate from the bitrate so the progress bar has a scale; the real size is
            // whatever the segments add up to.
            long bits = (long) (playlist.totalDuration() * 2_000_000L);
            task.totalBytes = bits / 8L;
        }
        task.updatedAt = System.currentTimeMillis();
        DownloadQueue.get(context).save();
    }

    private boolean isDash(String url, String body) {
        if (url != null && url.toLowerCase(java.util.Locale.US).contains(".mpd")) {
            return true;
        }
        String head = body == null ? "" : body.trim();
        return head.startsWith("<?xml") || head.startsWith("<MPD") || head.contains("<MPD");
    }

    /** DASH: pick the video track and turn it into the same init + segment list HLS produces. */
    private void resolveDash(String text, String manifestUrl) throws IOException {
        DashManifest.Plan plan = DashManifest.parse(text, manifestUrl);
        if (plan.dynamic) {
            throw new StreamException(DownloadError.STREAM_LIVE,
                    context.getString(R.string.download_error_stream_live));
        }
        if (plan.encrypted) {
            throw new StreamException(DownloadError.STREAM_ENCRYPTED,
                    context.getString(R.string.download_error_stream_encrypted));
        }
        if (plan.hasSeparateAudio() && !task.audioTrackOnly && !task.allowSplitAudio) {
            // The audio lives in its own AdaptationSet; the video alone would be silent.
            throw new StreamException(DownloadError.STREAM_UNSUPPORTED,
                    context.getString(R.string.download_error_stream_split_audio));
        }
        DashManifest.Track track;
        if (task.audioTrackOnly) {
            if (!plan.hasSeparateAudio()) {
                // The video set already carries audio; nothing extra to fetch.
                task.state = DownloadTask.STATE_DONE;
                task.savedPath = "";
                task.updatedAt = System.currentTimeMillis();
                listener.onState(task);
                return;
            }
            track = plan.pickAudio();
        } else {
            track = plan.pickVideo(task.height);
        }
        if (track == null) {
            throw new StreamException(DownloadError.STREAM_EMPTY,
                    context.getString(R.string.download_error_stream_empty));
        }
        task.initUrl = track.initUrl;
        task.segmentUrls.clear();
        if (!track.singleFileUrl.isEmpty()) {
            task.segmentUrls.add(track.singleFileUrl);
        } else {
            task.segmentUrls.addAll(track.segmentUrls);
        }
        if (task.segmentUrls.isEmpty()) {
            throw new StreamException(DownloadError.STREAM_EMPTY,
                    context.getString(R.string.download_error_stream_empty));
        }
        if (task.audioTrackOnly) {
            task.extension = "m4a";
            task.mime = "audio/mp4";
        } else {
            task.extension = "mp4";
            task.mime = "video/mp4";
        }
        task.updatedAt = System.currentTimeMillis();
        DownloadQueue.get(context).save();
    }

    private String fetchText(String url) throws IOException {
        HttpURLConnection connection = open(url, null);
        try {
            int code = connection.getResponseCode();
            if (code != HttpURLConnection.HTTP_OK) {
                throw new StreamException(DownloadError.STREAM_MANIFEST,
                        context.getString(R.string.download_error_stream_manifest,
                                String.valueOf(code)));
            }
            try (InputStream in = connection.getInputStream()) {
                java.io.ByteArrayOutputStream out = new java.io.ByteArrayOutputStream();
                byte[] buffer = new byte[16 * 1024];
                int read;
                while ((read = in.read(buffer)) > 0) {
                    out.write(buffer, 0, read);
                    if (out.size() > 4 * 1024 * 1024) {
                        break;
                    }
                }
                return out.toString("UTF-8");
            }
        } finally {
            connection.disconnect();
        }
    }

    /** Appends one URL to the part file, with retries and the shared speed limit. */
    private void downloadOne(String encoded, boolean initSegment) throws IOException {
        String url = StreamPlaylist.urlOf(encoded);
        String range = StreamPlaylist.rangeOf(encoded);
        int failures = 0;
        while (true) {
            HttpURLConnection connection = null;
            long start = file.length();
            try {
                connection = open(url, range);
                int code = connection.getResponseCode();
                if (code == 401 || code == 403) {
                    // Refused, not missing: the site does not want this request. Retrying will not
                    // change that, and calling it a dead link sends the user looking in the wrong
                    // place.
                    throw new StreamException(DownloadError.FORBIDDEN,
                            context.getString(R.string.download_error_forbidden));
                }
                if (code == 404 || code == 410) {
                    throw new StreamException(DownloadError.SOURCE,
                            context.getString(R.string.download_error_source));
                }
                if (code == 416) {
                    // Our range does not fit the object any more: start this segment again.
                    throw new StreamException(DownloadError.RANGE_REJECTED, "");
                }
                if (code != HttpURLConnection.HTTP_OK && code != 206) {
                    throw new IOException("HTTP " + code);
                }
                try (InputStream in = connection.getInputStream()) {
                    byte[] buffer = new byte[CHUNK];
                    int read;
                    while ((read = in.read(buffer)) > 0) {
                        if (paused || canceled) {
                            return;
                        }
                        file.seek(file.length());
                        file.write(buffer, 0, read);
                        task.doneBytes = file.length();
                        throttle(read);
                    }
                }
                return;
            } catch (StreamException e) {
                if (DownloadError.RANGE_REJECTED.equals(e.code)) {
                    // Trim back to the start of this segment and fetch it whole.
                    try {
                        file.setLength(start);
                    } catch (IOException ignored) {
                    }
                    failures++;
                    if (failures > MAX_RETRIES) {
                        throw new StreamException(DownloadError.NETWORK,
                                context.getString(R.string.download_error_cut_short));
                    }
                    continue;
                }
                throw e;
            } catch (IOException e) {
                if (paused || canceled) {
                    return;
                }
                failures++;
                if (failures > MAX_RETRIES) {
                    throw e;
                }
                // Drop what this attempt wrote so the retry appends a whole segment.
                file.setLength(start);
                try {
                    Thread.sleep(500L * failures);
                } catch (InterruptedException interrupted) {
                    Thread.currentThread().interrupt();
                    return;
                }
            } finally {
                if (connection != null) {
                    connection.disconnect();
                }
            }
        }
    }

    private void throttle(int bytes) {
        long wait = limiter.reserve(bytes, System.currentTimeMillis());
        while (wait > 0 && !paused && !canceled) {
            long slice = Math.min(wait, 100L);
            try {
                Thread.sleep(slice);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                return;
            }
            wait -= slice;
        }
    }

    private HttpURLConnection open(String url, String range) throws IOException {
        URL target;
        try {
            target = new URL(url);
        } catch (Exception e) {
            throw new IOException(context.getString(R.string.download_error_bad_url));
        }
        HttpURLConnection connection = (HttpURLConnection) target.openConnection();
        connection.setInstanceFollowRedirects(true);
        connection.setConnectTimeout(CONNECT_TIMEOUT_MS);
        connection.setReadTimeout(READ_TIMEOUT_MS);
        connection.setUseCaches(false);
        connection.setRequestProperty("Accept-Encoding", "identity");
        for (java.util.Map.Entry<String, String> header : task.headers.entrySet()) {
            if (header.getKey() != null && header.getValue() != null) {
                connection.setRequestProperty(header.getKey(), header.getValue());
            }
        }
        if (!TextUtils.isEmpty(task.pageUrl) && !task.headers.containsKey("Referer")) {
            connection.setRequestProperty("Referer", task.pageUrl);
        }
        if (range != null && !HttpRange.hasFixedRange(url)) {
            connection.setRequestProperty("Range", range);
        }
        openConnection = connection;
        return connection;
    }

    /** A pause or cancel: drop the half-written segment so the resume starts it again. */
    private void stopCleanly(File part) {
        try {
            if (file != null && file.length() > task.segmentStartOffset) {
                file.setLength(task.segmentStartOffset);
            }
        } catch (IOException e) {
            Log.w(TAG, "could not trim the half-written segment", e);
        }
        if (canceled) {
            abort();
        } else {
            finishPaused();
        }
    }

    private void publish(File part) throws IOException {
        task.state = DownloadTask.STATE_SAVING;
        task.updatedAt = System.currentTimeMillis();
        listener.onState(task);
        long written = part.length();
        DownloadStorage.publish(context, task, part, (copied, total) -> {
            task.doneBytes = copied;
            listener.onProgress(task, 0L, -1L);
        });
        if (part.exists() && !part.delete()) {
            Log.w(TAG, "could not delete the joined part file");
        }
        task.totalBytes = written;
        task.doneBytes = written;
        task.state = DownloadTask.STATE_DONE;
        task.errorCode = "";
        task.errorMessage = "";
        task.bytesPerSecond = 0;
        task.updatedAt = System.currentTimeMillis();
        listener.onState(task);
    }

    private void finishPaused() {
        closeFile();
        task.doneBytes = task.segmentStartOffset;
        task.state = DownloadTask.STATE_PAUSED;
        task.bytesPerSecond = 0;
        task.updatedAt = System.currentTimeMillis();
        listener.onState(task);
    }

    private void abort() {
        closeFile();
        DownloadStorage.deletePart(task);
        task.state = DownloadTask.STATE_CANCELED;
        task.bytesPerSecond = 0;
        listener.onState(task);
    }

    private void fail(String code, String message) {
        closeFile();
        task.fail(code, message);
        listener.onState(task);
    }

    private void closeFile() {
        if (file != null) {
            try {
                file.close();
            } catch (Exception ignored) {
            }
            file = null;
        }
    }

    private void closeConnection() {
        HttpURLConnection connection = openConnection;
        openConnection = null;
        if (connection != null) {
            try {
                connection.disconnect();
            } catch (Exception ignored) {
            }
        }
    }

    private String describe(Throwable t) {
        if (t == null) {
            return "";
        }
        String message = t.getMessage();
        return message == null || message.length() == 0 ? t.getClass().getSimpleName() : message;
    }

    /** Carries a download-error code out of the transfer loop. */
    private static final class StreamException extends IOException {
        private static final long serialVersionUID = 1L;
        final String code;

        StreamException(String code, String message) {
            super(message);
            this.code = code;
        }
    }

    // ---------------------------------------------------------------- engine callbacks

    @Override
    public void onProgress(DownloadTask track, long bytesPerSecond, long secondsLeft) {
        listener.onProgress(task, bytesPerSecond, secondsLeft);
    }

    @Override
    public void onState(DownloadTask track) {
        listener.onState(task);
    }
}
