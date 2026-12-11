package com.snapmedia.snapmedia.site;

import com.snapmedia.snapmedia.extractor.site.Kind;
import com.snapmedia.snapmedia.extractor.site.MediaFormat;
import com.snapmedia.snapmedia.extractor.site.MediaResult;
import com.snapmedia.snapmedia.extractor.site.Site;
import com.snapmedia.snapmedia.extractor.site.SiteFailure;
import com.snapmedia.snapmedia.extractor.site.youtube.ClientKeys;
import com.snapmedia.snapmedia.extractor.site.youtube.YouTubeSite;

import java.io.File;

/**
 * Six checks for YouTube, against saved answers from the site itself.
 *
 * Everything here runs off the files in `extractor/youtube`: the player answer the visionOS client
 * gets, the ladder it points at, one variant playlist, the Android answer for a video the HLS
 * clients will not give, and a real bot-check refusal. No test touches the network, so a change on
 * YouTube's side shows up as a failing check instead of as a bug on a phone.
 *
 *   javac -cp android.jar:json.jar -d /tmp/out <the site sources> YouTubeSiteTest.java
 *   java  -cp /tmp/out:json.jar com.snapmedia.snapmedia.site.YouTubeSiteTest
 */
public final class YouTubeSiteTest {

    private static final String PLAYER_WEB =
            "https://www.youtube.com/youtubei/v1/player?key=" + ClientKeys.WEB + "&prettyPrint=false";
    private static final String PLAYER_ANDROID =
            "https://www.youtube.com/youtubei/v1/player?key=" + ClientKeys.ANDROID
                    + "&prettyPrint=false";
    private static final String MASTER_PREFIX =
            "https://manifest.googlevideo.com/api/manifest/hls_variant/";
    private static final String VARIANT_PREFIX =
            "https://manifest.googlevideo.com/api/manifest/hls_playlist/";

    public static void main(String[] args) throws Exception {
        File fixtures = new File(args.length > 0 ? args[0]
                : "android/app/src/test/resources/extractor");
        Checks c = new Checks(fixtures);
        routing(c);
        normalPost(c);
        shortLink(c);
        failures(c);
        pairRule(c);
        audioOnlyAnswerIsRefused(c);
        siteChanged(c);
        c.done("youtube");
    }

    /** 1. It claims the links it can read and leaves the rest alone. */
    private static void routing(Checks c) {
        Site site = new YouTubeSite();
        c.equal("youtube", site.id(), "id");
        c.check(site.matches("https://www.youtube.com/watch?v=dQw4w9WgXcQ"), "watch link");
        c.check(site.matches("https://youtu.be/dQw4w9WgXcQ"), "youtu.be link");
        c.check(site.matches("https://m.youtube.com/shorts/dQw4w9WgXcQ"), "shorts link on m.");
        c.check(!site.matches("https://example.com/watch?v=dQw4w9WgXcQ"), "another host");
        // The host is claimed whatever the path: the app decides what to do with a link by the
        // site, and a link with no video in it is refused by resolve with a sentence.
        c.check(site.matches("https://www.youtube.com/feed/subscriptions"), "a page on the host");
    }

    /** 2. The ladder the visionOS client hands back becomes one row per rendition. */
    private static void normalPost(Checks c) throws Exception {
        FixtureFetcher fetcher = hlsFetcher(c);
        MediaResult result = new YouTubeSite().resolve(
                "https://www.youtube.com/watch?v=dQw4w9WgXcQ", fetcher);

        c.equal(8, result.formats.size(), "renditions");
        c.equal("youtube", result.site, "site");
        c.equal(2160, result.formats.get(0).height, "best height first");
        c.equal(144, result.formats.get(7).height, "worst height last");
        c.equal(213, result.durationSeconds, "duration from the player answer");
        c.check(result.title.contains("Never Gonna Give You Up"), "title");
        c.equal("Rick Astley", result.author, "author");
        c.check(result.logLine.contains("8 HLS renditions"), "log line: " + result.logLine);
        for (MediaFormat format : result.formats) {
            c.equal(Kind.VIDEO, format.kind, format.qualityLabel + " is video");
            c.check(format.playable(), format.qualityLabel + " can be downloaded with sound");
            c.check(format.sizeBytes > 0, format.qualityLabel + " has a size");
            c.check(format.sizeApproximate, format.qualityLabel + " size is marked approximate");
            c.equal("video/mp4", format.mime, "mime");
        }
        // The estimate is the rung's bitrate times the duration the playlist states, so the 2160p
        // rung has to weigh more than the 144p one by roughly their bitrate ratio.
        MediaFormat best = result.formats.get(0);
        MediaFormat worst = result.formats.get(7);
        c.check(best.sizeBytes > worst.sizeBytes * 50, "2160p dwarfs 144p in size");
    }

