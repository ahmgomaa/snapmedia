package com.snapmedia.snapmedia.extractor;

import java.util.HashMap;
import java.util.Map;

/** One downloadable choice reported by a site extractor. */
public class SiteFormat {
    public static final int VIDEO = 0;
    public static final int AUDIO = 1;
    public static final int IMAGE = 2;
    public static final int STREAM = 3;

    public final String url;
    public final String extension;
    public final String mime;
    public final int kind;
    public final int width;
    public final int height;
    public final long sizeBytes;
    public final int bitrateKbps;
    public final String quality;
    /**
     * Whether a video format carries an audio track. Audio and image formats
     * leave it at the default; a video-only DASH stream sets it false, which
     * is what lets the picker keep silent streams out of the main list.
     */
    public boolean hasAudio = true;
    public final Map<String, String> headers = new HashMap<>();

    public SiteFormat(String url, String extension, String mime, int kind, int width, int height,
                      long sizeBytes, int bitrateKbps, String quality) {
        this.url = url;
        this.extension = extension == null ? "" : extension;
        this.mime = mime == null ? "" : mime;
        this.kind = kind;
        this.width = width;
        this.height = height;
        this.sizeBytes = sizeBytes;
        this.bitrateKbps = bitrateKbps;
        this.quality = quality == null ? "" : quality;
    }

    public SiteFormat withAudio(boolean value) {
        hasAudio = value;
        return this;
    }

    public SiteFormat withHeader(String name, String value) {
        if (name != null && value != null && value.length() > 0) {
            headers.put(name, value);
        }
        return this;
    }

    /** One line for the picker: "720p MP4 - 2.2 Mbps - 4.1 MB". */
    public String label() {
        StringBuilder sb = new StringBuilder();
        if (kind == AUDIO) {
            sb.append(bitrateKbps > 0 ? bitrateKbps + " kbps audio" : "audio only");
        } else {
            if (quality != null && quality.length() > 0) {
                sb.append(quality);
            } else if (height > 0) {
                sb.append(height).append('p');
            } else {
                sb.append("video");
            }
            sb.append(' ').append(extension.toUpperCase());
            if (bitrateKbps > 0) {
                sb.append(" - ").append(String.format(java.util.Locale.US, "%.1f", bitrateKbps / 1000f)).append(" Mbps");
            }
        }
        if (sizeBytes > 0) {
            sb.append(" - ").append(Formats.bytes(sizeBytes));
        }
        return sb.toString();
    }

    /** Kept local so the extractor package does not depend on the share-picker helper. */
    static final class Formats {
        static String bytes(long bytes) {
            if (bytes <= 0) return "";
            if (bytes < 1024) return bytes + " B";
            double kb = bytes / 1024.0;
            if (kb < 1024) return String.format(java.util.Locale.US, "%.0f KB", kb);
            double mb = kb / 1024.0;
            if (mb < 1024) return String.format(java.util.Locale.US, "%.1f MB", mb);
            return String.format(java.util.Locale.US, "%.2f GB", mb / 1024.0);
        }
    }
}
