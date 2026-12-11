package com.snapmedia.snapmedia;

import org.json.JSONObject;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Plain-JVM checks for the parts of the download engine that do not need Android: naming, range
 * splitting, resume arithmetic, speed, header parsing, and the queue's JSON round trip.
 *
 * There is no JUnit dependency in this project's Gradle files (and the download engine does not add
 * one), so this runs as an ordinary main class:
 *
 *   javac -cp android.jar:json.jar -d /tmp/out <the engine sources> DownloadLogicTest.java
 *   java  -cp /tmp/out:json.jar com.snapmedia.snapmedia.DownloadLogicTest
 *
 * It exits non-zero on the first failure, so it works in CI or by hand.
 */
public final class DownloadLogicTest {

    private static int checks = 0;

    public static void main(String[] args) throws Exception {
        naming();
        segments();
        resumeMath();
        speed();
        rateLimit();
        headers();
        taskJson();
        transferDiagnostic();
        muxPolicy();
        hlsPlaylist();
        dashManifest();
        System.out.println("OK: " + checks + " checks passed");
    }

    private static void check(boolean condition, String what) {
        checks++;
        if (!condition) {
            throw new AssertionError("failed: " + what);
        }
    }

    private static void equal(Object expected, Object actual, String what) {
        checks++;
        if (expected == null ? actual != null : !expected.equals(actual)) {
            throw new AssertionError("failed: " + what + " (expected " + expected + ", got " + actual + ")");
        }
    }

    // ------------------------------------------------------------------ naming

    private static void naming() {
        equal("a_b_c", NameAllocator.sanitize("a/b:c"), "reserved characters become underscores");
        equal("no dots", NameAllocator.sanitize("no dots..."), "trailing dots are dropped");
        equal("", NameAllocator.sanitize("   "), "blank names sanitise to nothing");
        equal("snapmedia-file.mp4", NameAllocator.buildName("   ", "mp4"), "blank titles fall back");

        equal("Holiday clip.mp4", NameAllocator.buildName("Holiday clip", "mp4"), "extension appended");
        equal("Holiday clip.mp4", NameAllocator.buildName("Holiday clip.mp4", "mp4"), "no doubled extension");
        equal("Holiday clip.mp4", NameAllocator.buildName("Holiday clip.webm", "mp4"),
                "a stale media extension is replaced, not stacked");
        equal("Episode 1.5.mp4", NameAllocator.buildName("Episode 1.5", "mp4"),
                "a dot inside the title is not an extension");

        StringBuilder longTitle = new StringBuilder();
        for (int i = 0; i < 40; i++) {
            longTitle.append("very long words ");
        }
        String capped = NameAllocator.buildName(longTitle.toString(), "mp4");
        check(capped.endsWith(".mp4"), "a capped name still ends with its extension");
        check(capped.length() <= 94, "a capped name stays under the limit, was " + capped.length());

        equal("Clip.mp4", NameAllocator.unique("Clip.mp4", new ArrayList<>()), "free name is untouched");
        equal("Clip (1).mp4", NameAllocator.unique("Clip.mp4", Arrays.asList("clip.mp4")),
                "case-insensitive clash gets (1)");
        equal("Clip (2).mp4", NameAllocator.unique("Clip.mp4",
                Arrays.asList("Clip.mp4", "clip (1).MP4")), "next free number");
        equal("Clip (1)", NameAllocator.unique("Clip", Arrays.asList("Clip")),
                "a name with no extension still de-duplicates");
    }

    // ------------------------------------------------------------------ segments