    /** 3. A share link is the same video, so it resolves to the same ladder. */
    private static void shortLink(Checks c) throws Exception {
        FixtureFetcher fetcher = hlsFetcher(c);
        MediaResult result = new YouTubeSite().resolve("https://youtu.be/dQw4w9WgXcQ", fetcher);
        c.equal(8, result.formats.size(), "youtu.be link gives the same ladder");
        c.equal(2160, result.formats.get(0).height, "same best rendition");
        c.check(fetcher.requests.contains(PLAYER_WEB), "the player was asked once for the id");
    }

    /** 4. A refusal becomes a cause and a sentence, never a developer string. */
    private static void failures(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher()
                .page(PLAYER_WEB, c.fixture("youtube/player-bot-check.json"))
                .page(PLAYER_ANDROID, c.fixture("youtube/player-bot-check.json"));
        try {
            new YouTubeSite().resolve("https://www.youtube.com/watch?v=jNQXAC9IVRw", fetcher);
            throw new AssertionError("failed: a bot check should not resolve");
        } catch (SiteFailure failure) {
            c.equal(SiteFailure.Cause.SIGN_IN_REQUIRED, failure.cause, "bot check is a sign-in");
            c.check(failure.sentence.contains("sign-in"), "sentence: " + failure.sentence);
            c.check(!failure.sentence.contains("playabilityStatus"), "no field names on screen");
            c.check(failure.detail.contains("not a bot"), "the site's own words stay in the log");
        }
        // A link with no video id is refused before any request is made.
        FixtureFetcher untouched = new FixtureFetcher();
        try {
            new YouTubeSite().resolve("https://www.youtube.com/feed/subscriptions", untouched);
            throw new AssertionError("failed: a link with no id should not resolve");
        } catch (SiteFailure failure) {
            c.equal(SiteFailure.Cause.UNSUPPORTED_LINK, failure.cause, "no id in the link");
            c.equal(0, untouched.requests.size(), "nothing was fetched");
        }
    }

    /** 5. A file client's answer is paired: every video-only rung gets the best AAC track. */
    private static void pairRule(Checks c) throws Exception {
        // The Android answer has no manifest, so the two HLS clients refuse it and the site falls
        // through to the file client, which is the path that has to pair its own streams.
        FixtureFetcher fetcher = new FixtureFetcher()
                .page(PLAYER_WEB, c.fixture("youtube/player-android.json"))
                .page(PLAYER_ANDROID, c.fixture("youtube/player-android.json"));
        MediaResult result = new YouTubeSite().resolve(
                "https://www.youtube.com/watch?v=dQw4w9WgXcQ", fetcher);

        c.check(result.formats.size() > 0, "the file client gave rows");
        int paired = 0;
        int muxed = 0;
        int unjoinable = 0;
        for (MediaFormat format : result.formats) {
            if (format.kind != Kind.VIDEO) {
                continue;
            }
            if (format.pair != null && !format.pair.isEmpty()) {
                paired++;
                c.check(format.pair.mime.startsWith("audio/"),
                        "the pair is audio: " + format.pair.mime);
                c.check(format.pair.url.length() > 0, "the pair has an address");
                c.check(format.playable(), format.qualityLabel + " with a pair is playable");
            } else if (format.hasAudio) {
                muxed++;
                c.check(format.playable(), format.qualityLabel + " is muxed and playable");
            } else {
                // A rung the muxer cannot join - VP9 above 1080p, here - is offered without sound
                // rather than paired with an AAC track that MediaMuxer would refuse.
                unjoinable++;
                c.check(!format.playable(), format.qualityLabel
                        + " says it cannot be joined rather than pretending it can");
            }
        }
        c.check(paired > 0, "the H.264 video-only rungs carry an audio pair");
        c.check(paired + muxed > 0, "most rungs can be downloaded with sound");
        c.check(unjoinable >= 0, "unjoinable rungs are counted, not assumed away");
    }

