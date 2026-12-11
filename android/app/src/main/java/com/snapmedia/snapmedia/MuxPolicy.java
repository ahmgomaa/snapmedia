package com.snapmedia.snapmedia;

import java.util.Locale;

/**
 * Decides whether a video-only stream and an audio-only stream can be joined into one file with
 * the tools the app ships. MediaMuxer copies samples without re-encoding, so it only handles
 * H.264 video and AAC audio in an MP4 container. Anything else (VP9, AV1, Opus, WebM) is refused
 * up front: a silent file is worse than a clear "pick another quality".
 *
 * Pure logic, unit tested on a plain JVM.
 */
public final class MuxPolicy {

    public static final int NONE = 0;
    /** Copy both tracks into one MP4 with MediaMuxer. */
    public static final int MP4_MUXER = 1;

    private MuxPolicy() {
    }

    public static boolean isH264(String mime, String extension) {
        String m = lower(mime);
        String e = lower(extension);
        if (m.contains("avc") || m.contains("h264") || m.contains("video/x-264")) {
            return true;
        }
        if (m.contains("webm") || m.contains("vp9") || m.contains("vp8") || m.contains("av01")
                || m.contains("av1") || m.contains("hevc") || m.contains("h265")) {
            return false;
        }
        if ("webm".equals(e) || "mkv".equals(e)) {
            return false;
        }
        // An mp4/m4v stream from these extractors is H.264; nothing else is offered in that box.
        return "mp4".equals(e) || "m4v".equals(e) || m.contains("video/mp4") || m.isEmpty();
    }

    public static boolean isAac(String mime, String extension) {
        String m = lower(mime);
        String e = lower(extension);
        if (m.contains("aac") || m.contains("mp4a")) {
            return true;
        }
        if (m.contains("opus") || m.contains("vorbis") || m.contains("webm")) {
            return false;
        }
        if ("opus".equals(e) || "ogg".equals(e) || "oga".equals(e) || "webm".equals(e)) {
            return false;
        }
        return "m4a".equals(e) || "aac".equals(e) || m.contains("audio/mp4") || m.isEmpty();
    }

    /**
     * The mime to decide on: what the file's own track says, or the declared mime when the probe
     * could not read that track. Slots come from {@code Mp4Muxer.trackMimes}: 0 is the first video
     * track, 1 the first audio track, and an audio-only file leaves slot 0 empty.
     */
    public static String pick(String[] probed, int slot, String declared) {
        if (probed != null && slot >= 0 && slot < probed.length) {
            String mime = probed[slot];
            if (mime != null && !mime.isEmpty()) {
                return mime;
            }
        }
        return declared == null ? "" : declared;
    }

    public static int modeFor(String videoMime, String videoExtension,
                              String audioMime, String audioExtension) {
        if (isH264(videoMime, videoExtension) && isAac(audioMime, audioExtension)) {
            return MP4_MUXER;
        }
        return NONE;
    }

    /** The codec name to show the user when a pair cannot be muxed. */
    public static String codecLabel(String mime, String extension) {
        String m = lower(mime);
        String e = lower(extension);
        if (m.contains("vp9") || "webm".equals(e)) {
            return "VP9";
        }
        if (m.contains("av01") || m.contains("av1")) {
            return "AV1";
        }
        if (m.contains("opus") || "opus".equals(e)) {
            return "Opus";
        }
        if (m.contains("vorbis")) {
            return "Vorbis";
        }
        if (m.contains("hevc") || m.contains("h265")) {
            return "H.265";
        }
        if (isH264(mime, extension)) {
            return "H.264";
        }
        if (isAac(mime, extension)) {
            return "AAC";
        }
        return e.isEmpty() ? "unknown" : e.toUpperCase(Locale.US);
    }

    private static String lower(String value) {
        return value == null ? "" : value.toLowerCase(Locale.US);
    }
}
