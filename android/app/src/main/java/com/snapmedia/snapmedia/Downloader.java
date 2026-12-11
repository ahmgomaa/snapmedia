package com.snapmedia.snapmedia;

import android.content.Context;
import android.text.TextUtils;
import android.widget.Toast;

/**
 * Starts a download from the picker and the share sheet.
 *
 * A direct file URL goes to {@link Downloads}: a resumable queue behind a foreground service, not
 * the system DownloadManager this class used to hand files to. That manager could not pause, could
 * not resume after a restart, could not split a file across connections, and reported a name clash
 * as a silent failure in its own notification.
 *
 * An extractor item is a page plus a yt-dlp selector, not a file URL, so it still belongs to
 * {@link ExtractorService}.
 */
public final class Downloader {

    public static final String FOLDER = "SnapMedia";

    private Downloader() {
    }

    /**
     * Queues a download and starts the service. Returns the task id, or "" when nothing was
     * queued; a toast in that case says why.
     */
    public static String enqueue(Context context, MediaItem item) {
        if (item == null || TextUtils.isEmpty(item.url)) {
            Toast.makeText(context, R.string.download_failed, Toast.LENGTH_LONG).show();
            return "";
        }
        if (item.extractor) {
            // Handing a page URL to the file engine would save the HTML page as "<title>.mp4".
            if (YtDlpEngine.isAvailable()) {
                ExtractorService.start(context, item);
                return "";
            }
            Toast.makeText(context, R.string.error_generic, Toast.LENGTH_LONG).show();
            return "";
        }
        Downloads.Result result = Downloads.enqueue(context, item);
        if (!result.accepted()) {
            String message = TextUtils.isEmpty(result.error)
                    ? context.getString(R.string.download_failed)
                    : result.error;
            Toast.makeText(context, message, Toast.LENGTH_LONG).show();
            return "";
        }
        Toast.makeText(context, R.string.download_started, Toast.LENGTH_SHORT).show();
        return result.id;
    }

    /** The name a download will get, before duplicate handling. */
    public static String safeFileName(MediaItem item) {
        if (item == null) {
            return "snapmedia-file";
        }
        String extension = item.extension;
        if (TextUtils.isEmpty(extension)) {
            extension = MediaDetector.extensionFor(item.mime);
        }
        String name = NameAllocator.buildName(titleWithQuality(item), extension);
        if (TextUtils.isEmpty(name)) {
            name = NameAllocator.buildName(MediaDetector.guessName(item.url, extension), extension);
        }
        return name;
    }

    /**
     * One post can offer several files (a video, each photo, the sound track). Without the quality
     * label they would all want the same name, and the second save would be a duplicate or a
     * refusal.
     */
    static String titleWithQuality(MediaItem item) {
        String quality = item.qualityLabel();
        String title = item.title;
        if (TextUtils.isEmpty(quality)) {
            return title;
        }
        return TextUtils.isEmpty(title) ? quality : title + " - " + quality;
    }
}