    private static void segments() {
        equal(1, SegmentPlan.split(0, 4).size(), "unknown size is one open-ended range");
        equal(-1L, SegmentPlan.split(0, 4).get(0).end, "open-ended range has end -1");
        equal(1, SegmentPlan.split(512 * 1024, 4).size(), "small file stays on one connection");
        equal(4, SegmentPlan.split(8L * 1024 * 1024, 4).size(), "big file splits four ways");

        List<SegmentPlan.Segment> plan = SegmentPlan.split(10L * 1024 * 1024 + 7, 3);
        equal(3, plan.size(), "three segments");
        long covered = 0;
        long cursor = 0;
        for (SegmentPlan.Segment segment : plan) {
            equal(cursor, segment.start, "segments are contiguous");
            check(segment.end >= segment.start, "segment has bytes");
            cursor = segment.end + 1;
            covered += segment.length();
        }
        equal(10L * 1024 * 1024 + 7, covered, "segments cover the whole file exactly");

        equal(1, SegmentPlan.connectionsFor(0, 4), "unknown size gets one connection");
        equal(1, SegmentPlan.connectionsFor(1024, 4), "tiny file gets one connection");
        equal(6, SegmentPlan.connectionsFor(100L * 1024 * 1024, 6), "connection count is capped by the setting");
        equal(4, SegmentPlan.connectionsFor(100L * 1024 * 1024, 4), "connection count honours the maximum");

        SegmentPlan.Segment middle = plan.get(1);
        middle.done = 1024;
        equal("bytes=" + (middle.start + 1024) + "-" + middle.end, middle.rangeHeader(),
                "range header starts after the bytes already written");
    }

    // ------------------------------------------------------------------ resume

    private static void resumeMath() {
        List<SegmentPlan.Segment> plan = SegmentPlan.split(4L * 1024 * 1024, 4);
        plan.get(0).done = plan.get(0).length();
        plan.get(1).done = plan.get(1).length() / 2;
        equal(plan.get(0).length() + plan.get(1).length() / 2, SegmentPlan.totalDone(plan),
                "total done adds the segments");
        check(!SegmentPlan.allComplete(plan), "half-done plan is not complete");

        List<SegmentPlan.Segment> replanned = SegmentPlan.replan(plan, 4L * 1024 * 1024, 4);
        equal(4, replanned.size(), "replan keeps the segment count");
        equal(plan.get(0).length(), replanned.get(0).done, "finished segment survives a replan");
        equal(plan.get(1).done, replanned.get(1).done, "partial segment survives a replan");
        equal(0L, replanned.get(2).done, "untouched segment stays at zero");
        equal(0L, replanned.get(3).done, "untouched segment stays at zero");

        // A file whose size grew: old offsets still line up for what was written.
        List<SegmentPlan.Segment> bigger = SegmentPlan.replan(plan, 8L * 1024 * 1024, 4);
        equal(4, bigger.size(), "replan follows the new size");
        // Old segment 0 (1MB, finished) plus the 512KB written into old segment 1 both fall inside
        // the new first segment, which is now 2MB.
        equal(1536L * 1024L, bigger.get(0).done, "written bytes still count after a size change");

        // An open-ended segment (no Content-Length) may only be closed by the server ending the
        // stream; a pause must leave it open so the resume continues instead of publishing a
        // truncated file.
        SegmentPlan.Segment open = new SegmentPlan.Segment(0, -1, 500);
        check(!SegmentPlan.closeOpenEnded(open, false), "a pause keeps an open-ended segment open");
        check(!open.complete(), "an interrupted open-ended segment is not complete");
        equal("bytes=500-", open.rangeHeader(), "the resume asks for the rest of the stream");
        check(SegmentPlan.closeOpenEnded(open, true), "the server ending the stream closes it");
        equal(499L, open.end, "the closed segment ends at the last byte written");
        check(open.complete(), "a stream that ended is complete");

        List<SegmentPlan.Segment> corrupt = SegmentPlan.split(1024 * 1024, 1);
        corrupt.get(0).done = 5L * 1024 * 1024;
        SegmentPlan.sanitize(corrupt, 1024 * 1024);
        equal(1024 * 1024L, corrupt.get(0).done, "a done count past the file is clamped");

        List<SegmentPlan.Segment> gone = SegmentPlan.split(4L * 1024 * 1024, 2);
        gone.get(0).done = gone.get(0).length();
        SegmentPlan.sanitize(gone, 0);
        equal(0L, gone.get(0).done, "a missing part file resets the progress");
    }

    // ------------------------------------------------------------------ speed

