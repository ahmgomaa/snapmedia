package com.snapmedia.snapmedia;

import android.text.TextUtils;

import java.io.BufferedReader;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.net.HttpURLConnection;
import java.net.URI;
import java.net.URL;
import java.nio.charset.Charset;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Finds direct media links in a page's HTML. Used by the share target, where there is no
 * WebView and therefore no page script: it reads what the server sends, nothing more.
 */
public final class PageMediaFinder {

    private static final String UA = "Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 "
            + "(KHTML, like Gecko) Chrome/120.0 Mobile Safari/537.36";

    private static final Pattern META_VIDEO = Pattern.compile(
            "<meta[^>]+(?:property|name)\\s*=\\s*[\"'](?:og:video(?::url|:secure_url)?|twitter:player:stream)[\"'][^>]*>",
            Pattern.CASE_INSENSITIVE);
    private static final Pattern CONTENT_ATTR = Pattern.compile(
            "content\\s*=\\s*[\"']([^\"']+)[\"']", Pattern.CASE_INSENSITIVE);
    private static final Pattern TAG_SRC = Pattern.compile(
            "<(?:video|audio|source|embed)[^>]*\\ssrc\\s*=\\s*[\"']([^\"']+)[\"']",
            Pattern.CASE_INSENSITIVE);
    private static final Pattern JSON_CONTENT_URL = Pattern.compile(
            "\"contentUrl\"\\s*:\\s*\"([^\"]+)\"", Pattern.CASE_INSENSITIVE);
    private static final Pattern ANY_MEDIA_URL = Pattern.compile(
            "[\"'](https?://[^\"'\\s]+?[.](?:mp4|m4v|webm|mkv|mov|m4a|mp3|aac|ogg|opus|wav|flac|m3u8|mpd)(?:[?#][^\"'\\s]*)?)[\"']",
            Pattern.CASE_INSENSITIVE);
    private static final Pattern LINK_IN_TEXT = Pattern.compile("https?://[^\\s\"'<>]+",
            Pattern.CASE_INSENSITIVE);

    private PageMediaFinder() {
    }

    /** First http(s) link inside a shared text block, or an empty string. */
    public static String firstUrlIn(String text) {
        if (TextUtils.isEmpty(text)) {
            return "";
        }
        Matcher matcher = LINK_IN_TEXT.matcher(text);
        if (matcher.find()) {
            return matcher.group();
        }
        return "";
    }

    /** Ordered media candidates found in the page source. */
    public static List<MediaItem> find(String html, String pageUrl, String pageTitle) {
        List<MediaItem> out = new ArrayList<>();
        if (TextUtils.isEmpty(html)) {
            return out;
        }
        Set<String> seen = new LinkedHashSet<>();
        List<String> raw = new ArrayList<>();

        Matcher meta = META_VIDEO.matcher(html);
        while (meta.find()) {
            Matcher content = CONTENT_ATTR.matcher(meta.group());
            if (content.find()) {
                raw.add(content.group(1));
            }
        }
        Matcher tags = TAG_SRC.matcher(html);
        while (tags.find()) {
            raw.add(tags.group(1));
        }
        Matcher json = JSON_CONTENT_URL.matcher(html);
        while (json.find()) {
            raw.add(json.group(1).replace("\\/", "/"));
        }
        Matcher any = ANY_MEDIA_URL.matcher(html);
        while (any.find()) {
            raw.add(any.group(1));
        }

        for (int i = 0; i < raw.size(); i++) {
            String resolved = resolve(pageUrl, raw.get(i));
            if (TextUtils.isEmpty(resolved) || seen.contains(resolved)) {
                continue;
            }
            MediaItem item = MediaDetector.detect(resolved, pageUrl, pageTitle, null, "shared");
            if (item == null || item.kind == MediaItem.KIND_IMAGE || item.isStream()) {
                continue;
            }
            seen.add(resolved);
            out.add(item);
        }
        return out;
    }

    /** Downloads a page and returns its HTML, or an empty string. */
    public static String fetch(String pageUrl) {
        HttpURLConnection connection = null;
        try {
            URL url = new URL(pageUrl);
            connection = (HttpURLConnection) url.openConnection();
            connection.setInstanceFollowRedirects(true);
            connection.setConnectTimeout(15000);
            connection.setReadTimeout(20000);
            connection.setRequestProperty("User-Agent", UA);
            connection.setRequestProperty("Accept", "text/html,application/xhtml+xml,*/*;q=0.8");
            int code = connection.getResponseCode();
            if (code < 200 || code >= 400) {
                return "";
            }
            String type = connection.getContentType();
            Charset charset = Charset.forName("UTF-8");
            if (type != null && type.toLowerCase(Locale.US).contains("charset=")) {
                String name = type.substring(type.toLowerCase(Locale.US).indexOf("charset=") + 8).trim();
                int end = name.indexOf(';');
                if (end > 0) {
                    name = name.substring(0, end);
                }
                try {
                    charset = Charset.forName(name.trim().replace("\"", ""));
                } catch (Exception ignored) {
                }
            }
            StringBuilder sb = new StringBuilder();
            InputStream stream = connection.getInputStream();
            BufferedReader reader = new BufferedReader(new InputStreamReader(stream, charset));
            try {
                char[] buffer = new char[8192];
                int read;
                while ((read = reader.read(buffer)) > 0) {
                    sb.append(buffer, 0, read);
                    if (sb.length() > 1500000) {
                        break;
                    }
                }
            } finally {
                reader.close();
            }
            return sb.toString();
        } catch (Exception e) {
            return "";
        } finally {
            if (connection != null) {
                connection.disconnect();
            }
        }
    }

    private static String resolve(String base, String candidate) {
        if (TextUtils.isEmpty(candidate)) {
            return "";
        }
        String value = candidate.trim();
        if (value.startsWith("http://") || value.startsWith("https://")) {
            return value;
        }
        if (value.startsWith("//")) {
            return "https:" + value;
        }
        try {
            return new URI(base).resolve(value).toString();
        } catch (Exception e) {
            return "";
        }
    }
}
