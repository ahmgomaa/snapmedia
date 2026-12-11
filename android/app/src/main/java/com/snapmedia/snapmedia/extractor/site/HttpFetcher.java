package com.snapmedia.snapmedia.extractor.site;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.zip.GZIPInputStream;

/** The Fetcher the app uses: gzip-aware, follows redirects, and says where they ended. */
public final class HttpFetcher implements Fetcher {

    public static final String DESKTOP_UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
            + "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36";
    public static final String MOBILE_UA = "Mozilla/5.0 (Linux; Android 13; Pixel 7) "
            + "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36";

    private static final int CONNECT_TIMEOUT_MS = 15000;
    private static final int READ_TIMEOUT_MS = 25000;

    private final String userAgent;

    public HttpFetcher() {
        this(DESKTOP_UA);
    }

    public HttpFetcher(String userAgent) {
        this.userAgent = userAgent;
    }

    @Override
    public Response get(String url, Map<String, String> headers) throws IOException {
        return request(url, "GET", null, headers);
    }

    @Override
    public Response post(String url, String body, Map<String, String> headers) throws IOException {
        return request(url, "POST", body, headers);
    }

    private Response request(String url, String method, String body, Map<String, String> headers)
            throws IOException {
        HttpURLConnection connection = (HttpURLConnection) new URL(url).openConnection();
        try {
            connection.setConnectTimeout(CONNECT_TIMEOUT_MS);
            connection.setReadTimeout(READ_TIMEOUT_MS);
            connection.setRequestMethod(method);
            connection.setInstanceFollowRedirects(true);
            connection.setRequestProperty("Accept-Encoding", "gzip");
            connection.setRequestProperty("User-Agent", userAgent);
            if (headers != null) {
                for (Map.Entry<String, String> entry : headers.entrySet()) {
                    if (entry.getKey() != null && entry.getValue() != null) {
                        connection.setRequestProperty(entry.getKey(), entry.getValue());
                    }
                }
            }
            if (body != null) {
                connection.setDoOutput(true);
                connection.setRequestProperty("Content-Type", "application/json");
                OutputStream out = connection.getOutputStream();
                out.write(body.getBytes("UTF-8"));
                out.close();
            }
            int status = connection.getResponseCode();
            String finalUrl = connection.getURL() == null ? url : connection.getURL().toString();
            InputStream raw = status >= 400 ? connection.getErrorStream() : connection.getInputStream();
            String text = "";
            if (raw != null) {
                InputStream in = "gzip".equalsIgnoreCase(connection.getContentEncoding())
                        ? new GZIPInputStream(raw) : raw;
                ByteArrayOutputStream buffer = new ByteArrayOutputStream();
                byte[] chunk = new byte[16 * 1024];
                int read;
                while ((read = in.read(chunk)) > 0) {
                    buffer.write(chunk, 0, read);
                }
                in.close();
                text = buffer.toString("UTF-8");
            }
            Map<String, String> responseHeaders = new HashMap<>();
            for (Map.Entry<String, List<String>> entry : connection.getHeaderFields().entrySet()) {
                if (entry.getKey() != null && entry.getValue() != null && !entry.getValue().isEmpty()) {
                    responseHeaders.put(entry.getKey().toLowerCase(java.util.Locale.US),
                            entry.getValue().get(0));
                }
            }
            return new Response(status, finalUrl, text, responseHeaders);
        } finally {
            connection.disconnect();
        }
    }
}