    private static void speed() {
        SpeedMeter meter = new SpeedMeter();
        meter.sample(0, 0);
        equal(0L, meter.bytesPerSecond(0), "one sample has no speed yet");
        meter.sample(1024 * 1024, 1000);
        equal(1024 * 1024L, meter.bytesPerSecond(1000), "1MB in one second is 1MB/s");
        meter.sample(3 * 1024 * 1024, 2000);
        // 3MB in 2s is 1.5MB/s over the window.
        equal(1536L * 1024L, meter.bytesPerSecond(2000), "window average across two seconds");
        equal(2L, meter.secondsRemaining(4 * 1024 * 1024, 2000), "eta from speed and bytes left");
        equal(0L, meter.secondsRemaining(1024, 2000), "a kilobyte left at this speed is no wait");
        equal(-1L, new SpeedMeter().secondsRemaining(1024, 2000), "no eta without a speed");
        meter.reset();
        equal(0L, meter.bytesPerSecond(3000), "reset clears the window");
    }

    // ------------------------------------------------------------------ speed limit

    private static void rateLimit() {
        RateLimiter unlimited = new RateLimiter(0);
        check(unlimited.unlimited(), "0 means no limit");
        equal(0L, unlimited.reserve(10 * 1024 * 1024, 0), "an unlimited bucket never waits");

        // 100 KB/s: the first 100KB is the burst, the rest waits at the configured rate.
        RateLimiter limiter = new RateLimiter(100 * 1024);
        check(!limiter.unlimited(), "a positive rate limits");
        equal(0L, limiter.reserve(50 * 1024, 0), "a burst is allowed through");
        long wait = limiter.reserve(100 * 1024, 0);
        check(wait >= 480 && wait <= 520, "a 50KB deficit at 100KB/s waits about 500ms, got " + wait);

        // A second of traffic refills the bucket, so the same chunk goes through at once.
        equal(0L, limiter.reserve(10 * 1024, 1000), "the bucket refills at the configured rate");

        // The debt is capped so one huge read cannot stall a download for a minute.
        RateLimiter slow = new RateLimiter(1024);
        long capped = slow.reserve(1024 * 1024, 0);
        check(capped <= 2000L, "a big deficit is capped at the maximum wait, got " + capped);
    }

    // ------------------------------------------------------------------ headers

    private static void headers() {
        equal(12345L, HttpRange.totalFromContentRange("bytes 0-0/12345"), "total from content-range");
        equal(-1L, HttpRange.totalFromContentRange("bytes 0-0/*"), "unknown total");
        equal(-1L, HttpRange.totalFromContentRange(null), "missing header");
        equal(500L, HttpRange.startFromContentRange("bytes 500-999/12345"), "range start");
        check(HttpRange.isPartial(206, "bytes 0-0/12345"), "206 with a total is a real partial");
        check(!HttpRange.isPartial(200, ""), "200 is not partial");
        check(HttpRange.acceptsRanges("bytes"), "accept-ranges: bytes");
        check(!HttpRange.acceptsRanges("none"), "accept-ranges: none");
        equal("bytes=100-", HttpRange.header(100, -1), "open-ended range header");
        equal("bytes=100-199", HttpRange.header(100, 199), "closed range header");

        // Google's DASH media URLs carry their own byte range; a Range header breaks them.
        check(HttpRange.hasFixedRange(
                "https://rr3---sn-abc.googlevideo.com/videoplayback?expire=1&range=0-913841&sig=x"),
                "a fixed range parameter is recognised");
        check(HttpRange.hasFixedRange("https://host/v?itag=137&range=0-99"), "range in the middle");
        check(!HttpRange.hasFixedRange("https://host/video.mp4"), "a plain URL has no fixed range");
        check(!HttpRange.hasFixedRange("https://host/v?itag=137&signature=abc"),
                "a URL without the parameter is left alone");
    }

    // ------------------------------------------------------- transfer diagnostics

