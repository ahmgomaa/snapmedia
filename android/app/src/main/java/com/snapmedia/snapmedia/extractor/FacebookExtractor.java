package com.snapmedia.snapmedia.extractor;

import java.net.HttpURLConnection;
import java.net.URL;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Facebook.
 *
 * There is no public api for a video's files, so this scrapes the page. Two pages are tried:
 * the link itself (which serves the progressive urls for some posts) and, when that page is the
 * logged-out login wall, the video embed player, which still renders {@code hd_src} / {@code sd_src}
 * for a public video. Both are JSON blobs inside the html with the slashes escaped, so every match
 * is unescaped before it becomes a format. Sizes are not in the page, so each url gets a HEAD
 * request for its Content-Length.
 *
 * Fragile by nature: when Facebook changes the page, this class is the one that needs the fix.
 */
public class FacebookExtractor implements SiteExtractor {

    private static final Pattern HD = Pattern.compile(
            "\"hd_src(?:_no_ratelimit)?\"\\s*:\\s*\"(https[^\"]+)\"");
    private static final Pattern SD = Pattern.compile(
            "\"sd_src(?:_no_ratelimit)?\"\\s*:\\s*\"(https[^\"]+)\"");
    private static final Pattern PLAYABLE = Pattern.compile(
            "\"playable_url(?:_quality_hd)?\"\\s*:\\s*\"(https[^\"]+)\"");
    private static final Pattern NATIVE_HD = Pattern.compile(
            "\"browser_native_hd_url\"\\s*:\\s*\"(https[^\"]+)\"");
    private static final Pattern NATIVE_SD = Pattern.compile(
            "\"browser_native_sd_url\"\\s*:\\s*\"(https[^\"]+)\"");
    private static final Pattern OG_VIDEO = Pattern.compile(
            "<meta[^>]+property=\"og:video(?::secure_url|:url)?\"[^>]*content=\"([^\"]+)\"");
    private static final Pattern OG_TITLE = Pattern.compile(
            "<meta[^>]+(?:property|name)=\"og:title\"[^>]*content=\"([^\"]*)\"");
    private static final Pattern OG_IMAGE = Pattern.compile(
            "<meta[^>]+(?:property|name)=\"og:image\"[^>]*content=\"([^\"]*)\"");

    private static final Pattern[] VIDEO_ID = {
            Pattern.compile("/videos/(?:[^/]+/)?(\\d{6,})"),
            Pattern.compile("[?&]v=(\\d{6,})"),
            Pattern.compile("/reel/(\\d{6,})"),
            Pattern.compile("/video\\.php\\?[^#]*\\bid=(\\d{6,})"),
            Pattern.compile("/watch/?\\?(?:[^#]*&)?v=(\\d{6,})"),
    };

    private static final Pattern SHORT = Pattern.compile(
            "^(?:https?://)?(?:www\\.)?(?:fb\\.watch|fb\\.me)/|^(?:https?://)?(?:www\\.|m\\.)?"
                    + "facebook\\.com/share/");

    @Override
    public String name() {
        return "facebook";
    }

    @Override
    public boolean matches(String url) {
        if (url == null) {
            return false;
        }
        String host = hostOf(url);
        return host.equals("facebook.com") || host.endsWith(".facebook.com")
                || host.equals("fb.watch") || host.equals("fb.me");
    }

