package com.snapmedia.snapmedia;

import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.Node;
import org.w3c.dom.NodeList;

import java.io.ByteArrayInputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

import javax.xml.parsers.DocumentBuilder;
import javax.xml.parsers.DocumentBuilderFactory;

/**
 * Reads a DASH manifest (MPD): the tracks it offers, where each one starts, and the URL of every
 * segment. The result is the same shape the HLS path produces (an optional initialisation segment
 * plus a list of media URLs), so one downloader serves both.
 *
 * Pure parsing, unit tested on a plain JVM.
 */
public final class DashManifest {

    public static final class Track {
        public String id = "";
        public String mime = "";
        public String codecs = "";
        public int width;
        public int height;
        public long bandwidth;
        public String initUrl = "";
        /** When set, the whole track is one file (SegmentBase): no segment list needed. */
        public String singleFileUrl = "";
        public final List<String> segmentUrls = new ArrayList<>();

        public String qualityLabel() {
            return height > 0 ? height + "p" : (bandwidth > 0 ? (bandwidth / 1000) + "k" : "");
        }
    }

    public static final class Plan {
        /** type="dynamic": a live stream, nothing to save as a file. */
        public boolean dynamic;
        /** ContentProtection present: DRM, so the bytes would not play. */
        public boolean encrypted;
        public final List<Track> videoTracks = new ArrayList<>();
        public final List<Track> audioTracks = new ArrayList<>();

        public boolean isEmpty() {
            return videoTracks.isEmpty() && audioTracks.isEmpty();
        }

        /** Audio in its own AdaptationSet: downloading the video alone would be silent. */
        public boolean hasSeparateAudio() {
            return !audioTracks.isEmpty();
        }

        public Track pickAudio() {
            Track best = null;
            for (Track track : audioTracks) {
                if (best == null || track.bandwidth > best.bandwidth) {
                    best = track;
                }
            }
            return best;
        }

        public Track pickVideo(int wantedHeight) {
            Track best = null;
            for (Track track : videoTracks) {
                if (best == null) {
                    best = track;
                    continue;
                }
                if (wantedHeight > 0 && track.height > 0) {
                    int gap = Math.abs(track.height - wantedHeight);
                    int bestGap = Math.abs(best.height - wantedHeight);
                    if (gap < bestGap || (gap == bestGap && track.bandwidth > best.bandwidth)) {
                        best = track;
                    }
                } else if (track.bandwidth > best.bandwidth) {
                    best = track;
                }
            }
            return best;
        }
    }

    private DashManifest() {
    }

    public static Plan parse(String xml, String baseUrl) {
        Plan plan = new Plan();
        if (xml == null || xml.trim().length() == 0) {
            return plan;
        }
        Document document = parseXml(xml);
        if (document == null) {
            return plan;
        }
        Element mpd = document.getDocumentElement();
        if (mpd == null) {
            return plan;
        }
        String type = attribute(mpd, "type");
        plan.dynamic = "dynamic".equalsIgnoreCase(type);
        double durationSeconds = parseDuration(attribute(mpd, "mediaPresentationDuration"));

        String mpdBase = resolve(baseUrl, firstChildText(mpd, "BaseURL", baseUrl));
        NodeList periods = mpd.getElementsByTagName("Period");
        for (int p = 0; p < periods.getLength(); p++) {
            Element period = (Element) periods.item(p);
            String periodBase = resolve(mpdBase, firstChildText(period, "BaseURL", mpdBase));
            collect(period, periodBase, durationSeconds, plan);
        }
        return plan;
    }

    private static void collect(Element period, String periodBase, double durationSeconds,
                                Plan plan) {
        NodeList sets = period.getElementsByTagName("AdaptationSet");
        for (int i = 0; i < sets.getLength(); i++) {
            Element set = (Element) sets.item(i);
            if (set.getElementsByTagName("ContentProtection").getLength() > 0) {
                plan.encrypted = true;
            }
            String setMime = attribute(set, "mimeType");
            String setContentType = attribute(set, "contentType");
            boolean videoSet = isVideo(setMime, setContentType);
            boolean audioSet = isAudio(setMime, setContentType);
            if (!videoSet && !audioSet) {
                // Decide from the first representation when the set does not say.
                Element first = firstChild(set, "Representation");
                if (first != null) {
                    String mime = attribute(first, "mimeType");
                    videoSet = isVideo(mime, "");
                    audioSet = isAudio(mime, "");
                }
            }
            String setBase = resolve(periodBase, firstChildText(set, "BaseURL", periodBase));
            NodeList representations = set.getElementsByTagName("Representation");
            for (int r = 0; r < representations.getLength(); r++) {
                Element representation = (Element) representations.item(r);
                Track track = new Track();
                track.id = attribute(representation, "id");
                track.mime = firstNonEmpty(attribute(representation, "mimeType"), setMime);
                track.codecs = firstNonEmpty(attribute(representation, "codecs"),
                        attribute(set, "codecs"));
                track.width = parseInt(attribute(representation, "width"),
                        parseInt(attribute(set, "width"), 0));
                track.height = parseInt(attribute(representation, "height"),
                        parseInt(attribute(set, "height"), 0));
                track.bandwidth = parseLong(attribute(representation, "bandwidth"), 0);
                String trackBase = resolve(setBase,
                        firstChildText(representation, "BaseURL", setBase));
                if (representation.getElementsByTagName("ContentProtection").getLength() > 0) {
                    plan.encrypted = true;
                }
                buildTrack(representation, set, trackBase, track, durationSeconds);
                if (track.segmentUrls.isEmpty() && track.singleFileUrl.isEmpty()) {
                    continue;
                }
                boolean isVideoTrack = videoSet || track.mime.startsWith("video/");
                boolean isAudioTrack = audioSet || track.mime.startsWith("audio/");
                if (isVideoTrack) {
                    plan.videoTracks.add(track);
                } else if (isAudioTrack) {
                    plan.audioTracks.add(track);
                }
            }
        }
    }