    private static void transferDiagnostic() {
        equal("rr4---sn-abc.googlevideo.com",
                TransferDiagnostic.hostOf("https://rr4---sn-abc.googlevideo.com/videoplayback?expire=1"),
                "the host is taken without its path or signed query");
        equal("example.com", TransferDiagnostic.hostOf("https://example.com:8443/a/b.mp4"),
                "a port is not part of the host");
        equal("cdn.example.com",
                TransferDiagnostic.hostOf("http://user:pw@cdn.example.com/x"),
                "credentials are dropped from the host");
        equal("example.com",
                TransferDiagnostic.hostOf("https://example.com/v?email=a@b.example"),
                "an '@' inside the query is not credentials, and the query is never kept");
        equal("", TransferDiagnostic.hostOf(""), "an empty URL has no host");
        equal("", TransferDiagnostic.hostOf(null), "a null URL has no host");

        equal("segment 12 of 181", TransferDiagnostic.where(TransferDiagnostic.STAGE_SEGMENT, 12, 181),
                "a segment is named with its place in the run");
        equal("segment 12", TransferDiagnostic.where(TransferDiagnostic.STAGE_SEGMENT, 12, 0),
                "an unknown total still names the segment");
        equal("the playlist",
                TransferDiagnostic.where(TransferDiagnostic.STAGE_PLAYLIST, 0, 0),
                "a stage keeps its own phrase");
        equal("the transfer", TransferDiagnostic.where("", 0, 0), "an empty stage still reads");

        equal("HTTP 403 from rr4---sn-abc.googlevideo.com",
                TransferDiagnostic.what(403, "rr4---sn-abc.googlevideo.com", null),
                "a status and its host are both named");
        equal("HTTP 500 from example.com (boom)",
                TransferDiagnostic.what(500, "example.com", new java.io.IOException("boom")),
                "an exception's own words are kept as the tail");
        equal("HTTP 429 from example.com",
                TransferDiagnostic.what(429, "example.com", new java.io.IOException("HTTP 429")),
                "an HTTP exception does not repeat the status");
        equal("SocketTimeoutException from example.com (timeout)",
                TransferDiagnostic.what(0, "example.com",
                        new java.net.SocketTimeoutException("timeout")),
                "without a status the exception type is the fact");
        equal("an unknown error", TransferDiagnostic.what(0, "", null),
                "with nothing known the line says so");

        equal("segment 12 of 181: HTTP 403 from rr4---sn-abc.googlevideo.com",
                TransferDiagnostic.describe(TransferDiagnostic.STAGE_SEGMENT, 12, 181, 403,
                        "rr4---sn-abc.googlevideo.com", null),
                "the whole line names where and what");

        check(TransferDiagnostic.isCancellation("Canceled"),
                "the Android stack's word for a torn-down request is a cancellation");
        check(TransferDiagnostic.isCancellation("cancelled"), "so is the other spelling");
        check(!TransferDiagnostic.isCancellation("timeout"), "a timeout is not a cancellation");
        check(!TransferDiagnostic.isCancellation(null), "nothing is not a cancellation");

        equal(2000L, TransferDiagnostic.backoffMillis(1, 429),
                "a throttled host gets a longer wait than a dropped socket");
        equal(500L, TransferDiagnostic.backoffMillis(1, 0), "a plain retry waits a moment");
        equal(15000L, TransferDiagnostic.backoffMillis(99, 503), "the wait is capped");
    }

    // ------------------------------------------------------------------ mux policy