    @Override
    public VideoResult extract(String url) throws Exception {
        String page = url.contains("://") ? url : "https://" + url;
        if (SHORT.matcher(page.toLowerCase(Locale.US)).find()) {
            // fb.watch and /share/ links only carry the id after their redirect.
            String resolved = finalUrl(page);
            if (resolved.length() > 0) {
                page = resolved;
            }
        }
        String id = videoId(page);

        VideoResult result = new VideoResult();
        result.site = name();
        Set<String> seen = new HashSet<>();
        List<Candidate> candidates = new ArrayList<>();
        List<String> log = new ArrayList<>();

        String html = "";
        try {
            html = Http.get(page, pageHeaders());
        } catch (Exception ignored) {
            // A login wall can come back as an error page; the embed below is the fallback.
        }
        int fromPage = collect(candidates, seen, html);
        if (fromPage > 0) {
            log.add(fromPage + " urls from the page html");
        }

        if (candidates.isEmpty() && id.length() > 0) {
            // The embed player only answers a desktop user agent; the mobile one gets bounced.
            try {
                String embed = Http.get("https://www.facebook.com/video/embed?video_id=" + id,
                        embedHeaders());
                int fromEmbed = collect(candidates, seen, embed);
                if (fromEmbed > 0) {
                    log.add(fromEmbed + " urls from the video embed player");
                }
                fillMeta(result, embed);
            } catch (Exception ignored) {
                // Fall through to the "no playable url" report below.
            }
        }
        fillMeta(result, html);
        if (candidates.isEmpty()) {
            throw new IllegalStateException("facebook page had no playable url");
        }

        Map<String, String> downloadHeaders = downloadHeaders();
        for (Candidate candidate : candidates) {
            long size = probeSize(candidate.url, downloadHeaders);
            SiteFormat format = new SiteFormat(candidate.url, "mp4", "video/mp4",
                    SiteFormat.VIDEO, 0, 0, size, candidate.bitrateKbps, candidate.quality);
            format.withHeader("User-Agent", Http.MOBILE_UA)
                    .withHeader("Referer", "https://www.facebook.com/");
            result.formats.add(format);
        }
        log.add("sizes from HEAD requests");
        StringBuilder line = new StringBuilder("facebook: ");
        for (int i = 0; i < log.size(); i++) {
            if (i > 0) {
                line.append(", ");
            }
            line.append(log.get(i));
        }
        result.logLine = line.toString();
        return result;
    }

    /** Adds every progressive url found in this html; returns how many were new. */
    private int collect(List<Candidate> out, Set<String> seen, String html) {
        if (html == null || html.length() == 0) {
            return 0;
        }
        int added = 0;
        added += addAll(out, seen, HD, html, "720p", 1_500);
        added += addAll(out, seen, NATIVE_HD, html, "720p", 1_500);
        added += addAll(out, seen, PLAYABLE, html, "video", 900);
        added += addAll(out, seen, SD, html, "360p", 600);
        added += addAll(out, seen, NATIVE_SD, html, "360p", 600);
        added += addAll(out, seen, OG_VIDEO, html, "video", 0);
        return added;
    }

    private int addAll(List<Candidate> out, Set<String> seen, Pattern pattern, String html,
                       String quality, int bitrateKbps) {
        int added = 0;
        Matcher matcher = pattern.matcher(html);
        while (matcher.find()) {
            String link = unescape(matcher.group(1));
            if (link.length() == 0 || !seen.add(link)) {
                continue;
            }
            out.add(new Candidate(link, quality, bitrateKbps));
            added++;
        }
        return added;
    }

    /** One progressive url found in the page, before its size is known. */
    private static final class Candidate {
        final String url;
        final String quality;
        final int bitrateKbps;

        Candidate(String url, String quality, int bitrateKbps) {
            this.url = url;
            this.quality = quality;
            this.bitrateKbps = bitrateKbps;
        }
    }

    private static Map<String, String> downloadHeaders() {
        Map<String, String> headers = new HashMap<>();
        headers.put("User-Agent", Http.MOBILE_UA);
        headers.put("Referer", "https://www.facebook.com/");
        return headers;
    }

    private static void fillMeta(VideoResult result, String html) {
        if (html == null || html.length() == 0) {
            return;
        }
        Matcher title = OG_TITLE.matcher(html);
        if (title.find()) {
            result.title = unescape(title.group(1));
        }
        Matcher image = OG_IMAGE.matcher(html);
        if (image.find()) {
            result.thumbnailUrl = unescape(image.group(1));
        }
    }

    private static Map<String, String> embedHeaders() {
        Map<String, String> headers = new HashMap<>();
        headers.put("User-Agent", Http.DESKTOP_UA);
        headers.put("Accept-Language", "en-US,en;q=0.9");
        return headers;
    }

    private static Map<String, String> pageHeaders() {
        Map<String, String> headers = new HashMap<>();
        headers.put("User-Agent", Http.MOBILE_UA);
        headers.put("Accept-Language", "en-US,en;q=0.9");
        return headers;
    }

