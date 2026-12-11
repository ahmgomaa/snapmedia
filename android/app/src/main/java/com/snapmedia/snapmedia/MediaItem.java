package com.snapmedia.snapmedia;

/** One downloadable choice: a direct file URL, or a yt-dlp format for a page. */
public class MediaItem {

    public static final int KIND_VIDEO = 0;
    public static final int KIND_AUDIO = 1;
    public static final int KIND_IMAGE = 2;
    public static final int KIND_STREAM = 3;
    public static final int KIND_OTHER = 4;

    public final String url;
    public final String pageUrl;
    public final String title;
    public final String mime;
    public final String extension;
    public final int kind;
    public final int width;
    public final int height;
    public final long sizeHint;
    public final String origin;
    /** yt-dlp format selector, for example "137+140" or "bestaudio". Null for direct files. */
    public final String formatSelector;
    /** True when this has to go through yt-dlp instead of the system download manager. */
    public boolean extractor;

    /**
     * True when {@link #sizeHint} was worked out from the stream's own numbers instead of being
     * stated by the site. The picker marks such a size as an estimate.
     */
    public boolean sizeApproximate;
    /** Extra request headers the site needs (Referer, User-Agent) when downloading. */
    public final java.util.Map<String, String> headers = new java.util.LinkedHashMap<>();

    /**
     * The audio-only stream that belongs with this video-only one. Set by the picker when a
     * resolution row means "this with sound"; the engine downloads both and muxes them.
     */
    public String audioUrl = "";
    public String audioMime = "";
    public String audioExtension = "";
    public final java.util.Map<String, String> audioHeaders = new java.util.LinkedHashMap<>();

    public boolean hasAudioTrack() {
        return audioUrl != null && audioUrl.length() > 0;
    }

    public MediaItem(String url, String pageUrl, String title, String mime, String extension,
                     int kind, int width, int height, long sizeHint, String origin) {
        this(url, pageUrl, title, mime, extension, kind, width, height, sizeHint, origin, null, false);
    }

    public MediaItem(String url, String pageUrl, String title, String mime, String extension,
                     int kind, int width, int height, long sizeHint, String origin,
                     String formatSelector, boolean extractor) {
        this.url = url;
        this.pageUrl = pageUrl;
        this.title = title;
        this.mime = mime;
        this.extension = extension;
        this.kind = kind;
        this.width = width;
        this.height = height;
        this.sizeHint = sizeHint;
        this.origin = origin;
        this.formatSelector = formatSelector;
        this.extractor = extractor;
    }

    public boolean isStream() {
        return kind == KIND_STREAM && !extractor;
    }

    public String qualityLabel() {
        if (height > 0) {
            return height + "p";
        }
        return MediaDetector.qualityFromUrl(url);
    }

    public String badge() {
        if (extension != null && extension.length() > 0 && extension.length() <= 4) {
            return extension.toUpperCase();
        }
        switch (kind) {
            case KIND_VIDEO:
                return "VID";
            case KIND_AUDIO:
                return "AUD";
            case KIND_IMAGE:
                return "IMG";
            case KIND_STREAM:
                return "HLS";
            default:
                return "FILE";
        }
    }

    public String kindLabel() {
        switch (kind) {
            case KIND_VIDEO:
                return "video";
            case KIND_AUDIO:
                return "audio only";
            case KIND_IMAGE:
                return "image";
            case KIND_STREAM:
                return "stream";
            default:
                return "file";
        }
    }

    public String metaLine() {
        StringBuilder sb = new StringBuilder();
        sb.append(kindLabel());
        String quality = qualityLabel();
        if (quality != null && quality.length() > 0 && kind != KIND_AUDIO) {
            sb.append(" - ").append(quality);
        }
        if (sizeHint > 0) {
            sb.append(" - ").append(Formats.bytes(sizeHint));
        }
        if (extractor && formatSelector != null && formatSelector.contains("+")) {
            sb.append(" - merged");
        }
        return sb.toString();
    }
}