    private static void muxPolicy() {
        equal(MuxPolicy.MP4_MUXER,
                MuxPolicy.modeFor("video/mp4", "mp4", "audio/mp4", "m4a"),
                "H.264 in MP4 plus AAC in M4A can be joined");
        equal(MuxPolicy.MP4_MUXER, MuxPolicy.modeFor("", "mp4", "", "m4a"),
                "a bare mp4/m4a pair is the normal YouTube case");
        equal(MuxPolicy.NONE, MuxPolicy.modeFor("video/webm", "webm", "audio/webm", "webm"),
                "VP9 with Opus cannot be joined by MediaMuxer");
        equal(MuxPolicy.NONE, MuxPolicy.modeFor("video/mp4", "mp4", "audio/webm", "opus"),
                "Opus audio is refused even beside H.264 video");
        equal(MuxPolicy.NONE, MuxPolicy.modeFor("video/webm", "webm", "audio/mp4", "m4a"),
                "VP9 video is refused even with AAC audio");
        equal("VP9", MuxPolicy.codecLabel("video/webm", "webm"), "webm video is labelled VP9");
        equal("Opus", MuxPolicy.codecLabel("audio/webm", "opus"), "opus audio is labelled Opus");
        equal("H.264", MuxPolicy.codecLabel("video/avc", "mp4"), "avc is labelled H.264");

        // What MediaExtractor reports for a real file, which is what the muxer decides on: an HLS
        // segment is "video/mp2t" no matter which codec is inside it.
        equal(MuxPolicy.MP4_MUXER,
                MuxPolicy.modeFor("video/avc", "ts", "audio/mp4a-latm", "aac"),
                "H.264 in MPEG-TS with AAC is muxable even though the container is TS");
        equal(MuxPolicy.MP4_MUXER,
                MuxPolicy.modeFor("video/avc", "ts", "audio/mp4a-latm", "ts"),
                "both tracks in TS still mux by codec");
        equal(MuxPolicy.NONE, MuxPolicy.modeFor("video/x-vnd.on2.vp9", "mp4", "audio/opus", "mp4"),
                "VP9 with Opus stays refused whatever the container says");
        equal(MuxPolicy.NONE, MuxPolicy.modeFor("video/avc", "ts", "audio/opus", "ts"),
                "Opus audio stays refused beside H.264");

        // The choice the muxer actually makes: probe slots in, declared mimes as the fallback.
        // An audio-only file has an empty video slot and its track in slot 1, so reading slot 0
        // there would silently fall back to the declared mime and let Opus through as "audio/mp4".
        String[] videoOnly = {"video/avc", ""};
        String[] audioOnlyAac = {"", "audio/mp4a-latm"};
        String[] audioOnlyOpus = {"", "audio/opus"};
        String[] nothing = {"", ""};
        equal("video/avc", MuxPolicy.pick(videoOnly, 0, "video/mp2t"), "the video probe wins");
        equal("audio/mp4a-latm", MuxPolicy.pick(audioOnlyAac, 1, "audio/mp4"),
                "an audio-only file is read from slot 1");
        equal("audio/mp4", MuxPolicy.pick(nothing, 1, "audio/mp4"),
                "an unreadable track falls back to the declared mime");
        equal("audio/mp4", MuxPolicy.pick(null, 1, "audio/mp4"), "no probe at all falls back");
        equal(MuxPolicy.MP4_MUXER,
                MuxPolicy.modeFor(MuxPolicy.pick(videoOnly, 0, "video/mp2t"), "ts",
                        MuxPolicy.pick(audioOnlyAac, 1, "audio/mp4"), "mp4"),
                "H.264 TS beside a real AAC track is muxed");
        equal(MuxPolicy.NONE,
                MuxPolicy.modeFor(MuxPolicy.pick(videoOnly, 0, "video/mp2t"), "ts",
                        MuxPolicy.pick(audioOnlyOpus, 1, "audio/mp4"), "mp4"),
                "an Opus track declared as audio/mp4 is still refused");

        DownloadTask task = new DownloadTask();
        task.id = "dl_1_2";
        task.fileName = "Clip.mp4";
        task.partPath = "/tmp/clip.part";
        task.mime = "video/mp4";
        task.extension = "mp4";
        DownloadTask audio = new DownloadTask();
        audio.id = "dl_1_2_a";
        audio.url = "https://cdn.example/a.m4a";
        audio.mime = "audio/mp4";
        audio.extension = "m4a";
        audio.temporary = true;
        audio.partPath = "/tmp/clip.audio.part";
        task.audio = audio;
        try {
            DownloadTask restored = DownloadTask.fromJson(new JSONObject(task.toJson().toString()));
            check(restored.audio != null, "the paired audio track survives the queue file");
            equal("https://cdn.example/a.m4a", restored.audio.url, "the audio url survives");
            check(restored.audio.temporary, "the audio track stays an intermediate file");
            check(restored.audio.audio == null, "the audio track has no track of its own");
        } catch (Exception e) {
            throw new AssertionError("queue round trip with a paired track failed: " + e);
        }
    }

    // ------------------------------------------------------------------ HLS playlists

