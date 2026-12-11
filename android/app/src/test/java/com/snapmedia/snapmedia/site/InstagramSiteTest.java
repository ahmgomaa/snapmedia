package com.snapmedia.snapmedia.site;

import com.snapmedia.snapmedia.extractor.site.Kind;
import com.snapmedia.snapmedia.extractor.site.MediaFormat;
import com.snapmedia.snapmedia.extractor.site.MediaResult;
import com.snapmedia.snapmedia.extractor.site.Router;
import com.snapmedia.snapmedia.extractor.site.Site;
import com.snapmedia.snapmedia.extractor.site.SiteFailure;
import com.snapmedia.snapmedia.extractor.site.facebook.FacebookSite;
import com.snapmedia.snapmedia.extractor.site.instagram.InstagramSite;

import java.io.File;

/**
 * Six checks for Instagram: routing, a normal post, a short link, a failure with the right cause,
 * the pair rule, and a page that changed under us.
 *
 * The captured fixtures show what Instagram actually answers a signed-out client: the page is an
 * application shell and oembed carries the metadata but no file. The post that does resolve is the
 * synthesized page, which proves the parser reads the shape and nothing more - see
 * android/app/src/test/resources/extractor/instagram/README.md.
 *
 *   javac -cp json.jar -d /tmp/out $(find android/app/src/main/java/com/snapmedia/snapmedia/extractor/site -name '*.java') \
 *       android/app/src/test/java/com/snapmedia/snapmedia/site/*.java
 *   java -cp /tmp/out:json.jar com.snapmedia.snapmedia.site.InstagramSiteTest
 */
public final class InstagramSiteTest {

