package com.snapmedia.snapmedia;

import android.content.Context;
import android.content.Intent;
import android.os.Build;
import android.text.TextUtils;
import android.util.Log;

import java.io.File;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * The one door into the download engine. Everything that wants a download, a pause, or a cancel
 * goes through here and ends up in the queue and the foreground service.
 *
 * Enqueueing is split in two: the checks that must answer the caller immediately (is this link
 * even downloadable, is there permission) run on the calling thread, and everything that touches
 * disk or the queue runs on a background thread. That is what keeps a share-sheet click from
 * parsing a 60KB JSON array on the UI thread.
 */
public final class Downloads {

    private static final String TAG = "SnapMediaDownloads";

    private static final ExecutorService WORKER =
            Executors.newSingleThreadExecutor(runnable -> {
                Thread thread = new Thread(runnable, "snapmedia-downloads");
                thread.setDaemon(true);
                return thread;
            });

    /** What the caller gets back: an id to track the task by, or a sentence saying why not. */
    public static final class Result {
        public final String id;
        public final String error;
        public final DownloadTask task;

        Result(String id, String error, DownloadTask task) {
            this.id = id == null ? "" : id;
            this.error = error == null ? "" : error;
            this.task = task;
        }

        public boolean accepted() {
            return !TextUtils.isEmpty(id);
        }
    }

    private Downloads() {
    }