    private static void hlsPlaylist() {
        String master = "#EXTM3U\n"
                + "#EXT-X-STREAM-INF:BANDWIDTH=5000000,RESOLUTION=1920x1080,CODECS=\"avc1.640028,mp4a.40.2\"\n"
                + "1080/index.m3u8\n"
                + "#EXT-X-STREAM-INF:BANDWIDTH=1200000,RESOLUTION=640x360,CODECS=\"avc1.4d401e,mp4a.40.2\"\n"
                + "https://cdn.example/360/index.m3u8\n"
                + "#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID=\"aud\",URI=\"audio/en.m3u8\"\n";
        StreamPlaylist.Playlist parsed = StreamPlaylist.parse(master,
                "https://cdn.example/master.m3u8");
        check(parsed.master, "a master playlist is recognised");
        equal(2, parsed.variants.size(), "both variants are read");
        equal(1080, parsed.variants.get(0).height, "resolution is read");
        equal("https://cdn.example/1080/index.m3u8", parsed.variants.get(0).uri,
                "a relative variant uri resolves against the playlist");
        equal("https://cdn.example/360/index.m3u8", parsed.variants.get(1).uri,
                "an absolute variant uri is kept");
        equal("avc1.640028,mp4a.40.2", parsed.variants.get(0).codecs,
                "a quoted codec list with a comma is not split");
        equal("https://cdn.example/audio/en.m3u8", parsed.audioUri, "the audio rendition is read");
        equal(360, StreamPlaylist.pick(parsed, 360).height, "the wanted height wins");
        equal(1080, StreamPlaylist.pick(parsed, 900).height, "the nearest height wins");
        equal(1080, StreamPlaylist.pick(parsed, 0).height, "no preference means the biggest");

        String media = "#EXTM3U\n#EXT-X-TARGETDURATION:4\n"
                + "#EXT-X-MAP:URI=\"init.mp4\"\n"
                + "#EXTINF:4.0,\nseg0.m4s\n"
                + "#EXTINF:3.5,\nseg1.m4s\n"
                + "#EXT-X-ENDLIST\n";
        StreamPlaylist.Playlist segments = StreamPlaylist.parse(media,
                "https://cdn.example/1080/index.m3u8");
        check(!segments.master, "a media playlist is not a master");
        equal(2, segments.segments.size(), "segments are read");
        equal("https://cdn.example/1080/seg0.m4s", segments.segments.get(0).uri,
                "segment uris resolve");
        equal("https://cdn.example/1080/init.mp4", segments.initUri, "the init segment is read");
        check(segments.ended, "ENDLIST marks a finished stream");
        equal(7.5, segments.totalDuration(), "durations add up");

        StreamPlaylist.Playlist encrypted = StreamPlaylist.parse(
                "#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI=\"key.bin\"\n#EXTINF:4.0,\nseg0.ts\n#EXT-X-ENDLIST\n",
                "https://cdn.example/enc.m3u8");
        check(encrypted.encrypted, "an AES-128 key is noticed");
        check(!StreamPlaylist.parse("#EXTM3U\n#EXT-X-KEY:METHOD=NONE\n#EXTINF:4.0,\nseg0.ts\n#EXT-X-ENDLIST\n",
                "https://cdn.example/x.m3u8").encrypted, "METHOD=NONE is not encryption");
        StreamPlaylist.Playlist ranged = StreamPlaylist.parse(
                "#EXTM3U\n#EXTINF:4.0,\n#EXT-X-BYTERANGE:1000@0\nmain.ts\n"
                        + "#EXTINF:4.0,\n#EXT-X-BYTERANGE:500\nmain.ts\n#EXT-X-ENDLIST\n",
                "https://cdn.example/r.m3u8");
        check(ranged.byteRanges, "byte-range segments are noticed");
        equal(2, ranged.segments.size(), "both ranged segments are read");
        equal(0L, ranged.segments.get(0).offset, "the first range starts where it says");
        equal(1000L, ranged.segments.get(0).length, "the first range has its length");
        equal(1000L, ranged.segments.get(1).offset, "a range without an offset continues the object");
        equal(500L, ranged.segments.get(1).length, "the second range has its length");
        equal("bytes=1000-1499", StreamPlaylist.rangeOf(ranged.segments.get(1).encode()),
                "the encoded segment carries its Range header");
        equal("https://cdn.example/main.ts", StreamPlaylist.urlOf(ranged.segments.get(1).encode()),
                "the URL survives the encoding");
        equal(null, StreamPlaylist.rangeOf("https://cdn.example/plain.ts"),
                "a plain segment needs no Range");

        StreamPlaylist.Playlist live = StreamPlaylist.parse(
                "#EXTM3U\n#EXTINF:4.0,\nseg0.ts\n", "https://cdn.example/live.m3u8");
        check(!live.ended, "a playlist without ENDLIST is live");
        equal(1, live.segments.size(), "a live playlist still parses");
    }

