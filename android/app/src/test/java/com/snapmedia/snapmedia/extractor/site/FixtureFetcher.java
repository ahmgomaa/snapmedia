package com.snapmedia.snapmedia.extractor.site;

import java.io.IOException;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * A Fetcher that answers from saved pages instead of the network.
 *
 * A test registers the URL each fixture stands for, and any request the extractor makes that is not
 * registered fails the test loudly: an extractor that starts reaching for a new endpoint should show
 * up here, not in production.
 */
public final class FixtureFetcher implements Fetcher {

    private final Map<String, String> pages = new LinkedHashMap<>();
    private final Map<String, String> finalUrls = new LinkedHashMap<>();
    private final Map<String, Integer> statuses = new LinkedHashMap<>();
    private int requests;

    /** Serves {@code body} for {@code url}, as a 200 with no redirect. */
    public FixtureFetcher page(String url, String body) {
        pages.put(url, body);
        finalUrls.put(url, url);
        statuses.put(url, 200);
        return this;
    }

    /** Serves a body for a URL and reports where the request ended, for short-link cases. */
    public FixtureFetcher page(String url, String finalUrl, String body) {
        pages.put(url, body);
        finalUrls.put(url, finalUrl);
        statuses.put(url, 200);
        return this;
    }

    public FixtureFetcher status(String url, int status) {
        pages.put(url, "");
        finalUrls.put(url, url);
        statuses.put(url, status);
        return this;
    }

    public FixtureFetcher fixture(String url, Fixtures fixture) {
        return page(url, fixture.sourceUrl, fixture.body);
    }

    public int requests() {
        return requests;
    }

    @Override
    public Response get(String url, Map<String, String> headers) throws IOException {
        requests++;
        if (!pages.containsKey(url)) {
            throw new IOException("no fixture for GET " + url);
        }
        return new Response(statuses.get(url), finalUrls.get(url), pages.get(url),
                new LinkedHashMap<String, String>());
    }

    @Override
    public Response post(String url, String body, Map<String, String> headers) throws IOException {
        requests++;
        if (!pages.containsKey(url)) {
            throw new IOException("no fixture for POST " + url);
        }
        return new Response(statuses.get(url), finalUrls.get(url), pages.get(url),
                new LinkedHashMap<String, String>());
    }
}
