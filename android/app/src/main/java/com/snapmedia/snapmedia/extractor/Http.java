package com.snapmedia.snapmedia.extractor;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.Map;
import java.util.zip.GZIPInputStream;

/** Minimal HTTP for the extractors: no dependencies, gzip, headers, timeouts. */
final class Http {

    static final String DESKTOP_UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
            + "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36";
    static final String MOBILE_UA = "Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 "
            + "(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36";

    private Http() {
    }

    static String get(String url, Map<String, String> headers) throws Exception {
        return request(url, "GET", null, headers);
    }

    static String post(String url, String body, Map<String, String> headers) throws Exception {
        return request(url, "POST", body, headers);
    }

    private static String request(String url, String method, String body,
                                  Map<String, String> headers) throws Exception {
        HttpURLConnection conn = (HttpURLConnection) new URL(url).openConnection();
        conn.setConnectTimeout(15000);
        conn.setReadTimeout(25000);
        conn.setRequestMethod(method);
        conn.setInstanceFollowRedirects(true);
        conn.setRequestProperty("Accept-Encoding", "gzip");
        conn.setRequestProperty("User-Agent", DESKTOP_UA);
        if (headers != null) {
            for (Map.Entry<String, String> entry : headers.entrySet()) {
                conn.setRequestProperty(entry.getKey(), entry.getValue());
            }
        }
        if (body != null) {
            conn.setDoOutput(true);
            conn.setRequestProperty("Content-Type", "application/json");
            conn.getOutputStream().write(body.getBytes("UTF-8"));
        }
        int code = conn.getResponseCode();
        InputStream raw = code >= 400 ? conn.getErrorStream() : conn.getInputStream();
        if (raw == null) {
            throw new IllegalStateException("HTTP " + code + " with no body");
        }
        InputStream in = "gzip".equalsIgnoreCase(conn.getContentEncoding())
                ? new GZIPInputStream(raw) : raw;
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        byte[] buffer = new byte[16 * 1024];
        int read;
        while ((read = in.read(buffer)) > 0) {
            out.write(buffer, 0, read);
        }
        in.close();
        String text = out.toString("UTF-8");
        if (code >= 400) {
            throw new IllegalStateException("HTTP " + code + " for " + url);
        }
        return text;
    }
}