    // ------------------------------------------------------------------ DASH manifests

    private static void dashManifest() {
        equal(3723.5, DashManifest.parseDuration("PT1H2M3.5S"), "ISO 8601 duration");
        equal(0.0, DashManifest.parseDuration(null), "missing duration is zero");
        equal("seg-007.m4s", DashManifest.expand("seg-$Number%03d$.m4s", "v1", 900000, 7, 0),
                "padded $Number$ expansion");
        equal("seg-7.m4s", DashManifest.expand("seg-$Number$.m4s", "v1", 900000, 7, 0),
                "plain $Number$ expansion");
        equal("v1/t7.m4s", DashManifest.expand("$RepresentationID$/t$Time$.m4s", "v1", 1, 1, 7),
                "time and representation placeholders");

        String template = "<?xml version=\"1.0\"?>\n"
                + "<MPD xmlns=\"urn:mpeg:dash:schema:mpd:2011\" type=\"static\" "
                + "mediaPresentationDuration=\"PT0H0M20S\">\n"
                + " <Period>\n"
                + "  <AdaptationSet mimeType=\"video/mp4\" contentType=\"video\">\n"
                + "   <SegmentTemplate media=\"$RepresentationID$/seg-$Number$.m4s\" "
                + "initialization=\"$RepresentationID$/init.mp4\" timescale=\"1\" duration=\"10\" "
                + "startNumber=\"1\"/>\n"
                + "   <Representation id=\"v720\" bandwidth=\"2000000\" width=\"1280\" height=\"720\" "
                + "codecs=\"avc1.4d401f\"/>\n"
                + "   <Representation id=\"v1080\" bandwidth=\"5000000\" width=\"1920\" height=\"1080\" "
                + "codecs=\"avc1.640028\"/>\n"
                + "  </AdaptationSet>\n"
                + " </Period>\n"
                + "</MPD>\n";
        DashManifest.Plan plan = DashManifest.parse(template, "https://cdn.example/manifest.mpd");
        check(!plan.dynamic, "a static manifest is not live");
        check(!plan.encrypted, "no ContentProtection means no DRM");
        equal(2, plan.videoTracks.size(), "both representations are read");
        DashManifest.Track chosen = plan.pickVideo(720);
        equal("v720", chosen.id, "the wanted height wins");
        equal("https://cdn.example/v720/init.mp4", chosen.initUrl, "init segment resolves");
        equal(2, chosen.segmentUrls.size(), "20s of 10s segments is two segments");
        equal("https://cdn.example/v720/seg-1.m4s", chosen.segmentUrls.get(0), "first segment");
        equal("https://cdn.example/v720/seg-2.m4s", chosen.segmentUrls.get(1), "second segment");

        String timeline = "<MPD type=\"static\"><Period><AdaptationSet mimeType=\"video/mp4\">"
                + "<SegmentTemplate media=\"seg-$Number$.m4s\" timescale=\"1000\">"
                + "<SegmentTimeline><S t=\"0\" d=\"2000\" r=\"1\"/><S d=\"1000\"/></SegmentTimeline>"
                + "</SegmentTemplate><Representation id=\"v1\" bandwidth=\"1\"/>"
                + "</AdaptationSet></Period></MPD>";
        DashManifest.Track timed = DashManifest.parse(timeline, "https://cdn.example/m.mpd")
                .videoTracks.get(0);
        equal(3, timed.segmentUrls.size(), "timeline with a repeat gives three segments");
        equal("https://cdn.example/seg-1.m4s", timed.segmentUrls.get(0), "timeline numbering");

        String list = "<MPD type=\"static\"><Period><AdaptationSet mimeType=\"video/mp4\">"
                + "<SegmentList><Initialization sourceURL=\"init.mp4\"/>"
                + "<SegmentURL media=\"a.m4s\"/><SegmentURL media=\"b.m4s\"/></SegmentList>"
                + "<Representation id=\"v1\" bandwidth=\"1\"/></AdaptationSet></Period></MPD>";
        DashManifest.Track listed = DashManifest.parse(list, "https://cdn.example/m.mpd")
                .videoTracks.get(0);
        equal(2, listed.segmentUrls.size(), "SegmentList gives its segments");
        equal("https://cdn.example/init.mp4", listed.initUrl, "SegmentList init");

        String live = "<MPD type=\"dynamic\"><Period><AdaptationSet mimeType=\"video/mp4\">"
                + "<Representation id=\"v1\"/></AdaptationSet></Period></MPD>";
        check(DashManifest.parse(live, "https://cdn.example/m.mpd").dynamic, "dynamic is live");

        String drm = "<MPD type=\"static\"><Period><AdaptationSet mimeType=\"video/mp4\">"
                + "<ContentProtection schemeIdUri=\"urn:uuid:edef8ba9\"/>"
                + "<Representation id=\"v1\"/></AdaptationSet></Period></MPD>";
        check(DashManifest.parse(drm, "https://cdn.example/m.mpd").encrypted, "DRM is noticed");

        String split = "<MPD type=\"static\"><Period>"
                + "<AdaptationSet mimeType=\"video/mp4\"><Representation id=\"v1\" bandwidth=\"1\"/>"
                + "</AdaptationSet>"
                + "<AdaptationSet mimeType=\"audio/mp4\"><Representation id=\"a1\" bandwidth=\"1\"/>"
                + "</AdaptationSet></Period></MPD>";
        check(DashManifest.parse(split, "https://cdn.example/m.mpd").hasSeparateAudio(),
                "a separate audio AdaptationSet is noticed");
    }

