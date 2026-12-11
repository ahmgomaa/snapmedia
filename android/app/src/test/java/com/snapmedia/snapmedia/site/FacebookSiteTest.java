package com.snapmedia.snapmedia.site;

import com.snapmedia.snapmedia.extractor.site.Kind;
import com.snapmedia.snapmedia.extractor.site.MediaFormat;
import com.snapmedia.snapmedia.extractor.site.MediaResult;
import com.snapmedia.snapmedia.extractor.site.Router;
import com.snapmedia.snapmedia.extractor.site.Site;
import com.snapmedia.snapmedia.extractor.site.SiteFailure;
import com.snapmedia.snapmedia.extractor.site.facebook.FacebookSite;

import java.io.File;

/**
 * Six checks for Facebook: routing, a normal post, a short link, a failure with the right cause,
 * the pair rule, and a page that changed under us.
 *
 * No JUnit in this project, so this is an ordinary main class, the way DownloadLogicTest is:
 *
 *   javac -cp json.jar -d /tmp/out $(find android/app/src/main/java/com/snapmedia/snapmedia/extractor/site -name '*.java') \
 *       android/app/src/test/java/com/snapmedia/snapmedia/site/*.java
 *   java -cp /tmp/out:json.jar com.snapmedia.snapmedia.site.FacebookSiteTest
 *
 * The fixtures directory defaults to android/app/src/test/resources/extractor relative to the
 * repository root; pass another path as the first argument. It exits non-zero on the first
 * failure.
 */
public final class FacebookSiteTest {

    public static void main(String[] args) throws Exception {
        File fixtures = new File(args.length > 0 ? args[0]
                : "android/app/src/test/resources/extractor");
        Checks c = new Checks(fixtures);
        routing(c);
        normalPost(c);
        shortLink(c);
        failures(c);
        pairRule(c);
        siteChanged(c);
        c.done("facebook");
    }

    /** 1. It claims the links it can read and leaves the rest alone. */
    private static void routing(Checks c) {
        Site site = new FacebookSite();
        c.equal("facebook", site.id(), "id");
        c.check(site.matches("https://www.facebook.com/facebook/videos/10153231379946729/"),
                "a video page is claimed");
        c.check(site.matches("https://www.facebook.com/reel/10153231379946729/"),
                "a reel is claimed");
        c.check(site.matches("https://m.facebook.com/watch/?v=10153231379946729"),
                "the mobile watch link is claimed");
        c.check(site.matches("https://fb.watch/abcDEF123/"), "a short host is claimed");
        c.check(site.matches("https://www.facebook.com/photo?fbid=10153231379946729"),
                "a photo post is claimed");
        c.check(!site.matches("https://www.facebook.com/zuck"),
                "a profile page is not claimed");
        c.check(!site.matches("https://www.facebook.com/groups/1234567890"),
                "a group is not claimed");
        c.check(!site.matches("https://www.instagram.com/p/DPdpzY6kxxc/"),
                "an instagram link is not claimed");
        c.check(!site.matches("https://notfacebook.com/videos/10153231379946729/"),
                "a lookalike host is not claimed");

        Router.reset();
        Router.register(new FacebookSite());
        Site found = Router.find("https://www.facebook.com/reel/10153231379946729/");
        c.equal("facebook", found == null ? "" : found.id(), "the router picks it");
        Site other = Router.find("https://www.instagram.com/p/DPdpzY6kxxc/");
        c.equal("", other == null ? "" : other.id(), "an instagram link is not routed here");
        Router.reset();
    }

    /** 2. A public video: two playable rows, a title, and nothing made up. */
    private static void normalPost(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher()
                .page("https://www.facebook.com/watch/?v=10153231379946729",
                        c.fixture("facebook/video-page.html"))
                .page("https://www.facebook.com/video/embed?video_id=10153231379946729",
                        c.fixture("facebook/video-embed.html"));
        MediaResult result = new FacebookSite()
                .resolve("https://www.facebook.com/facebook/videos/10153231379946729/", fetcher);

        c.equal("facebook", result.site, "site");
        c.equal(2, result.formats.size(), "two progressive urls");
        MediaFormat best = result.formats.get(0);
        c.equal(Kind.VIDEO, best.kind, "the row is a video");
        c.equal("HD", best.qualityLabel, "the best row says HD, not a size nobody measured");
        c.check(best.url.startsWith("https://video-sea5-1.xx.fbcdn.net/"),
                "the url comes from the embed player");
        c.check(best.url.contains(".mp4"), "the url is an mp4");
        c.equal("video/mp4", best.mime, "mime");
        c.equal("mp4", best.container, "container");
        c.equal(0L, best.sizeBytes, "no size is invented");
        c.equal(0, best.bitrateKbps, "no bitrate is invented");
        c.equal("SD", result.formats.get(1).qualityLabel, "the second row says SD");
        c.equal("How to share with just friends.", result.title,
                "the title is the post text, not the page headline");
        c.equal("", result.thumbnailUrl, "the page carries no og:image, so none is set");
        c.check(result.logLine.contains("embed player"), "the log line names the route");
        c.check(fetcher.requests.contains("https://www.facebook.com/watch/?v=10153231379946729"),
                "the metadata page was asked for");
    }

