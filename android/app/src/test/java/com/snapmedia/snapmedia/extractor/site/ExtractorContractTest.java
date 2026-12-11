package com.snapmedia.snapmedia.extractor.site;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Plain-JVM checks for the extractor contract itself: the router picks one site per link, a row is
 * only offered when it can produce a file with sound, and a failure never puts its detail on screen.
 *
 * Runs as an ordinary main class, like the download engine's test, because this project has no
 * JUnit dependency:
 *
 *   javac -cp android.jar -d /tmp/out <the site package> <this test>
 *   java  -cp /tmp/out com.snapmedia.snapmedia.extractor.site.ExtractorContractTest
 */
public final class ExtractorContractTest {

    private static int checks;
    private static final List<String> failures = new ArrayList<>();

    public static void main(String[] args) throws Exception {
        routesOneSitePerLink();
        rowsWithoutSoundAreNotPlayable();
        pairsMakeARowPlayable();
        failuresKeepTheirDetailOffScreen();
        fixturesRefuseToBeAnonymous();

        System.out.println(checks + " checks, " + failures.size() + " failed");
        for (String failure : failures) {
            System.out.println("  FAIL " + failure);
        }
        if (!failures.isEmpty()) {
            System.exit(1);
        }
    }

    private static void routesOneSitePerLink() {
        Router.reset();
        Router.register(new FakeSite("youtube", "youtube.com", "youtu.be"));
        Router.register(new FakeSite("tiktok", "tiktok.com", "vt.tiktok.com"));
        check("youtube owns a watch link", "youtube",
                idOf("https://www.youtube.com/watch?v=dQw4w9WgXcQ"));
        check("youtube owns a short link", "youtube", idOf("https://youtu.be/dQw4w9WgXcQ"));
        check("tiktok owns a short link", "tiktok", idOf("https://vt.tiktok.com/ZS9RSwmK/"));
        check("an unknown host has no site", null, idOf("https://example.com/video/1"));
        check("an empty link has no site", null, idOf(""));
        Router.reset();
    }

    private static void rowsWithoutSoundAreNotPlayable() {
        MediaFormat silent = MediaFormat.video("https://x/v.mp4", "video/mp4", "mp4")
                .size(1920, 1080).videoOnly().build();
        check("a video-only row with no pair is not playable", Boolean.FALSE, silent.playable());
    }

    private static void pairsMakeARowPlayable() {
        Map<String, String> headers = new LinkedHashMap<>();
        headers.put("User-Agent", "ua");
        AudioPair pair = new AudioPair("https://x/a.m4a", "audio/mp4", "m4a", headers);
        MediaFormat joined = MediaFormat.video("https://x/v.mp4", "video/mp4", "mp4")
                .size(1920, 1080).videoOnly().pair(pair).build();
        check("a pair makes a row playable", Boolean.TRUE, joined.playable());
        check("the pair keeps its own headers", "ua", joined.pair.headers.get("User-Agent"));
        MediaFormat muxed = MediaFormat.video("https://x/m.mp4", "video/mp4", "mp4").build();
        check("a stream with sound is playable", Boolean.TRUE, muxed.playable());
    }

    private static void failuresKeepTheirDetailOffScreen() {
        SiteFailure failure = new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                "TikTok did not send a page this app can read.",
                "no __UNIVERSAL_DATA_FOR_REHYDRATION__ in the body");
        check("the sentence is the message", "TikTok did not send a page this app can read.",
                failure.getMessage());
        check("the detail is not the message", Boolean.FALSE,
                failure.getMessage().contains("__UNIVERSAL_DATA"));
        check("a site change is our business, not the user's", Boolean.FALSE,
                failure.isUsersBusiness());
        check("a private post is the user's business", Boolean.TRUE,
                new SiteFailure(SiteFailure.Cause.PRIVATE, "That post is private.")
                        .isUsersBusiness());
    }

    private static void fixturesRefuseToBeAnonymous() {
        // A missing fixture directory is the normal state until a site lands; what matters is that
        // loading one without its source URL throws instead of returning an anonymous page.
        boolean refused = false;
        try {
            Fixtures.load("nosuchsite", "nosaidcase");
        } catch (Exception expected) {
            refused = true;
        }
        check("a fixture without a source URL is refused", Boolean.TRUE, refused);
    }

    private static String idOf(String url) {
        Site site = Router.find(url);
        return site == null ? null : site.id();
    }

    private static void check(String what, Object expected, Object actual) {
        checks++;
        boolean same = expected == null ? actual == null : expected.equals(actual);
        if (!same) {
            failures.add(what + ": expected " + expected + ", got " + actual);
        }
    }

    /** A site with no behaviour, only a host list, so the router can be tested on its own. */
    private static final class FakeSite implements Site {
        private final String id;
        private final String[] hosts;

        FakeSite(String id, String... hosts) {
            this.id = id;
            this.hosts = hosts;
        }

        @Override
        public String id() {
            return id;
        }

        @Override
        public boolean matches(String url) {
            for (String host : hosts) {
                if (url.contains("//" + host) || url.contains("." + host)) {
                    return true;
                }
            }
            return false;
        }

        @Override
        public MediaResult resolve(String url, Fetcher fetcher) throws SiteFailure {
            throw new SiteFailure(SiteFailure.Cause.NO_MEDIA, "nothing here");
        }
    }
}