    // ------------------------------------------------------------------ queue model

    private static void taskJson() throws Exception {
        DownloadTask task = new DownloadTask();
        task.id = "dl_1_2";
        task.url = "https://cdn.example/v.mp4";
        task.pageUrl = "https://example/page";
        task.title = "My video";
        task.mime = "video/mp4";
        task.extension = "mp4";
        task.fileName = "My video.mp4";
        task.partPath = "/tmp/My video.mp4.123.part";
        task.headers.put("Referer", "https://example/page");
        task.headers.put("User-Agent", "agent/1");
        task.segments = SegmentPlan.split(4L * 1024 * 1024, 2);
        task.segments.get(0).done = 1024;
        task.totalBytes = 4L * 1024 * 1024;
        task.doneBytes = 1024;
        task.state = DownloadTask.STATE_PAUSED;
        task.etag = "\"abc\"";
        task.supportsRange = true;

        DownloadTask restored = DownloadTask.fromJson(new JSONObject(task.toJson().toString()));
        equal(task.id, restored.id, "id survives");
        equal(task.url, restored.url, "url survives");
        equal(task.fileName, restored.fileName, "file name survives");
        equal(task.state, restored.state, "state survives");
        equal(task.totalBytes, restored.totalBytes, "size survives");
        equal(task.etag, restored.etag, "etag survives");
        equal(2, restored.segments.size(), "segments survive");
        equal(1024L, restored.segments.get(0).done, "segment progress survives");
        equal("https://example/page", restored.headers.get("Referer"), "headers survive");
        equal(0, restored.percent(), "percent of a 4MB file at 1KB is 0");

        restored.fail("no_space", "no room");
        check(!restored.errorMessage.isEmpty(), "failure carries a message");
        restored.requeue();
        equal(DownloadTask.STATE_QUEUED, restored.state, "requeue puts it back in the queue");
        equal("", restored.errorCode, "requeue clears the error");

        Map<String, String> headers = new LinkedHashMap<>(restored.headers);
        equal(2, headers.size(), "both headers survived");
    }
}
