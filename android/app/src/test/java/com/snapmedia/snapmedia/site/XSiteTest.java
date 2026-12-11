package com.snapmedia.snapmedia.site;

import com.snapmedia.snapmedia.extractor.site.Kind;
import com.snapmedia.snapmedia.extractor.site.MediaFormat;
import com.snapmedia.snapmedia.extractor.site.MediaResult;
import com.snapmedia.snapmedia.extractor.site.Site;
import com.snapmedia.snapmedia.extractor.site.SiteFailure;
import com.snapmedia.snapmedia.extractor.site.x.XSite;

import java.io.File;

/**
 * Six checks for X, against a saved answer from the syndication endpoint.
 *
 * `extractor/x/syndication.json` is the answer the embed widget gets for one public post, kept
 * whole. `no-post.json` is the same shape with no post in it. The guest-token path is exercised
 * through routes the test writes, because its query id rotates and its answers are large.
 */
public final class XSiteTest {

    private static final String POST_ID = "2129970197230489816";
    private static final String SYNDICATION =
            "https://cdn.syndication.twimg.com/tweet-result?id=" + POST_ID;
    private static final String GRAPHQL = "https://x.com/i/api/graphql/";
    private static final String GUEST = "https://api.x.com/1.1/guest/activate.json";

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
        c.done("x");
    }

    /** 1. It claims post links on both hosts and refuses anything else. */
    private static void routing(Checks c) {
        Site site = new XSite();
        c.equal("x", site.id(), "id");
        c.check(site.matches("https://x.com/NASA/status/" + POST_ID), "x.com post");
        c.check(site.matches("https://twitter.com/NASA/status/" + POST_ID), "twitter.com post");
        c.check(site.matches("https://mobile.twitter.com/NASA/status/" + POST_ID), "a subdomain");
        c.check(!site.matches("https://x.com/NASA"), "a profile, not a post");
        c.check(!site.matches("https://example.com/NASA/status/" + POST_ID), "another host");
    }

    /** 2. The mp4 rungs of the post become rows, best bitrate first. */
    private static void normalPost(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher()
                .prefix(SYNDICATION, c.fixture("x/syndication.json"));
        MediaResult result = new XSite().resolve("https://x.com/NASA/status/" + POST_ID, fetcher);

        c.equal("x", result.site, "site");
        c.equal("NASA", result.author, "author");
        c.equal(33, result.durationSeconds, "duration from duration_millis");
        c.equal(4, result.formats.size(), "four mp4 rungs");
        c.check(result.title.contains("Roman"), "the post's own words: " + result.title);
        c.check(result.logLine.contains("syndication"), "log line names the path");
        int previous = Integer.MAX_VALUE;
        for (MediaFormat format : result.formats) {
            c.equal(Kind.VIDEO, format.kind, "a video rung");
            c.equal("video/mp4", format.mime, "mime");
            c.check(format.playable(), "playable");
            c.check(format.bitrateKbps < previous, "bitrates descend");
            previous = format.bitrateKbps;
        }
        c.equal(10368, result.formats.get(0).bitrateKbps, "the best rung's bitrate");
    }

    /** 3. A link carrying a share suffix is the same post, and so is the twitter.com form. */
    private static void shortLink(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher()
                .prefix(SYNDICATION, c.fixture("x/syndication.json"));
        MediaResult withQuery = new XSite().resolve(
                "https://twitter.com/NASA/status/" + POST_ID + "?s=20&t=AbCdEf", fetcher);
        c.equal(4, withQuery.formats.size(), "a link with a share suffix resolves");
        c.equal("NASA", withQuery.author, "same post");
        c.check(fetcher.requests.get(0).startsWith(SYNDICATION), "asked for the id, not the link");
    }

    /** 4. A post that is gone is NOT_FOUND; a post with no video is NO_MEDIA. */
    private static void failures(Checks c) throws Exception {
        // Nothing routed: the syndication endpoint answers 404, and so does the guest call.
        FixtureFetcher gone = new FixtureFetcher();
        try {
            new XSite().resolve("https://x.com/NASA/status/" + POST_ID, gone);
            throw new AssertionError("failed: a missing post should not resolve");
        } catch (SiteFailure failure) {
            c.check(failure.cause == SiteFailure.Cause.NOT_FOUND
                    || failure.cause == SiteFailure.Cause.SIGN_IN_REQUIRED,
                    "a missing post is not a crash: " + failure.cause);
            c.check(failure.sentence.length() > 0, "it has a sentence");
        }
        // The post is there and holds no video: the second path refusing does not change that.
        FixtureFetcher noVideo = new FixtureFetcher()
                .prefix(SYNDICATION, c.fixture("x/no-post.json"))
                .page(GUEST, "{\"guest_token\":\"1200000000000000000\"}")
                .prefixBody(GRAPHQL, "{\"data\":{}}");
        try {
            new XSite().resolve("https://x.com/NASA/status/" + POST_ID, noVideo);
            throw new AssertionError("failed: a post with no video should not resolve");
        } catch (SiteFailure failure) {
            c.equal(SiteFailure.Cause.NO_MEDIA, failure.cause, "no video in the post");
            c.check(!failure.isUsersBusiness() == false, "the person can act on it");
        }
        // X refusing a guest token is a sign-in wall.
        FixtureFetcher refused = new FixtureFetcher()
                .status(GUEST, 403);
        try {
            new XSite().resolve("https://x.com/NASA/status/" + POST_ID, refused);
            throw new AssertionError("failed: a refused guest token should not resolve");
        } catch (SiteFailure failure) {
            c.equal(SiteFailure.Cause.SIGN_IN_REQUIRED, failure.cause, "refused guest token");
        }
    }

    /** 5. X's rungs are muxed mp4, so no row needs a pair. */
    private static void pairRule(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher()
                .prefix(SYNDICATION, c.fixture("x/syndication.json"));
        MediaResult result = new XSite().resolve("https://x.com/NASA/status/" + POST_ID, fetcher);
        for (MediaFormat format : result.formats) {
            c.check(format.pair == null, format.qualityLabel + " needs no pair");
            c.check(format.hasAudio, "a muxed rung says it has sound");
            c.check(format.playable(), "playable");
        }
    }

    /** 6. An answer in a shape we do not know is reported as the site changing. */
    private static void siteChanged(Checks c) throws Exception {
        FixtureFetcher fetcher = new FixtureFetcher()
                .prefixBody(SYNDICATION, "not json at all")
                .page(GUEST, "{\"guest_token\":\"1200000000000000000\"}")
                .prefixBody(GRAPHQL, "not json either");
        try {
            new XSite().resolve("https://x.com/NASA/status/" + POST_ID, fetcher);
            throw new AssertionError("failed: an unknown answer should not resolve");
        } catch (SiteFailure failure) {
            c.equal(SiteFailure.Cause.SITE_CHANGED, failure.cause, "unknown answer");
            c.check(!failure.isUsersBusiness(), "our breakage, not the person's");
        }
    }
}