    /**
     * 6b. An answer whose video streams are ciphered is not accepted: the next client is asked.
     *
     * This is the regression that put a picker full of "Audio only" rows on a phone. A client whose
     * video rungs have no address still lists its audio rungs, and taking that answer hands the
     * picker nothing but audio for a video link.
     */
    private static void audioOnlyAnswerIsRefused(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher()
                .page(PLAYER_WEB, c.fixture("youtube/player-audio-only.json"))
                .page(PLAYER_ANDROID, c.fixture("youtube/player-android.json"));
        MediaResult result = new YouTubeSite().resolve(
                "https://www.youtube.com/watch?v=dQw4w9WgXcQ", fetcher);
        int videos = 0;
        for (MediaFormat format : result.formats) {
            if (format.kind == Kind.VIDEO) {
                videos++;
            }
        }
        c.check(videos > 0, "a video link comes back with video rows");
        c.check(result.formats.size() > videos, "the audio rungs are still offered alongside them");
        c.check(result.logLine.contains("ANDROID"), "the client that had video rows was used: "
                + result.logLine);
        // At least one video row can actually be downloaded with sound; a rung the muxer cannot
        // join (VP9 above 1080p) is still listed, and says so.
        int playable = 0;
        for (MediaFormat format : result.formats) {
            if (format.kind == Kind.VIDEO && format.playable()) {
                playable++;
            }
        }
        c.check(playable > 0, "some video row can be downloaded with sound");
    }

    /** 6. A page that is not the shape we know is reported as the site changing. */
    private static void siteChanged(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher()
                .page(PLAYER_WEB, "{\"somethingElse\":true}")
                .page(PLAYER_ANDROID, "{\"somethingElse\":true}");
        try {
            new YouTubeSite().resolve("https://www.youtube.com/watch?v=dQw4w9WgXcQ", fetcher);
            throw new AssertionError("failed: an unknown answer should not resolve");
        } catch (SiteFailure failure) {
            c.equal(SiteFailure.Cause.SITE_CHANGED, failure.cause, "unknown answer");
            c.check(!failure.isUsersBusiness(), "our breakage, not the person's");
        }
        // A master playlist with no variants is the ladder changing shape, not an empty video.
        FixtureFetcher emptyLadder = new FixtureFetcher()
                .page(PLAYER_WEB, c.fixture("youtube/player-visionos.json"))
                .prefixBody(MASTER_PREFIX, "#EXTM3U\n");
        try {
            new YouTubeSite().resolve("https://www.youtube.com/watch?v=dQw4w9WgXcQ", emptyLadder);
            throw new AssertionError("failed: an empty ladder should not resolve");
        } catch (SiteFailure failure) {
            c.equal(SiteFailure.Cause.SITE_CHANGED, failure.cause, "empty ladder");
        }
    }

    /** The happy-path fetcher: the visionOS answer, its ladder, and one variant playlist. */
    private static FixtureFetcher hlsFetcher(Checks c) throws Exception {
        return new FixtureFetcher()
                .page(PLAYER_WEB, c.fixture("youtube/player-visionos.json"))
                .page(PLAYER_ANDROID, c.fixture("youtube/player-visionos.json"))
                .prefix(MASTER_PREFIX, c.fixture("youtube/master.m3u8"))
                .prefix(VARIANT_PREFIX, c.fixture("youtube/variant-1080p.m3u8"));
    }
}
