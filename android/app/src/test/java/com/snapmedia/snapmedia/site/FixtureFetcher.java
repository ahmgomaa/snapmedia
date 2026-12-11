package com.snapmedia.snapmedia.site;

import com.snapmedia.snapmedia.extractor.site.Fetcher;

import java.io.File;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * A Fetcher that serves saved answers, so a site test never touches the network.
 *
 * Anything it was not given answers 404 with no body, which is what the sites see for a url they
 * asked for by mistake. A route can also say where a redirect ended, which is how a short link is
 * tested without a redirect chain.
 */
final class FixtureFetcher implements Fetcher {

    private final Map<String, Response> routes = new LinkedHashMap<>();
    private final Map<String, Response> prefixes = new LinkedHashMap<>();
    final List<String> requests = new ArrayList<>();

    /**
     * A route that answers every url starting with [urlPrefix]. Some urls cannot be named exactly:
     * a manifest address carries an expiry and a signature that change on every request, so the
     * test names the part that does not.
     */
    FixtureFetcher prefix(String urlPrefix, File fixture) throws IOException {
        prefixes.put(urlPrefix, new Response(200, urlPrefix, read(fixture),
                new HashMap<String, String>()));
        return this;
    }

    /** The same, for a body written in the test rather than saved. */
    FixtureFetcher prefixBody(String urlPrefix, String body) {
        prefixes.put(urlPrefix, new Response(200, urlPrefix, body, new HashMap<String, String>()));
        return this;
    }

    FixtureFetcher page(String url, File fixture) throws IOException {
        String body = fixture == null ? "" : read(fixture);
        return route(url, new Response(200, url, body, new HashMap<String, String>()));
    }

    FixtureFetcher page(String url, String body) {
        return route(url, new Response(200, url, body, new HashMap<String, String>()));
    }

    FixtureFetcher redirect(String url, String finalUrl, String body) {
        return route(url, new Response(200, finalUrl, body, new HashMap<String, String>()));
    }

    FixtureFetcher status(String url, int status) {
        return route(url, new Response(status, url, "", new HashMap<String, String>()));
    }

    FixtureFetcher body(String url, int status, String body) {
        return route(url, new Response(status, url, body, new HashMap<String, String>()));
    }

    private FixtureFetcher route(String url, Response response) {
        routes.put(url, response);
        return this;
    }

    @Override
    public Response get(String url, Map<String, String> headers) {
        requests.add(url);
        Response response = routes.get(url);
        if (response != null) {
            return response;
        }
        String longest = "";
        for (String candidate : prefixes.keySet()) {
            if (url.startsWith(candidate) && candidate.length() > longest.length()) {
                longest = candidate;
            }
        }
        if (longest.length() > 0) {
            Response saved = prefixes.get(longest);
            return new Response(saved.status, url, saved.body, saved.headers);
        }
        return new Response(404, url, "", new HashMap<String, String>());
    }

    @Override
    public Response post(String url, String body, Map<String, String> headers) {
        return get(url, headers);
    }

    static String read(File file) throws IOException {
        return new String(Files.readAllBytes(file.toPath()), StandardCharsets.UTF_8);
    }
}
