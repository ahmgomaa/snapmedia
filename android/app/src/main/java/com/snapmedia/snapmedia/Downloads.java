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
        if (item.isStream()) {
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
        final Context serviceContext = app;
        WORKER.execute(() -> {
            try {
                DownloadQueue queue = DownloadQueue.get(serviceContext);
                List<String> reserved = queue.reservedNames(task.id);
                task.fileName = NameAllocator.unique(task.fileName, reserved);
                task.partPath = DownloadStorage.partPath(serviceContext, task.fileName, task.id);
                queue.add(task);
                queue.save();
                ExtractorHistory.add(serviceContext, task.id, task.title, task.pageUrl, task.url,
                        task.mime, "queued");
                DownloadService.start(serviceContext, task.id);
            } catch (Throwable t) {
                Log.e(TAG, "could not enqueue the download", t);
            }
        });
        return new Result(task.id, "", task);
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
