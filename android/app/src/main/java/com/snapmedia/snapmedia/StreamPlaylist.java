package com.snapmedia.snapmedia;

import java.net.URI;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

/**
 * Reads an HLS playlist: a master playlist (the quality ladder) or a media playlist (the segments).
 *
 * Pure text parsing so it is unit tested on a plain JVM; the downloader is what fetches the text.
 */
public final class StreamPlaylist {

    public static final class Variant {
        public String uri = "";
        public long bandwidth;
        public int width;
        public int height;
        public String codecs = "";
        /** AUDIO group this variant belongs to (EXT-X-MEDIA GROUP-ID). */
        public String audioGroup = "";

        public String qualityLabel() {
            return height > 0 ? height + "p" : (bandwidth > 0 ? (bandwidth / 1000) + "k" : "");
        }
    }

    public static final class Segment {
        public String uri = "";
        public double duration;
        /** Byte range inside {@link #uri} (EXT-X-BYTERANGE), or -1 for the whole object. */
        public long offset = -1;
        public long length = -1;

        public boolean ranged() {
            return offset >= 0 && length > 0;
        }

        /** What the queue stores: the URL, plus the range when the segment is a slice. */
        public String encode() {
            if (!ranged()) {
                return uri;
            }
            return uri + RANGE_SEPARATOR + offset + "-" + length;
        }
    }

    /** Separator between a URL and its byte range in the encoded segment list. */
    public static final String RANGE_SEPARATOR = "|br=";

    /** The URL half of an encoded segment. */
    public static String urlOf(String encoded) {
        int at = encoded.indexOf(RANGE_SEPARATOR);
        return at < 0 ? encoded : encoded.substring(0, at);
    }

    /** The Range header an encoded segment needs, or null when it is the whole object. */
    public static String rangeOf(String encoded) {
        int at = encoded.indexOf(RANGE_SEPARATOR);
        if (at < 0) {
            return null;
        }
        String spec = encoded.substring(at + RANGE_SEPARATOR.length());
        int dash = spec.indexOf('-');
        if (dash <= 0) {
            return null;
        }
        try {
            long offset = Long.parseLong(spec.substring(0, dash).trim());
            long length = Long.parseLong(spec.substring(dash + 1).trim());
            if (length <= 0) {
                return null;
            }
            return "bytes=" + offset + "-" + (offset + length - 1);
        } catch (NumberFormatException e) {
            return null;
        }
    }

    /** One EXT-X-MEDIA audio rendition. A rendition with no URI is muxed into the variant. */
    public static final class AudioRendition {
        public String group = "";
        public String uri = "";
        public String codecs = "";
    }

    public static final class Playlist {
        public boolean master;
        public final List<Variant> variants = new ArrayList<>();
        public final List<Segment> segments = new ArrayList<>();
        /** fMP4 initialisation segment (#EXT-X-MAP), empty for TS playlists. */
        public String initUri = "";
        /** True when the playlist says the stream is complete; live playlists end without it. */
        public boolean ended;
        /** EXT-X-MEDIA audio rendition, when the master points at a separate audio track. */
        public String audioUri = "";
        public String audioCodecs = "";
        /** Every audio rendition, by group id, so a variant can be told muxed audio from split. */
        public final java.util.Map<String, List<AudioRendition>> audioGroups =
                new java.util.LinkedHashMap<>();

        /** The audio playlist for this variant when its audio is separate, else "". */
        public String audioRenditionFor(Variant variant) {
            if (!splitAudio(variant)) {
                return "";
            }
            List<AudioRendition> renditions = audioGroups.get(variant.audioGroup);
            if (renditions == null) {
                return "";
            }
            for (AudioRendition rendition : renditions) {
                if (!rendition.uri.isEmpty()) {
                    return rendition.uri;
                }
            }
            return "";
        }

        /**
         * True when this variant's audio lives in a separate playlist, which would make the
         * download silent. A group that has a rendition without a URI carries its audio inside
         * the variant (Apple's bipbop ladder is exactly that), so it is not split.
         */
        public boolean splitAudio(Variant variant) {
            if (variant == null || variant.audioGroup == null || variant.audioGroup.isEmpty()) {
                return false;
            }
            List<AudioRendition> renditions = audioGroups.get(variant.audioGroup);
            if (renditions == null || renditions.isEmpty()) {
                return false;
            }
            for (AudioRendition rendition : renditions) {
                if (rendition.uri.isEmpty()) {
                    return false;
                }
            }
            return true;
        }
        /** EXT-X-KEY with a real method: the segments are ciphertext. */
        public boolean encrypted;
        /** EXT-X-BYTERANGE: several segments share one object. */
        public boolean byteRanges;

        public boolean isEmpty() {
            return variants.isEmpty() && segments.isEmpty();
        }

        public double totalDuration() {
            double total = 0;
            for (Segment segment : segments) {
                total += segment.duration;
            }
            return total;
        }
    }

    private StreamPlaylist() {
    }

