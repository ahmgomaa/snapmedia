package com.snapmedia.snapmedia;

import android.net.Uri;
import android.text.TextUtils;
import android.webkit.MimeTypeMap;

import java.util.Locale;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Decides whether a URL points at a downloadable media file and labels it. */
public final class MediaDetector {

    private static final String[] VIDEO_EXT = {"mp4", "m4v", "webm", "mkv", "mov", "avi", "3gp", "flv", "ts"};
    private static final String[] AUDIO_EXT = {"mp3", "m4a", "aac", "ogg", "opus", "wav", "flac", "oga"};
    private static final String[] IMAGE_EXT = {"jpg", "jpeg", "png", "webp", "gif"};
    private static final String[] STREAM_EXT = {"m3u8", "mpd"};

    private static final Pattern QUALITY_P = Pattern.compile("(\\d{3,4})p");
    private static final Pattern QUALITY_X = Pattern.compile("(\\d{3,4})x(\\d{3,4})");

    private MediaDetector() {
    }

    public static MediaItem detect(String url, String pageUrl, String title, String mimeHint, String origin) {
        if (TextUtils.isEmpty(url)) {
            return null;
        }
        String lower = url.toLowerCase(Locale.US);
        if (lower.startsWith("data:") || lower.startsWith("blob:")) {
            return null;
        }
        String ext = extensionOf(url);
        String mime = mimeHint;
        if (!TextUtils.isEmpty(mime) && mime.contains(";")) {
            mime = mime.substring(0, mime.indexOf(';')).trim();
        }
        if (TextUtils.isEmpty(mime) || "application/octet-stream".equals(mime)) {
            String fromQuery = queryMime(url);
            if (!TextUtils.isEmpty(fromQuery)) {
                mime = fromQuery;
            }
        }
        if (TextUtils.isEmpty(ext) && !TextUtils.isEmpty(mime)) {
            ext = extensionFor(mime);
        }
        if (TextUtils.isEmpty(ext) && !TextUtils.isEmpty(mime)) {
            ext = MimeTypeMap.getSingleton().getExtensionFromMimeType(mime);
        }
        int kind = kindFor(mime, ext);
        if (kind == MediaItem.KIND_OTHER) {
            if (TextUtils.isEmpty(mime) || "application/octet-stream".equals(mime)) {
                return null;
            }
            if (mime.startsWith("text/") || mime.contains("html") || mime.contains("json")) {
                return null;
            }
        }
        if (TextUtils.isEmpty(mime)) {
            mime = mimeFor(ext);
        }
        String name = cleanTitle(title);
        if (TextUtils.isEmpty(name)) {
            name = guessName(url, ext);
        }
        return new MediaItem(url, pageUrl, name, mime, ext, kind, 0, 0, 0L, origin);
    }

    /** A media element reported by the page script, with its real dimensions. */
    public static MediaItem fromDom(String url, String pageUrl, String title, int width, int height, String kindHint) {
        if (TextUtils.isEmpty(url)) {
            return null;
        }
        String lower = url.toLowerCase(Locale.US);
        if (lower.startsWith("blob:") || lower.startsWith("data:")) {
            return null;
        }
        String ext = extensionOf(url);
        String mime = mimeFor(ext);
        int kind;
        if ("audio".equals(kindHint)) {
            kind = MediaItem.KIND_AUDIO;
        } else if ("video".equals(kindHint)) {
            kind = MediaItem.KIND_VIDEO;
        } else {
            kind = kindFor(mime, ext);
        }
        if (kind == MediaItem.KIND_OTHER && TextUtils.isEmpty(ext)) {
            return null;
        }
        String name = cleanTitle(title);
        if (TextUtils.isEmpty(name)) {
            name = guessName(url, ext);
        }
        return new MediaItem(url, pageUrl, name, mime, ext, kind, width, height, 0L, "page");
    }

    /** Always returns an item, used when a page starts a download by itself. */
    public static MediaItem forced(String url, String pageUrl, String title, String mime, long size) {
        String ext = extensionOf(url);
        if (TextUtils.isEmpty(ext)) {
            ext = extensionFor(mime);
        }
        int kind = kindFor(mime, ext);
        String name = cleanTitle(title);
        if (TextUtils.isEmpty(name)) {
            name = guessName(url, ext);
        }
        return new MediaItem(url, pageUrl, name, mime, ext, kind, 0, 0, size, "download");
    }

    public static String qualityFromUrl(String url) {
        if (TextUtils.isEmpty(url)) {
            return "";
        }
        String lower = url.toLowerCase(Locale.US);
        Matcher m = QUALITY_P.matcher(lower);
        if (m.find()) {
            return m.group(1) + "p";
        }
        m = QUALITY_X.matcher(lower);
        if (m.find()) {
            return m.group(2) + "p";
        }
        return "";
    }

    /** True for an HLS playlist, which the segment downloader can read. */
    public static boolean isHlsUrl(String url) {
        if (TextUtils.isEmpty(url)) {
            return false;
        }
        String path = url.toLowerCase(Locale.US);
        int cut = path.indexOf('?');
        if (cut >= 0) {
            path = path.substring(0, cut);
        }
        return path.endsWith(".m3u8");
    }

