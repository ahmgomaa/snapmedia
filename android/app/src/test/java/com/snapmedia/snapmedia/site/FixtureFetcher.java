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
    final List<String> requests = new ArrayList<>();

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
        return response != null ? response
                : new Response(404, url, "", new HashMap<String, String>());
    }

    @Override
    public Response post(String url, String body, Map<String, String> headers) {
        return get(url, headers);
    }

    static String read(File file) throws IOException {
        return new String(Files.readAllBytes(file.toPath()), StandardCharsets.UTF_8);
    }
}
