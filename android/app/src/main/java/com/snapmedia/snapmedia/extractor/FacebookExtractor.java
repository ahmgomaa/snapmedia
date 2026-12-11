package com.snapmedia.snapmedia.extractor;

import java.util.HashMap;
import java.util.LinkedHashSet;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Facebook. Public videos expose their progressive URLs inside the page HTML; the mobile UA gets
 * the light page that carries them. Fragile by nature: when Facebook changes the page, this class
 * is the one that needs the fix.
 */
public class FacebookExtractor implements SiteExtractor {

    private static final Pattern HD = Pattern.compile("\"hd_src(?:_no_ratelimit)?\"\\s*:\\s*\"(https[^\"]+)\"");
    private static final Pattern SD = Pattern.compile("\"sd_src(?:_no_ratelimit)?\"\\s*:\\s*\"(https[^\"]+)\"");
    private static final Pattern PLAYABLE = Pattern.compile("\"playable_url(?:_quality_hd)?\"\\s*:\\s*\"(https[^\"]+)\"");
    private static final Pattern TITLE = Pattern.compile("<meta[^>]+property=\"og:title\"[^>]+content=\"([^\"]*)\"");
    private static final Pattern IMAGE = Pattern.compile("<meta[^>]+property=\"og:image\"[^>]+content=\"([^\"]*)\"");

    @Override
    public String name() {
        return "facebook";
    }

    @Override
    public boolean matches(String url) {
        if (url == null) {
            return false;
        }
        String lower = url.toLowerCase();
        return lower.contains("facebook.com") || lower.contains("fb.watch");
    }

    @Override
    public VideoResult extract(String url) throws Exception {
        Map<String, String> headers = new HashMap<>();
        headers.put("User-Agent", Http.MOBILE_UA);
        headers.put("Accept-Language", "en-US,en;q=0.9");
        String html = Http.get(url, headers);

        VideoResult result = new VideoResult();
        result.site = name();
        Matcher title = TITLE.matcher(html);
        if (title.find()) {
            result.title = unescape(title.group(1));
        }
        Matcher image = IMAGE.matcher(html);
        if (image.find()) {
            result.thumbnailUrl = unescape(image.group(1));
        }

        Set<String> seen = new LinkedHashSet<>();
        addAll(result, seen, HD, html, "720p", 1_500);
        addAll(result, seen, PLAYABLE, html, "video", 900);
        addAll(result, seen, SD, html, "360p", 600);

        if (result.formats.isEmpty()) {
            throw new IllegalStateException("facebook page had no playable url");
        }
        result.logLine = "facebook: " + result.formats.size() + " progressive urls from page html";
        return result;
    }

    private void addAll(VideoResult result, Set<String> seen, Pattern pattern, String html,
                        String quality, int bitrateKbps) {
        Matcher matcher = pattern.matcher(html);
        while (matcher.find()) {
            String link = unescape(matcher.group(1)).replace("\\/", "/");
            if (!seen.add(link)) {
                continue;
            }
            SiteFormat format = new SiteFormat(link, "mp4", "video/mp4", SiteFormat.VIDEO,
                    0, 0, 0L, bitrateKbps, quality);
            format.withHeader("User-Agent", Http.MOBILE_UA)
                    .withHeader("Referer", "https://www.facebook.com/");
            result.formats.add(format);
        }
    }

    private static String unescape(String value) {
        return value.replace("\\u0025", "%").replace("\\/", "/").replace("&amp;", "&");
    }
}