    /**
     * Byte size for one url. The page never says it, and fbcdn answers a HEAD with the length, so
     * that is the cheap path; a one-byte ranged GET is the fallback for hosts that refuse HEAD.
     */
    static long probeSize(String url, Map<String, String> headers) {
        HttpURLConnection conn = null;
        try {
            conn = (HttpURLConnection) new URL(url).openConnection();
            conn.setConnectTimeout(10000);
            conn.setReadTimeout(10000);
            conn.setInstanceFollowRedirects(true);
            conn.setRequestMethod("HEAD");
            if (headers != null) {
                for (Map.Entry<String, String> header : headers.entrySet()) {
                    conn.setRequestProperty(header.getKey(), header.getValue());
                }
            }
            int code = conn.getResponseCode();
            if (code >= 200 && code < 400) {
                long length = contentLength(conn.getHeaderField("Content-Length"));
                if (length > 0) {
                    return length;
                }
            }
        } catch (Exception ignored) {
            // Fall through to the ranged GET.
        } finally {
            if (conn != null) {
                conn.disconnect();
            }
        }
        try {
            conn = (HttpURLConnection) new URL(url).openConnection();
            conn.setConnectTimeout(10000);
            conn.setReadTimeout(10000);
            conn.setInstanceFollowRedirects(true);
            if (headers != null) {
                for (Map.Entry<String, String> header : headers.entrySet()) {
                    conn.setRequestProperty(header.getKey(), header.getValue());
                }
            }
            conn.setRequestProperty("Range", "bytes=0-0");
            int code = conn.getResponseCode();
            if (code == 206) {
                String range = conn.getHeaderField("Content-Range");
                if (range != null) {
                    int slash = range.lastIndexOf('/');
                    if (slash > 0) {
                        return contentLength(range.substring(slash + 1));
                    }
                }
            }
        } catch (Exception ignored) {
            // No size is a label detail, not a failure.
        } finally {
            if (conn != null) {
                conn.disconnect();
            }
        }
        return 0L;
    }

    private static long contentLength(String value) {
        if (value == null) {
            return 0L;
        }
        try {
            return Long.parseLong(value.trim());
        } catch (NumberFormatException ignored) {
            return 0L;
        }
    }

    /** Final url after the redirect chain, for the short forms that only carry a code. */
    private static String finalUrl(String url) {
        String current = url;
        try {
            for (int hop = 0; hop < 6; hop++) {
                HttpURLConnection conn = (HttpURLConnection) new URL(current).openConnection();
                conn.setConnectTimeout(15000);
                conn.setReadTimeout(15000);
                conn.setInstanceFollowRedirects(false);
                conn.setRequestMethod("GET");
                conn.setRequestProperty("User-Agent", Http.MOBILE_UA);
                int code = conn.getResponseCode();
                String location = conn.getHeaderField("Location");
                conn.disconnect();
                if (code >= 300 && code < 400 && location != null && location.length() > 0) {
                    current = new URL(new URL(current), location).toString();
                    continue;
                }
                return current;
            }
        } catch (Exception ignored) {
            // Keep the link we were given; the scrape below will report what it found.
        }
        return current;
    }

    private static String videoId(String url) {
        for (Pattern pattern : VIDEO_ID) {
            Matcher matcher = pattern.matcher(url);
            if (matcher.find()) {
                return matcher.group(1);
            }
        }
        return "";
    }

    private static String unescape(String value) {
        return value.replace("\\u0025", "%")
                .replace("\\/", "/")
                .replace("\\u0026", "&")
                .replace("&amp;", "&");
    }

    private static String hostOf(String url) {
        String rest = url.trim();
        int scheme = rest.indexOf("://");
        if (scheme >= 0) {
            rest = rest.substring(scheme + 3);
        }
        int slash = rest.indexOf('/');
        if (slash >= 0) {
            rest = rest.substring(0, slash);
        }
        int at = rest.indexOf('@');
        if (at >= 0) {
            rest = rest.substring(at + 1);
        }
        int colon = rest.indexOf(':');
        if (colon >= 0) {
            rest = rest.substring(0, colon);
        }
        return rest.toLowerCase(Locale.US);
    }
}