    public static Playlist parse(String text, String baseUrl) {
        Playlist playlist = new Playlist();
        if (text == null) {
            return playlist;
        }
        String[] lines = text.split("\\r?\\n");
        String pendingVariantUri = "";
        Variant pendingVariant = null;
        String pendingAudio = "";
        String pendingAudioCodecs = "";
        String pendingRange = null;
        long lastRangeEnd = -1;

        for (String raw : lines) {
            String line = raw.trim();
            if (line.length() == 0) {
                continue;
            }
            if (line.startsWith("#EXT-X-STREAM-INF")) {
                playlist.master = true;
                pendingVariant = new Variant();
                String attributes = attributesOf(line);
                pendingVariant.bandwidth = parseLong(value(attributes, "BANDWIDTH"));
                String resolution = value(attributes, "RESOLUTION");
                if (resolution != null && resolution.contains("x")) {
                    String[] parts = resolution.toLowerCase(Locale.US).split("x");
                    pendingVariant.width = parseInt(parts[0]);
                    pendingVariant.height = parseInt(parts[1]);
                }
                String codecs = value(attributes, "CODECS");
                pendingVariant.codecs = codecs == null ? "" : codecs.replace("\"", "");
                String audio = value(attributes, "AUDIO");
                pendingVariant.audioGroup = audio == null ? "" : audio;
                continue;
            }
            if (line.startsWith("#EXT-X-MEDIA")) {
                String attributes = attributesOf(line);
                String type = value(attributes, "TYPE");
                String uri = value(attributes, "URI");
                if ("AUDIO".equalsIgnoreCase(type)) {
                    AudioRendition rendition = new AudioRendition();
                    String group = value(attributes, "GROUP-ID");
                    rendition.group = group == null ? "" : group;
                    rendition.uri = uri == null ? "" : resolve(baseUrl, uri);
                    String codecs = value(attributes, "CODECS");
                    rendition.codecs = codecs == null ? "" : codecs.replace("\"", "");
                    List<AudioRendition> list = playlist.audioGroups.get(rendition.group);
                    if (list == null) {
                        list = new ArrayList<>();
                        playlist.audioGroups.put(rendition.group, list);
                    }
                    list.add(rendition);
                    if (!rendition.uri.isEmpty() && pendingAudio.isEmpty()) {
                        pendingAudio = rendition.uri;
                        pendingAudioCodecs = rendition.codecs;
                    }
                }
                continue;
            }
            if (line.startsWith("#EXT-X-MAP")) {
                String attributes = attributesOf(line);
                String uri = value(attributes, "URI");
                if (uri != null) {
                    String resolved = resolve(baseUrl, uri);
                    String range = value(attributes, "BYTERANGE");
                    if (range != null && range.length() > 0) {
                        playlist.initUri = encodeRange(resolved, range, -1);
                    } else {
                        playlist.initUri = resolved;
                    }
                }
                continue;
            }
            if (line.startsWith("#EXT-X-KEY")) {
                String attributes = attributesOf(line);
                String method = value(attributes, "METHOD");
                if (method != null && !"NONE".equalsIgnoreCase(method)) {
                    playlist.encrypted = true;
                }
                continue;
            }
            if (line.startsWith("#EXT-X-BYTERANGE")) {
                // Applies to the next URI line; a missing offset continues the previous object.
                pendingRange = line.substring(line.indexOf(':') + 1).trim();
                continue;
            }
            if (line.startsWith("#EXT-X-ENDLIST")) {
                playlist.ended = true;
                continue;
            }
            if (line.startsWith("#EXTINF")) {
                double duration = 0;
                int comma = line.indexOf(':');
                if (comma >= 0) {
                    String rest = line.substring(comma + 1);
                    int end = rest.indexOf(',');
                    String number = end >= 0 ? rest.substring(0, end) : rest;
                    try {
                        duration = Double.parseDouble(number.trim());
                    } catch (NumberFormatException ignored) {
                    }
                }
                Segment segment = new Segment();
                segment.duration = duration;
                playlist.segments.add(segment);
                continue;
            }
            if (line.startsWith("#")) {
                continue;
            }
            // A bare URI line: the variant after EXT-X-STREAM-INF, or the segment after EXTINF.
            if (pendingVariant != null) {
                pendingVariant.uri = resolve(baseUrl, line);
                playlist.variants.add(pendingVariant);
                pendingVariant = null;
                pendingVariantUri = "";
            } else if (!playlist.segments.isEmpty()
                    && playlist.segments.get(playlist.segments.size() - 1).uri.isEmpty()) {
                Segment last = playlist.segments.get(playlist.segments.size() - 1);
                last.uri = resolve(baseUrl, line);
                if (pendingRange != null) {
                    long previousEnd = lastRangeEnd;
                    applyRange(last, pendingRange, previousEnd);
                    if (last.ranged()) {
                        lastRangeEnd = last.offset + last.length;
                    }
                    pendingRange = null;
                }
            }
        }
        playlist.audioUri = pendingAudio;
        playlist.audioCodecs = pendingAudioCodecs;
        if (!pendingVariantUri.isEmpty()) {
            // Unreachable today; kept so a stray URI is not silently dropped.
            Variant variant = new Variant();
            variant.uri = pendingVariantUri;
            playlist.variants.add(variant);
        }
        playlist.segments.removeIf(segment -> segment.uri.isEmpty());
        for (Segment segment : playlist.segments) {
            if (segment.ranged()) {
                playlist.byteRanges = true;
                break;
            }
        }
        playlist.variants.removeIf(variant -> variant.uri.isEmpty());
        return playlist;
    }

