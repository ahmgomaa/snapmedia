package com.snapmedia.snapmedia.site;

import com.snapmedia.snapmedia.extractor.site.Kind;
import com.snapmedia.snapmedia.extractor.site.MediaFormat;
import com.snapmedia.snapmedia.extractor.site.MediaResult;
import com.snapmedia.snapmedia.extractor.site.Site;
import com.snapmedia.snapmedia.extractor.site.SiteFailure;
import com.snapmedia.snapmedia.extractor.site.tiktok.TikTokSite;

import java.io.File;

/**
 * Six checks for TikTok, against a saved page from the site itself.
 *
 * `extractor/tiktok/post.html` is the public page for one post, kept whole because the item lives in
 * a single script blob; `no-video.json` and `private.json` are the site's own status messages cut
 * down to the fields the engine reads. No test touches the network.
 */
public final class TikTokSiteTest {

    private static final String POST = "https://www.tiktok.com/@tiktok/video/7106594312292453675";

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
        c.done("tiktok");
    }

    /** 1. It claims the post links and the share hosts, and nothing else. */
    private static void routing(Checks c) {
        Site site = new TikTokSite();
        c.equal("tiktok", site.id(), "id");
        c.check(site.matches(POST), "a post link");
        c.check(site.matches("https://www.tiktok.com/@tiktok/photo/7106594312292453675"), "photo");
        c.check(site.matches("https://vt.tiktok.com/ZSabcDEF/"), "a share link");
        c.check(site.matches("https://vm.tiktok.com/ZSabcDEF/"), "a vm share link");
        c.check(!site.matches("https://example.com/@tiktok/video/7106594312292453675"), "other host");
    }

    /** 2. The page's own JSON becomes the ladder, the photos and the track. */
    private static void normalPost(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher().page(POST, c.fixture("tiktok/post.html"));
        MediaResult result = new TikTokSite().resolve(POST, fetcher);

        c.equal("tiktok", result.site, "site");
        c.check(result.title.contains("frogs"), "title: " + result.title);
        c.equal("tiktok", result.author, "author");
        c.equal(24, result.durationSeconds, "duration");
        int videos = 0;
        int audio = 0;
        for (MediaFormat format : result.formats) {
            if (format.kind == Kind.VIDEO) {
                videos++;
                c.check(format.url.contains("/aweme/v1/play/"),
                        "the row carries the re-signing redirector, not a page-scoped url");
                c.check(format.sizeBytes > 0, format.qualityLabel + " states its size");
                c.check(!format.sizeApproximate, "TikTok states the size itself");
            }
            if (format.kind == Kind.AUDIO) {
                audio++;
            }
        }
        c.equal(6, videos, "six video rungs");
        c.equal(1, audio, "the post's track as an audio row");
        // A TikTok video is portrait: the label counts the short side, the pixel height is 1920.
        c.equal(1920, result.formats.get(0).height, "the best rung is the tall one");
        c.equal(1080, result.formats.get(0).width, "and it is portrait");
        c.equal("1080p", result.formats.get(0).qualityLabel, "labelled by the short side");
    }

    /** 3. A share link is followed to the post; a share link TikTok will not open says so. */
    private static void shortLink(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher()
                .redirect("https://vt.tiktok.com/ZSabcDEF/", POST, FixtureFetcher.read(
                        c.fixture("tiktok/post.html")));
        MediaResult result = new TikTokSite().resolve("https://vt.tiktok.com/ZSabcDEF/", fetcher);
        c.equal(6, videoRows(result), "the share link resolved to the post's ladder");

        // The same host, answered with TikTok's home page: there is no post id in it to recover.
        FixtureFetcher landing = new FixtureFetcher()
                .redirect("https://vt.tiktok.com/ZSabcDEF/", "https://www.tiktok.com/?_r=1",
                        "<html><body>home</body></html>");
        try {
            new TikTokSite().resolve("https://vt.tiktok.com/ZSabcDEF/", landing);
            throw new AssertionError("failed: a landing page with no post should not resolve");
        } catch (SiteFailure failure) {
            c.equal(SiteFailure.Cause.NOT_FOUND, failure.cause, "no post in the landing page");
            c.check(failure.sentence.contains("share"), "sentence says what to do: "
                    + failure.sentence);
        }
    }

    /** 4. The site's own refusal becomes a cause and a sentence. */
    private static void failures(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher().page(POST, c.fixture("tiktok/private.json"));
        try {
            new TikTokSite().resolve(POST, fetcher);
            throw new AssertionError("failed: a private post should not resolve");
        } catch (SiteFailure failure) {
            c.equal(SiteFailure.Cause.PRIVATE, failure.cause, "private");
            c.check(!failure.sentence.toLowerCase(java.util.Locale.US).contains("statusmsg"),
                    "no field names on screen");
        }
        FixtureFetcher gone = new FixtureFetcher().status(POST, 404);
        try {
            new TikTokSite().resolve(POST, gone);
            throw new AssertionError("failed: a missing post should not resolve");
        } catch (SiteFailure failure) {
            c.equal(SiteFailure.Cause.NOT_FOUND, failure.cause, "HTTP 404");
        }
    }

    /** 5. TikTok's rungs carry their own sound, so nothing needs a pair. */
    private static void pairRule(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher().page(POST, c.fixture("tiktok/post.html"));
        MediaResult result = new TikTokSite().resolve(POST, fetcher);
        for (MediaFormat format : result.formats) {
            c.check(format.pair == null, format.qualityLabel + " needs no pair");
            c.check(format.playable(), format.qualityLabel + " is playable");
            if (format.kind == Kind.VIDEO) {
                c.check(format.hasAudio, "a muxed rung says it has sound");
            }
        }
    }

    /** 6. A page in a shape we do not know is reported as the site changing. */
    private static void siteChanged(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher()
                .page(POST, "<html><body>nothing to see</body></html>");
        try {
            new TikTokSite().resolve(POST, fetcher);
            throw new AssertionError("failed: an unknown page should not resolve");
        } catch (SiteFailure failure) {
            c.equal(SiteFailure.Cause.SITE_CHANGED, failure.cause, "unknown page");
            c.check(!failure.isUsersBusiness(), "our breakage, not the person's");
        }
        // The blob is there but is not the JSON it should be.
        FixtureFetcher broken = new FixtureFetcher().page(POST,
                "<script id=\"__UNIVERSAL_DATA_FOR_REHYDRATION__\">{not json</script>");
        try {
            new TikTokSite().resolve(POST, broken);
            throw new AssertionError("failed: a broken blob should not resolve");
        } catch (SiteFailure failure) {
            c.equal(SiteFailure.Cause.SITE_CHANGED, failure.cause, "broken blob");
        }
    }

    private static int videoRows(MediaResult result) {
        int count = 0;
        for (MediaFormat format : result.formats) {
            if (format.kind == Kind.VIDEO) {
                count++;
            }
        }
        return count;
    }
}