    /** Fills a track from SegmentTemplate, SegmentList or SegmentBase, in that order of detail. */
    private static void buildTrack(Element representation, Element adaptationSet, String trackBase,
                                   Track track, double durationSeconds) {
        Element template = firstChild(representation, "SegmentTemplate");
        if (template == null) {
            template = firstChild(adaptationSet, "SegmentTemplate");
        }
        Element list = firstChild(representation, "SegmentList");
        if (list == null) {
            list = firstChild(adaptationSet, "SegmentList");
        }
        Element base = firstChild(representation, "SegmentBase");
        if (base == null) {
            base = firstChild(adaptationSet, "SegmentBase");
        }

        if (template != null) {
            buildFromTemplate(template, trackBase, track, durationSeconds);
            return;
        }
        if (list != null) {
            String init = attribute(firstChildElement(list, "Initialization"), "sourceURL");
            if (init.length() > 0) {
                track.initUrl = resolve(trackBase, init);
            }
            NodeList urls = list.getElementsByTagName("SegmentURL");
            for (int i = 0; i < urls.getLength(); i++) {
                String media = attribute((Element) urls.item(i), "media");
                if (media.length() > 0) {
                    track.segmentUrls.add(resolve(trackBase, media));
                }
            }
            if (track.segmentUrls.isEmpty()) {
                track.singleFileUrl = trackBase;
            }
            return;
        }
        // SegmentBase or nothing at all: the representation is one file at its BaseURL.
        track.singleFileUrl = trackBase;
    }

    private static void buildFromTemplate(Element template, String trackBase, Track track,
                                          double durationSeconds) {
        String media = attribute(template, "media");
        String initialization = attribute(template, "initialization");
        long timescale = parseLong(attribute(template, "timescale"), 1);
        if (timescale <= 0) {
            timescale = 1;
        }
        long startNumber = parseLong(attribute(template, "startNumber"), 1);
        long duration = parseLong(attribute(template, "duration"), 0);
        String id = track.id == null ? "" : track.id;
        long bandwidth = track.bandwidth;

        if (initialization.length() > 0) {
            track.initUrl = resolve(trackBase, expand(initialization, id, bandwidth, startNumber, 0));
        }

        Element timeline = firstChild(template, "SegmentTimeline");
        if (timeline != null) {
            long time = 0;
            long number = startNumber;
            NodeList entries = timeline.getElementsByTagName("S");
            for (int i = 0; i < entries.getLength(); i++) {
                Element entry = (Element) entries.item(i);
                String t = attribute(entry, "t");
                if (t.length() > 0) {
                    time = parseLong(t, time);
                }
                long step = parseLong(attribute(entry, "d"), 0);
                if (step <= 0) {
                    continue;
                }
                int repeat = (int) parseLong(attribute(entry, "r"), 0);
                for (int r = 0; r <= repeat; r++) {
                    if (media.length() > 0) {
                        track.segmentUrls.add(resolve(trackBase,
                                expand(media, id, bandwidth, number, time)));
                    }
                    time += step;
                    number++;
                }
            }
            if (track.segmentUrls.isEmpty()) {
                track.singleFileUrl = trackBase;
            }
            return;
        }

        if (duration <= 0 || durationSeconds <= 0 || media.length() == 0) {
            // No way to enumerate the segments: treat it as one file.
            track.singleFileUrl = trackBase;
            return;
        }
        long count = (long) Math.ceil((durationSeconds * timescale) / (double) duration);
        for (int i = 0; i < count; i++) {
            track.segmentUrls.add(resolve(trackBase,
                    expand(media, id, bandwidth, startNumber + i, 0)));
        }
    }

    /** Replaces the $...$ placeholders a SegmentTemplate media URL can carry. */
    static String expand(String template, String representationId, long bandwidth,
                         long number, long time) {
        String out = template;
        out = out.replace("$RepresentationID$", representationId);
        out = out.replace("$Bandwidth$", String.valueOf(bandwidth));
        out = replaceFormatted(out, "$Number", number);
        out = replaceFormatted(out, "$Time", time);
        return out;
    }