    /** The variant closest to a wanted height, preferring the highest bandwidth at that height. */
    public static Variant pick(Playlist playlist, int wantedHeight) {
        if (playlist == null || playlist.variants.isEmpty()) {
            return null;
        }
        Variant best = null;
        for (Variant variant : playlist.variants) {
            if (best == null) {
                best = variant;
                continue;
            }
            if (wantedHeight > 0 && variant.height > 0) {
                int bestGap = Math.abs(best.height - wantedHeight);
                int gap = Math.abs(variant.height - wantedHeight);
                if (gap < bestGap || (gap == bestGap && variant.bandwidth > best.bandwidth)) {
                    best = variant;
                }
            } else if (variant.bandwidth > best.bandwidth) {
                best = variant;
            }
        }
        return best;
    }

    private static void applyRange(Segment segment, String spec, long previousEnd) {
        String value = spec.trim();
        int at = value.indexOf('@');
        try {
            if (at >= 0) {
                segment.length = Long.parseLong(value.substring(0, at).trim());
                segment.offset = Long.parseLong(value.substring(at + 1).trim());
            } else {
                segment.length = Long.parseLong(value);
                // Without an offset the range continues the previous segment of the same object.
                segment.offset = previousEnd >= 0 ? previousEnd : 0;
            }
        } catch (NumberFormatException e) {
            segment.offset = -1;
            segment.length = -1;
        }
    }

    private static String encodeRange(String url, String spec, long previousEnd) {
        Segment holder = new Segment();
        holder.uri = url;
        applyRange(holder, spec, previousEnd);
        return holder.encode();
    }

    /** Absolute URL for a relative one, using the playlist's own URL as the base. */
    public static String resolve(String baseUrl, String reference) {
        if (reference == null || reference.length() == 0) {
            return "";
        }
        String ref = reference.trim();
        if (ref.startsWith("http://") || ref.startsWith("https://")) {
            return ref;
        }
        try {
            URI base = URI.create(baseUrl);
            return base.resolve(ref).toString();
        } catch (Exception e) {
            int slash = baseUrl == null ? -1 : baseUrl.lastIndexOf('/');
            if (slash < 0) {
                return ref;
            }
            return baseUrl.substring(0, slash + 1) + ref;
        }
    }

    /** The text after the colon, with the tag name removed. */
    private static String attributesOf(String line) {
        int colon = line.indexOf(':');
        return colon < 0 ? "" : line.substring(colon + 1);
    }

    private static String value(String attributes, String key) {
        if (attributes == null || attributes.length() == 0) {
            return null;
        }
        String[] parts = splitAttributes(attributes);
        for (String part : parts) {
            int equals = part.indexOf('=');
            if (equals <= 0) {
                continue;
            }
            String name = part.substring(0, equals).trim();
            if (name.equalsIgnoreCase(key)) {
                String value = part.substring(equals + 1).trim();
                if (value.length() >= 2 && value.startsWith("\"") && value.endsWith("\"")) {
                    // URI="audio/en.m3u8" keeps its quotes otherwise, and the URL 404s.
                    value = value.substring(1, value.length() - 1);
                }
                return value;
            }
        }
        return null;
    }

    /** Splits on commas that are not inside a quoted value (CODECS="avc1.4d401f,mp4a.40.2"). */
    private static String[] splitAttributes(String attributes) {
        List<String> parts = new ArrayList<>();
        StringBuilder current = new StringBuilder();
        boolean quoted = false;
        for (int i = 0; i < attributes.length(); i++) {
            char c = attributes.charAt(i);
            if (c == '"') {
                quoted = !quoted;
                current.append(c);
            } else if (c == ',' && !quoted) {
                parts.add(current.toString());
                current.setLength(0);
            } else {
                current.append(c);
            }
        }
        if (current.length() > 0) {
            parts.add(current.toString());
        }
        return parts.toArray(new String[0]);
    }

    private static long parseLong(String value) {
        if (value == null) {
            return 0;
        }
        try {
            return Long.parseLong(value.trim());
        } catch (NumberFormatException e) {
            return 0;
        }
    }

    private static int parseInt(String value) {
        if (value == null) {
            return 0;
        }
        try {
            return Integer.parseInt(value.trim());
        } catch (NumberFormatException e) {
            return 0;
        }
    }
}
