package com.snapmedia.snapmedia;

import android.app.DownloadManager;
import android.content.Context;
import android.net.Uri;
import android.os.Environment;
import android.text.TextUtils;
import android.widget.Toast;

import java.util.Locale;

/** Starts downloads with the system DownloadManager so they survive leaving the app. */
public final class Downloader {

    public static final String FOLDER = "SnapMedia";

    private Downloader() {
    }

    public static long enqueue(Context context, MediaItem item) {
        if (item == null || TextUtils.isEmpty(item.url)) {
            return -1L;
        }
        if (item.extractor) {
            // An extractor item is a page plus a yt-dlp selector, not a file url: handing it to
            // DownloadManager would save the HTML page as "<title>.mp4". Only the ytdlp flavor
            // can run it; the native flavor never builds such items.
            if (YtDlpEngine.isAvailable()) {
                ExtractorService.start(context, item);
                return -1L;
            }
            Toast.makeText(context, R.string.error_generic, Toast.LENGTH_LONG).show();
            return -1L;
        }
        String lower = item.url.toLowerCase(Locale.US);
        if (lower.startsWith("blob:") || lower.startsWith("data:")) {
            Toast.makeText(context, R.string.blob_not_supported, Toast.LENGTH_LONG).show();
            return -1L;
        }
        if (item.isStream()) {
            Toast.makeText(context, R.string.stream_not_supported, Toast.LENGTH_LONG).show();
            return -1L;
        }
        String fileName = safeFileName(item);
        String mime = item.mime;
        if (TextUtils.isEmpty(mime)) {
            mime = MediaDetector.mimeFor(item.extension);
        }
        try {
            DownloadManager.Request request = new DownloadManager.Request(Uri.parse(item.url));
            request.setTitle(TextUtils.isEmpty(item.title) ? fileName : item.title);
            request.setDescription(context.getString(R.string.app_name));
            if (!TextUtils.isEmpty(mime)) {
                request.setMimeType(mime);
            }
            request.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED);
            request.setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, FOLDER + "/" + fileName);
            request.setAllowedOverMetered(true);
            request.setAllowedOverRoaming(true);
            for (java.util.Map.Entry<String, String> header : item.headers.entrySet()) {
                request.addRequestHeader(header.getKey(), header.getValue());
            }
            if (!TextUtils.isEmpty(item.pageUrl) && !item.headers.containsKey("Referer")) {
                request.addRequestHeader("Referer", item.pageUrl);
            }
            String agent = System.getProperty("http.agent");
            if (!TextUtils.isEmpty(agent)) {
                request.addRequestHeader("User-Agent", agent);
            }
            DownloadManager manager = (DownloadManager) context.getSystemService(Context.DOWNLOAD_SERVICE);
            if (manager == null) {
                return -1L;
            }
            long id = manager.enqueue(request);
            ExtractorHistory.add(context, "dm_" + id, item.title, item.pageUrl, item.url,
                    mime, "downloading");
            Toast.makeText(context, R.string.download_started, Toast.LENGTH_SHORT).show();
            return id;
        } catch (Exception e) {
            Toast.makeText(context, R.string.download_failed, Toast.LENGTH_LONG).show();
            return -1L;
        }
    }

    public static String safeFileName(MediaItem item) {
        // One post can offer several files (a video, each photo, the sound track); without the
        // quality label they would all want the same name and Android refuses the second save.
        String quality = item.qualityLabel();
        String title = item.title;
        if (!TextUtils.isEmpty(quality)) {
            title = TextUtils.isEmpty(title) ? quality : title + " - " + quality;
        }
        String name = MediaDetector.cleanTitle(title);
        if (TextUtils.isEmpty(name)) {
            name = MediaDetector.guessName(item.url, item.extension);
        }
        StringBuilder clean = new StringBuilder();
        for (int i = 0; i < name.length(); i++) {
            char c = name.charAt(i);
            boolean ok = Character.isLetterOrDigit(c) || c == '.' || c == '_' || c == '-' || c == ' ';
            clean.append(ok ? c : '_');
        }
        String out = clean.toString().trim();
        if (out.length() == 0) {
            out = "snapmedia-file";
        }
        if (out.length() > 80) {
            out = out.substring(0, 80);
        }
        return out;
    }
}
