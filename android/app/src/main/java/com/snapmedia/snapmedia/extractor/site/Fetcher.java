package com.snapmedia.snapmedia.extractor.site;

import java.io.IOException;
import java.util.Map;

/**
 * Everything an extractor is allowed to do to the network.
 *
 * It exists so a test can serve a saved page instead of the site: an extractor never opens a
 * connection itself, it asks its Fetcher. That is what makes a site change show up as a failing
 * test rather than as a bug on someone's phone.
 */
public interface Fetcher {

    /** One answer: what came back, where the redirects ended, and the body. */
    final class Response {
        public final int status;
        public final String finalUrl;
        public final String body;
        public final Map<String, String> headers;

        public Response(int status, String finalUrl, String body, Map<String, String> headers) {
            this.status = status;
            this.finalUrl = finalUrl == null ? "" : finalUrl;
            this.body = body == null ? "" : body;
            this.headers = headers;
        }

        public boolean ok() {
            return status >= 200 && status < 300;
        }
    }

    Response get(String url, Map<String, String> headers) throws IOException;

    Response post(String url, String body, Map<String, String> headers) throws IOException;
}