    /** True for a DASH manifest, which the segment downloader can read. */
    public static boolean isDashUrl(String url) {
        if (TextUtils.isEmpty(url)) {
            return false;
        }
        String path = url.toLowerCase(Locale.US);
        int cut = path.indexOf('?');
        if (cut >= 0) {
            path = path.substring(0, cut);
        }
        return path.endsWith(".mpd");
    }

    public static boolean isStreamUrl(String url) {
        String ext = extensionOf(url);
        return "m3u8".equals(ext) || "mpd".equals(ext);
    }

    public static int kindFor(String mime, String ext) {
        if (contains(STREAM_EXT, ext)) {
            return MediaItem.KIND_STREAM;
        }
        if (contains(VIDEO_EXT, ext)) {
            return MediaItem.KIND_VIDEO;
        }
        if (contains(AUDIO_EXT, ext)) {
            return MediaItem.KIND_AUDIO;
        }
        if (contains(IMAGE_EXT, ext)) {
            return MediaItem.KIND_IMAGE;
        }
        if (!TextUtils.isEmpty(mime)) {
            if (mime.startsWith("video/")) {
                return MediaItem.KIND_VIDEO;
            }
            if (mime.startsWith("audio/")) {
                return MediaItem.KIND_AUDIO;
            }
            if (mime.startsWith("image/")) {
                return MediaItem.KIND_IMAGE;
            }
            if (mime.contains("mpegurl") || mime.contains("dash+xml")) {
                return MediaItem.KIND_STREAM;
            }
        }
        return MediaItem.KIND_OTHER;
    }

    public static String mimeFor(String ext) {
        if (TextUtils.isEmpty(ext)) {
            return "";
        }
        String mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext);
        if (!TextUtils.isEmpty(mime)) {
            return mime;
        }
        if ("m3u8".equals(ext)) {
            return "application/vnd.apple.mpegurl";
        }
        if ("mpd".equals(ext)) {
            return "application/dash+xml";
        }
        if ("mkv".equals(ext)) {
            return "video/x-matroska";
        }
        if ("opus".equals(ext)) {
            return "audio/opus";
        }
        return "";
    }

    public static String extensionFor(String mime) {
        if (TextUtils.isEmpty(mime)) {
            return "";
        }
        String m = mime.toLowerCase(Locale.US);
        if (m.contains(";")) {
            m = m.substring(0, m.indexOf(';')).trim();
        }
        String ext = MimeTypeMap.getSingleton().getExtensionFromMimeType(m);
        if (!TextUtils.isEmpty(ext)) {
            return ext;
        }
        if (m.contains("mpegurl")) {
            return "m3u8";
        }
        if (m.contains("dash+xml")) {
            return "mpd";
        }
        if (m.contains("matroska")) {
            return "mkv";
        }
        if (m.contains("mp4")) {
            return "mp4";
        }
        if (m.contains("mpeg")) {
            return "mp3";
        }
        return "";
    }

    public static String extensionOf(String url) {
        if (TextUtils.isEmpty(url)) {
            return "";
        }
        String path = url;
        int cut = path.indexOf('?');
        if (cut >= 0) {
            path = path.substring(0, cut);
        }
        cut = path.indexOf('#');
        if (cut >= 0) {
            path = path.substring(0, cut);
        }
        int slash = path.lastIndexOf('/');
        String last = slash >= 0 ? path.substring(slash + 1) : path;
        int dot = last.lastIndexOf('.');
        if (dot < 0 || dot == last.length() - 1) {
            return "";
        }
        String ext = last.substring(dot + 1).toLowerCase(Locale.US);
        if (ext.length() < 2 || ext.length() > 5) {
            return "";
        }
        for (int i = 0; i < ext.length(); i++) {
            char c = ext.charAt(i);
            if (!Character.isLetterOrDigit(c)) {
                return "";
            }
        }
        return ext;
    }

    public static String guessName(String url, String ext) {
        String name = "snapmedia-file";
        try {
            Uri uri = Uri.parse(url);
            String last = uri.getLastPathSegment();
            if (!TextUtils.isEmpty(last)) {
                name = last;
            }
        } catch (Exception ignored) {
        }
        if (name.length() > 60) {
            name = name.substring(0, 60);
        }
        if (!TextUtils.isEmpty(ext) && !name.toLowerCase(Locale.US).endsWith("." + ext)) {
            name = name + "." + ext;
        }
        return name;
    }

    public static String cleanTitle(String title) {
        if (TextUtils.isEmpty(title)) {
            return "";
        }
        String t = title.trim().replace('/', '-').replace('\\', '-');
        if (t.length() > 90) {
            t = t.substring(0, 90);
        }
        return t;
    }

    private static String queryMime(String url) {
        try {
            String mime = Uri.parse(url).getQueryParameter("mime");
            if (!TextUtils.isEmpty(mime)) {
                return mime;
            }
        } catch (Exception ignored) {
        }
        return "";
    }

    private static boolean contains(String[] values, String value) {
        if (TextUtils.isEmpty(value)) {
            return false;
        }
        for (String v : values) {
            if (v.equals(value)) {
                return true;
            }
        }
        return false;
    }
}