    private static final String OEMBED = "https://www.instagram.com/api/v1/oembed/?url=";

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
        c.done("instagram");
    }

    /** 1. It claims posts and reels, and leaves profiles alone. */
    private static void routing(Checks c) {
        Site site = new InstagramSite();
        c.equal("instagram", site.id(), "id");
        c.check(site.matches("https://www.instagram.com/p/DPdpzY6kxxc/"), "a post is claimed");
        c.check(site.matches("https://www.instagram.com/reel/DPdpzY6kxxc/"), "a reel is claimed");
        c.check(site.matches("https://www.instagram.com/reels/DPdpzY6kxxc/"),
                "the reels path is claimed");
        c.check(site.matches("https://www.instagram.com/muradosmann/p/DdmURC4iIv8/"),
                "a post under a username is claimed");
        c.check(site.matches("https://instagr.am/p/DPdpzY6kxxc/"), "the short host is claimed");
        c.check(site.matches("https://www.instagram.com/stories/muradosmann/3401234567890123456/"),
                "a story is claimed, so it can say it needs a sign-in");
        c.check(!site.matches("https://www.instagram.com/muradosmann/"),
                "a profile page is not claimed");
        c.check(!site.matches("https://www.facebook.com/reel/10153231379946729/"),
                "a facebook link is not claimed");

        Router.reset();
        Router.register(new FacebookSite());
        Router.register(new InstagramSite());
        Site found = Router.find("https://instagr.am/p/DPdpzY6kxxc/");
        c.equal("instagram", found == null ? "" : found.id(), "the router picks it");
        Site other = Router.find("https://www.facebook.com/reel/10153231379946729/");
        c.equal("facebook", other == null ? "" : other.id(),
                "the router still sends facebook to facebook");
        Router.reset();
    }

    /** 2. A post whose page carries the file: one row, with oembed's caption and thumbnail. */
    private static void normalPost(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher()
                .page("https://www.instagram.com/p/DdmURC4iIv8/",
                        c.fixture("instagram/post-with-video.html"))
                .page(OEMBED + "https%3A%2F%2Fwww.instagram.com%2Fp%2FDdmURC4iIv8%2F",
                        c.fixture("instagram/oembed-photo.json"));
        MediaResult result = new InstagramSite()
                .resolve("https://www.instagram.com/p/DdmURC4iIv8/", fetcher);

        c.equal("instagram", result.site, "site");
        c.equal(1, result.formats.size(), "one format");
        MediaFormat format = result.formats.get(0);
        c.equal(Kind.VIDEO, format.kind, "the row is a video");
        c.equal("https://scontent-sea5-1.cdninstagram.com/o1/v/t16/f2/m86/clip.mp4?efg=abc",
                format.url, "the url is the page's og:video");
        c.equal("720p", format.qualityLabel, "the short side names the resolution");
        c.equal(720, format.width, "width");
        c.equal(1280, format.height, "height");
        c.equal("#followmeto Dolomites", result.title, "the caption is the title");
        c.equal("muradosmann", result.author, "the author");
        c.check(result.thumbnailUrl.startsWith("https://scontent-sea5-1.cdninstagram.com/"),
                "the thumbnail comes from oembed");
    }

    /** 3. instagr.am is only a redirect; a story is never a public file. */
    private static void shortLink(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher()
                .redirect("https://instagr.am/p/DdmURC4iIv8/",
                        "https://www.instagram.com/p/DdmURC4iIv8/", "")
                .page("https://www.instagram.com/p/DdmURC4iIv8/",
                        c.fixture("instagram/post-with-video.html"))
                .page(OEMBED + "https%3A%2F%2Fwww.instagram.com%2Fp%2FDdmURC4iIv8%2F",
                        c.fixture("instagram/oembed-photo.json"));
        MediaResult result = new InstagramSite()
                .resolve("https://instagr.am/p/DdmURC4iIv8/", fetcher);
        c.equal(1, result.formats.size(), "resolves through its redirect");
        c.equal("muradosmann", result.author, "the author survives the hop");

        SiteFailure story = failureOf(c, new InstagramSite(),
                "https://www.instagram.com/stories/muradosmann/3401234567890123456/",
                new FixtureFetcher());
        c.equal(SiteFailure.Cause.SIGN_IN_REQUIRED, story.cause, "a story needs a sign-in");
        c.check(story.sentence.contains("signed-in"), "the sentence says why");
    }

    /** 4. The captured reality: a shell, an oembed answer, and no file - said plainly. */
    private static void failures(Checks c) throws Exception {
        FixtureFetcher shell = new FixtureFetcher()
                .page("https://www.instagram.com/p/DPdpzY6kxxc/",
                        c.fixture("instagram/post-shell.html"))
                .page(OEMBED + "https%3A%2F%2Fwww.instagram.com%2Fp%2FDPdpzY6kxxc%2F",
                        c.fixture("instagram/oembed-reel.json"));
        SiteFailure gated = failureOf(c, new InstagramSite(),
                "https://www.instagram.com/p/DPdpzY6kxxc/", shell);
        c.equal(SiteFailure.Cause.SIGN_IN_REQUIRED, gated.cause,
                "a shell with no file is a sign-in, not a fake success");
        c.check(gated.sentence.toLowerCase(java.util.Locale.US).contains("signed-in"),
                "the sentence says what Instagram is doing");
        c.check(!gated.sentence.contains("oembed") && !gated.sentence.contains("og:"),
                "no developer text in the sentence");
        c.check(gated.detail.length() > 0, "the detail is kept for the log");

        FixtureFetcher missing = new FixtureFetcher()
                .page("https://www.instagram.com/p/zzzzzzzzzzz/",
                        c.fixture("instagram/post-shell.html"))
                .status(OEMBED + "https%3A%2F%2Fwww.instagram.com%2Fp%2Fzzzzzzzzzzz%2F", 404);
        SiteFailure notFound = failureOf(c, new InstagramSite(),
                "https://www.instagram.com/p/zzzzzzzzzzz/", missing);
        c.equal(SiteFailure.Cause.NOT_FOUND, notFound.cause, "oembed's 404 is a not-found");

        SiteFailure unsupported = failureOf(c, new InstagramSite(),
                "https://www.instagram.com/muradosmann/", new FixtureFetcher());
        c.equal(SiteFailure.Cause.UNSUPPORTED_LINK, unsupported.cause,
                "a profile link is unsupported");
    }

    /** 5. The pair rule: nothing is offered that cannot be played. */
    private static void pairRule(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher()
                .page("https://www.instagram.com/p/DdmURC4iIv8/",
                        c.fixture("instagram/post-with-video.html"))
                .page(OEMBED + "https%3A%2F%2Fwww.instagram.com%2Fp%2FDdmURC4iIv8%2F",
                        c.fixture("instagram/oembed-photo.json"));
        MediaResult result = new InstagramSite()
                .resolve("https://www.instagram.com/p/DdmURC4iIv8/", fetcher);
        for (MediaFormat format : result.formats) {
            c.check(format.playable(), "every video row can be played");
            c.check(format.hasAudio, "the page's mp4 carries its own sound");
            c.check(format.pair == null, "no pair is invented");
        }
    }

    /** 6. An answer that is not the shape we read is our breakage, and says so. */
    private static void siteChanged(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher()
                .page("https://www.instagram.com/p/DPdpzY6kxxc/",
                        c.fixture("instagram/post-shell.html"))
                .body(OEMBED + "https%3A%2F%2Fwww.instagram.com%2Fp%2FDPdpzY6kxxc%2F",
                        200, "not json");
        SiteFailure failure = failureOf(c, new InstagramSite(),
                "https://www.instagram.com/p/DPdpzY6kxxc/", fetcher);
        c.equal(SiteFailure.Cause.SITE_CHANGED, failure.cause,
                "an answer that is not JSON is our breakage");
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