    /** 3. fb.watch only carries the id after its redirect. */
    private static void shortLink(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher()
                .redirect("https://fb.watch/abcDEF123/",
                        "https://www.facebook.com/reel/10153231379946729/", "")
                .page("https://www.facebook.com/watch/?v=10153231379946729",
                        c.fixture("facebook/video-page.html"))
                .page("https://www.facebook.com/video/embed?video_id=10153231379946729",
                        c.fixture("facebook/video-embed.html"));
        MediaResult result = new FacebookSite().resolve("https://fb.watch/abcDEF123/", fetcher);
        c.equal(2, result.formats.size(), "resolves through its redirect");

        FixtureFetcher login = new FixtureFetcher()
                .redirect("https://fb.watch/zzzz/",
                        "https://www.fb.watch/login/?next=https%3A%2F%2Ffb.watch%2Fzzzz%2F", "");
        SiteFailure failure = failureOf(c, new FacebookSite(), "https://fb.watch/zzzz/", login);
        c.equal(SiteFailure.Cause.NOT_FOUND, failure.cause,
                "a login landing is not-found, not a crash");
        c.check(failure.sentence.contains("public video"),
                "the sentence says there is no public video");
    }

    /** 4. Every failure is a cause and a sentence, never an exception's own text. */
    private static void failures(Checks c) throws Exception {
        FixtureFetcher gone = new FixtureFetcher()
                .page("https://www.facebook.com/watch/?v=1000000000000001", "")
                .page("https://www.facebook.com/video/embed?video_id=1000000000000001",
                        c.fixture("facebook/embed-unavailable.html"));
        SiteFailure unavailable = failureOf(c, new FacebookSite(),
                "https://www.facebook.com/videos/1000000000000001/", gone);
        c.equal(SiteFailure.Cause.NOT_FOUND, unavailable.cause,
                "the unavailable page is a not-found");
        c.check(unavailable.sentence.contains("not available"),
                "the sentence is written for a person");
        c.check(!unavailable.sentence.contains("hd_src")
                        && !unavailable.sentence.contains("embed")
                        && !unavailable.sentence.contains("http"),
                "no developer text in the sentence");
        c.check(unavailable.detail.length() > 0, "the detail is kept for the log");

        FixtureFetcher photo = new FixtureFetcher()
                .page("https://www.facebook.com/photo?fbid=10153231379946729", "");
        SiteFailure noPhoto = failureOf(c, new FacebookSite(),
                "https://www.facebook.com/photo?fbid=10153231379946729", photo);
        c.equal(SiteFailure.Cause.NO_MEDIA, noPhoto.cause,
                "a photo page with no image is no-media");

        SiteFailure unsupported = failureOf(c, new FacebookSite(),
                "https://www.facebook.com/zuck", new FixtureFetcher());
        c.equal(SiteFailure.Cause.UNSUPPORTED_LINK, unsupported.cause,
                "a link with no id is unsupported");

        FixtureFetcher missing = new FixtureFetcher()
                .page("https://www.facebook.com/watch/?v=1000000000000002", "")
                .status("https://www.facebook.com/video/embed?video_id=1000000000000002", 404);
        SiteFailure notFound = failureOf(c, new FacebookSite(),
                "https://www.facebook.com/videos/1000000000000002/", missing);
        c.equal(SiteFailure.Cause.NOT_FOUND, notFound.cause,
                "a 404 from the embed player is a not-found");
    }

    /** 5. The pair rule: nothing is offered that cannot be played. */
    private static void pairRule(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher()
                .page("https://www.facebook.com/watch/?v=10153231379946729",
                        c.fixture("facebook/video-page.html"))
                .page("https://www.facebook.com/video/embed?video_id=10153231379946729",
                        c.fixture("facebook/video-embed.html"));
        MediaResult result = new FacebookSite()
                .resolve("https://www.facebook.com/videos/10153231379946729/", fetcher);
        for (MediaFormat format : result.formats) {
            c.check(format.playable(), "every video row can be played");
            c.check(format.hasAudio, "a progressive mp4 carries its own sound");
            c.check(format.pair == null, "no pair is invented");
        }
    }

    /** 6. A page this app no longer recognises is our breakage, and says so. */
    private static void siteChanged(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher()
                .page("https://www.facebook.com/watch/?v=10153231379946729", "")
                .page("https://www.facebook.com/video/embed?video_id=10153231379946729", "");
        SiteFailure failure = failureOf(c, new FacebookSite(),
                "https://www.facebook.com/videos/10153231379946729/", fetcher);
        c.equal(SiteFailure.Cause.SITE_CHANGED, failure.cause,
                "an embed with no urls is our breakage, not the post's");
        c.check(!failure.isUsersBusiness(), "it is not the user's business");
    }

    private static SiteFailure failureOf(Checks c, Site site, String url, FixtureFetcher fetcher)
            throws Exception {
        try {
            MediaResult result = site.resolve(url, fetcher);
            throw new AssertionError("expected a SiteFailure for " + url + ", got "
                    + result.formats.size() + " formats");
        } catch (SiteFailure failure) {
            c.check(failure.sentence != null && failure.sentence.trim().length() > 0,
                    "a sentence came with the " + failure.cause + " cause");
            return failure;
        }
    }
}