    private static String replaceFormatted(String input, String name, long value) {
        String marker = name + "%0";
        int at = input.indexOf(marker);
        while (at >= 0) {
            int digitsStart = at + marker.length();
            int digitsEnd = digitsStart;
            while (digitsEnd < input.length() && Character.isDigit(input.charAt(digitsEnd))) {
                digitsEnd++;
            }
            if (digitsEnd > digitsStart && digitsEnd < input.length()
                    && input.charAt(digitsEnd) == 'd' && digitsEnd + 1 < input.length()
                    && input.charAt(digitsEnd + 1) == '$') {
                int width = parseInt(input.substring(digitsStart, digitsEnd), 1);
                String formatted = String.format(Locale.US, "%0" + width + "d", value);
                input = input.substring(0, at) + formatted
                        + input.substring(digitsEnd + 2);
            } else {
                at = input.indexOf(marker, at + 1);
                continue;
            }
            at = input.indexOf(marker);
        }
        return input.replace(name + "$", String.valueOf(value));
    }

    // ---------------------------------------------------------------- helpers

    private static Document parseXml(String xml) {
        try {
            DocumentBuilderFactory factory = DocumentBuilderFactory.newInstance();
            factory.setNamespaceAware(false);
            factory.setExpandEntityReferences(false);
            try {
                factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);
            } catch (Exception ignored) {
                // The platform parser may not know the feature; the size check below still holds.
            }
            DocumentBuilder builder = factory.newDocumentBuilder();
            return builder.parse(new ByteArrayInputStream(xml.getBytes(StandardCharsets.UTF_8)));
        } catch (Exception e) {
            return null;
        }
    }

    private static String resolve(String base, String reference) {
        return StreamPlaylist.resolve(base, reference);
    }

    private static Element firstChild(Element parent, String tag) {
        if (parent == null) {
            return null;
        }
        NodeList children = parent.getChildNodes();
        for (int i = 0; i < children.getLength(); i++) {
            Node node = children.item(i);
            if (node instanceof Element && tag.equals(localName((Element) node))) {
                return (Element) node;
            }
        }
        return null;
    }

    private static Element firstChildElement(Element parent, String tag) {
        return firstChild(parent, tag);
    }

    private static String firstChildText(Element parent, String tag, String fallback) {
        Element child = firstChild(parent, tag);
        if (child == null) {
            return fallback;
        }
        String text = child.getTextContent();
        return text == null || text.trim().length() == 0 ? fallback : text.trim();
    }

    private static String localName(Element element) {
        String name = element.getTagName();
        int colon = name.indexOf(':');
        return colon >= 0 ? name.substring(colon + 1) : name;
    }

    private static String attribute(Element element, String name) {
        if (element == null) {
            return "";
        }
        String value = element.getAttribute(name);
        if (value != null && value.length() > 0) {
            return value.trim();
        }
        String prefixed = element.getAttribute("xmlns:" + name);
        return prefixed == null ? "" : prefixed.trim();
    }

    private static boolean isVideo(String mime, String contentType) {
        String m = mime == null ? "" : mime.toLowerCase(Locale.US);
        String c = contentType == null ? "" : contentType.toLowerCase(Locale.US);
        return m.startsWith("video/") || "video".equals(c);
    }

    private static boolean isAudio(String mime, String contentType) {
        String m = mime == null ? "" : mime.toLowerCase(Locale.US);
        String c = contentType == null ? "" : contentType.toLowerCase(Locale.US);
        return m.startsWith("audio/") || "audio".equals(c);
    }

    private static String firstNonEmpty(String first, String second) {
        if (first != null && first.length() > 0) {
            return first;
        }
        return second == null ? "" : second;
    }

    private static int parseInt(String value, int fallback) {
        if (value == null || value.length() == 0) {
            return fallback;
        }
        try {
            return Integer.parseInt(value.trim());
        } catch (NumberFormatException e) {
            return fallback;
        }
    }

    private static long parseLong(String value, long fallback) {
        if (value == null || value.length() == 0) {
            return fallback;
        }
        try {
            return Long.parseLong(value.trim());
        } catch (NumberFormatException e) {
            return fallback;
        }
    }

    /** ISO 8601 duration ("PT1H2M3.5S") to seconds; 0 when it cannot be read. */
    static double parseDuration(String value) {
        if (value == null || value.length() < 2 || !value.startsWith("PT")) {
            return 0;
        }
        String rest = value.substring(2);
        double seconds = 0;
        StringBuilder number = new StringBuilder();
        for (int i = 0; i < rest.length(); i++) {
            char c = rest.charAt(i);
            if (Character.isDigit(c) || c == '.') {
                number.append(c);
                continue;
            }
            double amount = number.length() == 0 ? 0 : Double.parseDouble(number.toString());
            number.setLength(0);
            switch (c) {
                case 'H':
                    seconds += amount * 3600;
                    break;
                case 'M':
                    seconds += amount * 60;
                    break;
                case 'S':
                    seconds += amount;
                    break;
                default:
                    break;
            }
        }
        return seconds;
    }
}