    public static Result enqueue(Context context, MediaItem item) {
        final Context app = context.getApplicationContext();
        if (item == null || TextUtils.isEmpty(item.url)) {
            return new Result("", app.getString(R.string.download_error_bad_url), null);
        }
        String lower = item.url.toLowerCase(Locale.US);
        if (lower.startsWith("blob:") || lower.startsWith("data:")) {
            return new Result("", app.getString(R.string.blob_not_supported), null);
        }
        if (!lower.startsWith("http://") && !lower.startsWith("https://")) {
            return new Result("", app.getString(R.string.download_error_bad_url), null);
        }
        boolean hls = isStreamPlaylist(item);
        if (item.isStream() && !hls) {
            return new Result("", app.getString(R.string.stream_not_supported), null);
        }
        if (item.extractor && TextUtils.isEmpty(item.formatSelector) && TextUtils.isEmpty(item.url)) {
            return new Result("", app.getString(R.string.download_error_source), null);
        }
        String permission = DownloadStorage.permissionProblem(app);
        if (!permission.isEmpty()) {
            return new Result("", permission, null);
        }

        String extension = item.extension;
        if (TextUtils.isEmpty(extension)) {
            extension = MediaDetector.extensionFor(item.mime);
        }
        String mime = item.mime;
        if (TextUtils.isEmpty(mime)) {
            mime = MediaDetector.mimeFor(extension);
        }
        String audioExtension = item.audioExtension;
        String audioMime = item.audioMime;
        if (item.hasAudioTrack()) {
            if (TextUtils.isEmpty(audioExtension)) {
                audioExtension = MediaDetector.extensionFor(audioMime);
            }
            if (TextUtils.isEmpty(audioMime)) {
                audioMime = MediaDetector.mimeFor(audioExtension);
            }
            // A pair is only worth starting when both requests carry what the source needs. A
            // video request with headers beside an audio request with none is how a 1080p pair
            // went out bare and came back 403.
            boolean videoHasHeaders = item.headers != null && !item.headers.isEmpty();
            boolean audioHasHeaders = item.audioHeaders != null && !item.audioHeaders.isEmpty();
            if (videoHasHeaders && !audioHasHeaders) {
                return new Result("", app.getString(R.string.download_error_audio_headers), null);
            }
            int mode = MuxPolicy.modeFor(mime, extension, audioMime, audioExtension);
            if (mode != MuxPolicy.MP4_MUXER) {
                // Never hand back a task that would end up silent.
                return new Result("", app.getString(R.string.download_error_mux_codec,
                        MuxPolicy.codecLabel(mime, extension),
                        MuxPolicy.codecLabel(audioMime, audioExtension)), null);
            }
        }

        String fileName = NameAllocator.buildName(Downloader.titleWithQuality(item), extension);
        String partPath = DownloadStorage.partPath(app, fileName, null);

        MediaItem resolved = item;
        if (!TextUtils.equals(extension, item.extension) || !TextUtils.equals(mime, item.mime)) {
            resolved = new MediaItem(item.url, item.pageUrl, item.title, mime, extension,
                    item.kind, item.width, item.height, item.sizeHint, item.origin,
                    item.formatSelector, item.extractor);
            resolved.headers.putAll(item.headers);
        }

        final DownloadTask task = newTask(resolved, fileName, partPath);
        if (hls) {
            // A stream becomes two tracks under one task: the video manifest and, when the stream
            // keeps its audio apart, the audio rendition. Both are resumable; the muxer joins
            // them. If the video turns out to carry its own audio, the audio track reports
            // finished with no file and the video is published as it is.
            boolean dash = isDash(item.url);
            DownloadTask video = new DownloadTask();
            video.id = task.id + "_v";
            video.url = item.url;
            video.pageUrl = task.pageUrl;
            video.title = task.title;
            video.manifestUrl = item.url;
            video.height = item.height;
            video.extension = dash ? "mp4" : "ts";
            video.mime = dash ? "video/mp4" : "video/mp2t";
            video.headers = new java.util.LinkedHashMap<>(task.headers);
            video.fileName = task.fileName;
            video.partPath = DownloadStorage.partPath(app, task.fileName, video.id);
            video.temporary = true;
            video.allowSplitAudio = true;
            video.createdAt = task.createdAt;
            video.updatedAt = task.createdAt;

            DownloadTask audio = new DownloadTask();
            audio.id = task.id + "_a";
            audio.url = item.url;
            audio.pageUrl = task.pageUrl;
            audio.title = task.title;
            audio.manifestUrl = item.url;
            audio.height = item.height;
            audio.audioTrackOnly = true;
            audio.extension = "m4a";
            audio.mime = "audio/mp4";
            audio.headers = new java.util.LinkedHashMap<>(task.headers);
            audio.fileName = task.fileName + ".audio";
            audio.partPath = DownloadStorage.partPath(app, task.fileName + ".audio", audio.id);
            audio.temporary = true;
            audio.createdAt = task.createdAt;
            audio.updatedAt = task.createdAt;

            task.video = video;
            task.audio = audio;
            task.partPath = "";
            task.manifestUrl = item.url;
            task.extension = video.extension;
            task.mime = video.mime;
            task.height = item.height;
        }
        if (item.hasAudioTrack()) {
            // The video stream gets its own task so the parent only ever carries the aggregate the
            // user sees; a stream's own size must never be overwritten by the sum of both.
            DownloadTask video = new DownloadTask();
            video.id = task.id + "_v";
            video.url = task.url;
            video.pageUrl = task.pageUrl;
            video.title = task.title;
            video.mime = task.mime;
            video.extension = task.extension;
            video.headers = new java.util.LinkedHashMap<>(task.headers);
            video.fileName = fileName;
            video.partPath = partPath;
            video.temporary = true;
            video.createdAt = task.createdAt;
            video.updatedAt = task.createdAt;
            task.video = video;
            task.partPath = "";

            DownloadTask audio = new DownloadTask();
            audio.id = task.id + "_a";
            audio.url = item.audioUrl;
            audio.pageUrl = task.pageUrl;
            audio.title = task.title;
            audio.mime = audioMime;
            audio.extension = audioExtension;
            audio.headers = new java.util.LinkedHashMap<>(item.audioHeaders);
            audio.fileName = fileName + ".audio";
            audio.partPath = DownloadStorage.partPath(app, task.fileName + ".audio", audio.id);
            audio.temporary = true;
            audio.createdAt = task.createdAt;
            audio.updatedAt = task.createdAt;
            task.audio = audio;
        }
        final Context serviceContext = app;
        // Start the service here, on the caller's thread, while the activity that asked for the
        // download is still visible. Doing it later from a worker is how a share-sheet download
        // ended up saying "started" and then never running: Android 12+ refuses a foreground
        // service start from the background, and the exception was only logged.
        String startError = DownloadService.addTask(app, task);
        if (!startError.isEmpty()) {
            return new Result("", startError, task);
        }
        return new Result(task.id, "", task);
    }

