package com.snapmedia.snapmedia.extractor;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.HashMap;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * TikTok. The public page ships the whole item as JSON in a script tag
 * (__UNIVERSAL_DATA_FOR_REHYDRATION__), so the bitrate ladder comes straight from the site.
 */
public class TikTokExtractor implements SiteExtractor {

    private static final Pattern ID = Pattern.compile("/(?:video|photo)/(\\d{6,})");
    private static final Pattern SCRIPT = Pattern.compile(
            "<script[^>]+id=\"__UNIVERSAL_DATA_FOR_REHYDRATION__\"[^>]*>(.*?)</script>",
            Pattern.DOTALL);

    @Override
    public String name() {
        return "tiktok";
    }

    @Override
    public boolean matches(String url) {
        if (url == null) {
            return false;
        }
        String lower = url.toLowerCase();
        return (lower.contains("tiktok.com")) && ID.matcher(lower).find();
    }

    @Override
    public VideoResult extract(String url) throws Exception {
        Map<String, String> headers = new HashMap<>();
        headers.put("User-Agent", Http.DESKTOP_UA);
        headers.put("Accept-Language", "en-US,en;q=0.9");
        String html = Http.get(url, headers);

        Matcher script = SCRIPT.matcher(html);
        if (!script.find()) {
            throw new IllegalStateException("tiktok page had no item data");
        }
        JSONObject root = new JSONObject(script.group(1));
        JSONObject scope = root.optJSONObject("__DEFAULT_SCOPE__");
        if (scope == null) {
            throw new IllegalStateException("tiktok item data was empty");
        }
        JSONObject detail = scope.optJSONObject("webapp.video-detail");
        if (detail == null) {
            throw new IllegalStateException("tiktok returned no video detail");
        }
        JSONObject itemInfo = detail.optJSONObject("itemInfo");
        JSONObject item = itemInfo == null ? null : itemInfo.optJSONObject("itemStruct");
        if (item == null) {
            String reason = detail.optString("statusMsg", "");
            throw new IllegalStateException(reason.length() > 0 ? reason : "tiktok item unavailable");
        }

        VideoResult result = new VideoResult();
        result.site = name();
        result.title = item.optString("desc", "");
        JSONObject author = item.optJSONObject("author");
        result.author = author == null ? "" : author.optString("uniqueId", "");
        JSONObject video = item.optJSONObject("video");
        if (video == null) {
            throw new IllegalStateException("tiktok item had no video block");
        }
        result.durationSeconds = video.optInt("duration", 0);
        result.thumbnailUrl = video.optString("cover", "");

        JSONArray bitrates = video.optJSONArray("bitrateInfo");
        if (bitrates != null) {
            for (int i = 0; i < bitrates.length(); i++) {
                JSONObject entry = bitrates.optJSONObject(i);
                if (entry == null) {
                    continue;
                }
                JSONObject playAddr = entry.optJSONObject("PlayAddr");
                String candidate = firstUrl(playAddr);
                if (candidate.length() == 0) {
                    continue;
                }
                int bitrate = entry.optInt("Bitrate", 0);
                int width = playAddr == null ? 0 : playAddr.optInt("Width", 0);
                int height = playAddr == null ? 0 : playAddr.optInt("Height", 0);
                long size = playAddr == null ? 0L : playAddr.optLong("DataSize", 0L);
                String quality = height > 0 ? height + "p" : video.optString("ratio", "");
                SiteFormat format = new SiteFormat(candidate, "mp4", "video/mp4", SiteFormat.VIDEO,
                        width, height, size, bitrate / 1000, quality);
                format.withHeader("Referer", "https://www.tiktok.com/")
                        .withHeader("User-Agent", Http.DESKTOP_UA);
                result.formats.add(format);
            }
        }
        if (result.formats.isEmpty()) {
            String playAddr = video.optString("playAddr", "");
            if (playAddr.length() > 0) {
                SiteFormat format = new SiteFormat(playAddr, "mp4", "video/mp4", SiteFormat.VIDEO,
                        0, 0, 0L, 0, video.optString("ratio", ""));
                format.withHeader("Referer", "https://www.tiktok.com/")
                        .withHeader("User-Agent", Http.DESKTOP_UA);
                result.formats.add(format);
            }
        }
        result.logLine = "tiktok: " + result.formats.size() + " formats from page JSON"
                + (result.durationSeconds > 0 ? ", " + result.durationSeconds + "s" : "");
        return result;
    }

    private static String firstUrl(JSONObject playAddr) {
        if (playAddr == null) {
            return "";
        }
        JSONArray urls = playAddr.optJSONArray("UrlList");
        if (urls == null || urls.length() == 0) {
            return "";
        }
        return urls.optString(0, "");
    }
}
