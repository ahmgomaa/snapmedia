package com.snapmedia.snapmedia.extractor.site.youtube;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Reads the master playlist an Apple InnerTube client hands back.
 *
 * The app's segment downloader already parses HLS and picks a variant by height, so this class does
 * not download anything: it reads the ladder once, at resolve time, so the picker can offer a row
 * per resolution instead of one opaque "HLS" choice. The rows all point at the same master, and the
 * height on the row is what the downloader uses to pick the variant again.
 */
final class HlsMaster {

    /** One EXT-X-STREAM-INF entry. */
    static final class Variant {
        int width;
        int height;
        int bandwidthKbps;
        String codecs = "";
        /** The media playlist this variant points at. */
        String uri = "";

        String label() {
            return height > 0 ? height + "p" : (bandwidthKbps > 0 ? bandwidthKbps + "k" : "stream");
        }

        /** H.264 is the codec the app can join with AAC through MediaMuxer. */
        boolean h264() {
            String c = codecs.toLowerCase(Locale.US);
            return c.contains("avc1") || c.contains("avc3") || c.contains("h264");
        }

        boolean vp9() {
            String c = codecs.toLowerCase(Locale.US);
            return c.contains("vp09") || c.contains("vp9") || c.contains("vp8");
        }
    }

    private static final Pattern RESOLUTION = Pattern.compile("RESOLUTION=(\\d+)x(\\d+)");
    private static final Pattern BANDWIDTH = Pattern.compile("(?:AVERAGE-)?BANDWIDTH=(\\d+)");
    private static final Pattern CODECS = Pattern.compile("CODECS=\"([^\"]*)\"");

    private HlsMaster() {
    }

    /**
     * The variants, best height first, one per height and preferring H.264 at each height.
     * An empty list means the playlist carried no variants, which is not a master at all.
     */
    static List<Variant> variants(String playlist) {
        Map<Integer, Variant> byHeight = new LinkedHashMap<>();
        if (playlist == null || playlist.length() == 0) {
            return new ArrayList<>();
        }
        String[] lines = playlist.split("\r?\n");
        Variant pending = null;
        for (String raw : lines) {
            String line = raw.trim();
            if (line.startsWith("#EXT-X-STREAM-INF")) {
                pending = new Variant();
                Matcher resolution = RESOLUTION.matcher(line);
                if (resolution.find()) {
                    pending.width = parseInt(resolution.group(1));
                    pending.height = parseInt(resolution.group(2));
                }
                Matcher bandwidth = BANDWIDTH.matcher(line);
                if (bandwidth.find()) {
                    pending.bandwidthKbps = parseInt(bandwidth.group(1)) / 1000;
                }
                Matcher codecs = CODECS.matcher(line);
                if (codecs.find()) {
                    pending.codecs = codecs.group(1);
                }
                continue;
            }
            if (pending == null || line.length() == 0 || line.startsWith("#")) {
                continue;
            }
            // The line after a STREAM-INF tag is its media playlist. The downloader follows it
            // itself; keeping the address lets the site read the ladder's durations for a size.
            pending.uri = line;
            Variant known = byHeight.get(pending.height);
            if (known == null || (!known.h264() && pending.h264())) {
                byHeight.put(pending.height, pending);
            }
            pending = null;
        }
        List<Variant> out = new ArrayList<>(byHeight.values());
        out.sort((a, b) -> Integer.compare(b.height, a.height));
        return out;
    }

    private static int parseInt(String value) {
        try {
            return Integer.parseInt(value);
        } catch (NumberFormatException e) {
            return 0;
        }
    }
}