    private static boolean isDash(String url) {
        return url != null && url.toLowerCase(Locale.US).contains(".mpd");
    }

    /** True for a manifest the segment downloader can read: HLS or DASH. */
    private static boolean isStreamPlaylist(MediaItem item) {
        return isHls(item) || (item != null && isDash(item.url));
    }

    private static boolean isHls(MediaItem item) {
        if (item == null || TextUtils.isEmpty(item.url)) {
            return false;
        }
        String path = item.url.toLowerCase(Locale.US);
        int cut = path.indexOf('?');
        if (cut >= 0) {
            path = path.substring(0, cut);
        }
        return path.endsWith(".m3u8");
    }

    private static DownloadTask newTask(MediaItem item, String fileName, String partPath) {
        DownloadTask task = new DownloadTask();
        task.id = "dl_" + System.currentTimeMillis() + "_" + (int) (Math.random() * 9000 + 1000);
        task.url = item.url == null ? "" : item.url;
        task.pageUrl = item.pageUrl == null ? "" : item.pageUrl;
        task.title = item.title == null ? "" : item.title;
        task.mime = item.mime == null ? "" : item.mime;
        task.extension = item.extension == null ? "" : item.extension;
        task.fileName = fileName;
        task.partPath = partPath;
        task.headers = new java.util.LinkedHashMap<>(item.headers);
        task.totalBytes = item.sizeHint > 0 ? item.sizeHint : -1L;
        task.createdAt = System.currentTimeMillis();
        task.updatedAt = task.createdAt;
        return task;
    }

    public static void pause(Context context, String id) {
        DownloadService.command(context, DownloadService.ACTION_PAUSE, id);
    }

    public static void resume(Context context, String id) {
        DownloadService.command(context, DownloadService.ACTION_RESUME, id);
    }

    /**
     * Puts every paused or failed task back in the queue. The settings screen calls this when
     * Wi-Fi only is switched off, so the tasks it was holding start without waiting for a network
     * change.
     */
    public static void resumeAll(Context context) {
        DownloadService.command(context, DownloadService.ACTION_RESUME, null);
    }

    public static void cancel(Context context, String id) {
        DownloadService.command(context, DownloadService.ACTION_CANCEL, id);
    }

    public static void retry(Context context, String id) {
        DownloadService.command(context, DownloadService.ACTION_RETRY, id);
    }

    /** A snapshot of the queue. Reads the queue file on first use, so do not call it on the UI thread. */
    public static List<DownloadTask> tasks(Context context) {
        return DownloadQueue.get(context.getApplicationContext()).snapshot();
    }

    public static DownloadTask task(Context context, String id) {
        return DownloadQueue.get(context.getApplicationContext()).find(id);
    }

    /** Forgets a finished task and removes whatever it left on disk. */
    public static void remove(Context context, String id) {
        final Context app = context.getApplicationContext();
        WORKER.execute(() -> {
            DownloadQueue queue = DownloadQueue.get(app);
            DownloadTask task = queue.find(id);
            if (task != null) {
                DownloadStorage.deletePart(task);
                if (task.state == DownloadTask.STATE_DONE) {
                    DownloadStorage.deletePublished(app, task);
                }
                queue.remove(id);
                queue.save();
            }
        });
    }

    /** Where a finished download landed, for an "open" tap. Empty when it is not finished. */
    public static String savedLocation(DownloadTask task) {
        if (task == null) {
            return "";
        }
        if (!TextUtils.isEmpty(task.savedUri)) {
            return task.savedUri;
        }
        return task.savedPath == null ? "" : task.savedPath;
    }

    static void deleteQuietly(String path) {
        if (TextUtils.isEmpty(path)) {
            return;
        }
        File file = new File(path);
        if (file.exists() && !file.delete()) {
            Log.w(TAG, "could not delete " + path);
        }
    }

    static Intent serviceIntent(Context context, String action, String id) {
        Intent intent = new Intent(context, DownloadService.class);
        intent.setAction(action);
        if (!TextUtils.isEmpty(id)) {
            intent.putExtra(DownloadService.EXTRA_ID, id);
        }
        return intent;
    }

    static void startService(Context context, Intent intent) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.startForegroundService(intent);
        } else {
            context.startService(intent);
        }
    }
}
