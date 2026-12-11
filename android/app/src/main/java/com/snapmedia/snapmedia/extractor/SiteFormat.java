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
    /**
     * The audio stream the picker should join onto this video-only format, and what it is.
     * Empty on a format that already carries sound, on audio and image formats, and on a
     * video-only stream that no audio in this result can be muxed with: MediaMuxer copies
     * samples without re-encoding, so it only joins H.264 video with AAC audio in an MP4.
     * An empty pair is the extractor saying "this row cannot be given sound", which is what
     * the picker needs to hide it instead of offering a silent file.
     */
    public String audioUrl = "";
    public String audioMime = "";
    public String audioExtension = "";
    /**
     * The headers that audio URL needs. The media hosts are not always as forgiving as they look:
     * a request without the User-Agent of the client that minted the URL, or without the Referer,
     * can come back 403. These travel with the pair so the audio request is made exactly like the
     * video one.
     */
    public final Map<String, String> audioHeaders = new HashMap<>();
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

    /** Attaches the audio stream this video-only format should be muxed with. */
    public SiteFormat withAudioTrack(String url, String mime, String extension) {
        audioUrl = url == null ? "" : url;
        audioMime = mime == null ? "" : mime;
        audioExtension = extension == null ? "" : extension;
        return this;
    }

    /** Attaches the audio stream and the headers its request needs. */
    public SiteFormat withAudioTrack(String url, String mime, String extension,
                                     Map<String, String> headers) {
        withAudioTrack(url, mime, extension);
        if (headers != null) {
            audioHeaders.putAll(headers);
        }
        return this;
    }

    /** True when this format can be downloaded with sound by joining a second stream. */
    public boolean hasAudioPair() {
        return audioUrl != null && audioUrl.length() > 0;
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
