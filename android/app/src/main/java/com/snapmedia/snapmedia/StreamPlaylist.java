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

        public String qualityLabel() {
            return height > 0 ? height + "p" : (bandwidth > 0 ? (bandwidth / 1000) + "k" : "");
        }
    }

    public static final class Segment {
        public String uri = "";
        public double duration;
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
                continue;
            }
            if (line.startsWith("#EXT-X-MEDIA")) {
                String attributes = attributesOf(line);
                String type = value(attributes, "TYPE");
                String uri = value(attributes, "URI");
                if (uri != null && "AUDIO".equalsIgnoreCase(type)) {
                    pendingAudio = resolve(baseUrl, uri);
                    String codecs = value(attributes, "CODECS");
                    pendingAudioCodecs = codecs == null ? "" : codecs.replace("\"", "");
                }
                continue;
            }
            if (line.startsWith("#EXT-X-MAP")) {
                String attributes = attributesOf(line);
                String uri = value(attributes, "URI");
                if (uri != null) {
                    playlist.initUri = resolve(baseUrl, uri);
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
                playlist.byteRanges = true;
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
                playlist.segments.get(playlist.segments.size() - 1).uri = resolve(baseUrl, line);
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
