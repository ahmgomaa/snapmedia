package com.snapmedia.snapmedia.extractor;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.HashMap;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * X / Twitter. Two paths, cheapest first: the public syndication endpoint (no auth), then the
 * guest-token GraphQL TweetDetail call. Formats come from video_info.variants as mp4 bitrates.
 */
public class TwitterExtractor implements SiteExtractor {

    private static final Pattern ID = Pattern.compile("/status(?:es)?/(\\d{6,})");
    private static final String BEARER = "AAAAAAAAAAAAAAAAAAAAANRILgAAAAAAnNwIzUejRCOuH5E6I8xnZz4puTs"
            + "%3D1Zv7ttfk8LF81IUq16cHjhLTvJu4FA33AGWWjCpTnA";
    private static final String TWEET_DETAIL = "https://x.com/i/api/graphql/"
            + "xd_EMdYvB9hfZsZ6Idri0w/TweetDetail";

    @Override
    public String name() {
        return "x";
    }

    @Override
    public boolean matches(String url) {
        if (url == null) {
            return false;
        }
        String lower = url.toLowerCase();
        boolean host = lower.contains("twitter.com") || lower.contains("x.com");
        return host && ID.matcher(lower).find();
    }

    @Override
    public VideoResult extract(String url) throws Exception {
        Matcher matcher = ID.matcher(url);
        if (!matcher.find()) {
            throw new IllegalStateException("no tweet id in that link");
        }
        String id = matcher.group(1);
        try {
            VideoResult syndicated = viaSyndication(id);
            if (!syndicated.isEmpty()) {
                return syndicated;
            }
        } catch (Exception ignored) {
            // Fall through to the authenticated path.
        }
        return viaGraphQl(id);
    }

    private VideoResult viaSyndication(String id) throws Exception {
        String token = syndicationToken(id);
        Map<String, String> headers = new HashMap<>();
        headers.put("User-Agent", Http.DESKTOP_UA);
        String body = Http.get("https://cdn.syndication.twimg.com/tweet-result?id=" + id
                + "&token=" + token, headers);
        JSONObject json = new JSONObject(body);
        VideoResult result = new VideoResult();
        result.site = name();
        result.title = json.optString("text", "");
        JSONObject user = json.optJSONObject("user");
        result.author = user == null ? "" : user.optString("screen_name", "");
        JSONArray media = json.optJSONArray("mediaDetails");
        if (media == null) {
            throw new IllegalStateException("that tweet has no media");
        }
        for (int i = 0; i < media.length(); i++) {
            JSONObject entry = media.optJSONObject(i);
            JSONObject info = entry == null ? null : entry.optJSONObject("video_info");
            addVariants(result, info);
            if (result.thumbnailUrl.length() == 0 && entry != null) {
                result.thumbnailUrl = entry.optString("media_url_https", "");
            }
        }
        result.logLine = "x: " + result.formats.size() + " formats via syndication";
        return result;
    }

    private VideoResult viaGraphQl(String id) throws Exception {
        Map<String, String> headers = new HashMap<>();
        headers.put("Authorization", "Bearer " + BEARER);
        headers.put("User-Agent", Http.DESKTOP_UA);
        String guest = Http.post("https://api.twitter.com/1.1/guest/activate.json", "", headers);
        String guestToken = new JSONObject(guest).optString("guest_token", "");
        if (guestToken.length() == 0) {
            throw new IllegalStateException("x refused a guest token");
        }
        headers.put("x-guest-token", guestToken);
        String variables = "{\"tweetId\":\"" + id + "\",\"withCommunity\":false,"
                + "\"includePromotedContent\":false,\"withVoice\":false}";
        String features = "{\"creator_subscriptions_tweet_preview_api_enabled\":true,"
                + "\"tweetypie_unmention_optimization_enabled\":true,"
                + "\"responsive_web_edit_tweet_api_enabled\":true,"
                + "\"graphql_is_translatable_rweb_tweet_is_translatable_enabled\":true,"
                + "\"view_counts_everywhere_api_enabled\":true,"
                + "\"longform_notetweets_consumption_enabled\":true,"
                + "\"responsive_web_twitter_article_tweet_consumption_enabled\":false,"
                + "\"tweet_awards_web_tipping_enabled\":false,"
                + "\"freedom_of_speech_not_reach_fetch_enabled\":true,"
                + "\"standardized_nudges_misinfo\":true,"
                + "\"tweet_with_visibility_results_prefer_gql_limited_actions_policy_enabled\":true,"
                + "\"longform_notetweets_rich_text_read_enabled\":true,"
                + "\"longform_notetweets_inline_media_enabled\":true,"
                + "\"responsive_web_graphql_timeline_navigation_enabled\":true,"
                + "\"responsive_web_media_download_video_enabled\":false}";
        String fieldToggles = "{\"withArticleRichContentState\":false}";
        String url = TWEET_DETAIL + "?variables=" + enc(variables) + "&features=" + enc(features)
                + "&fieldToggles=" + enc(fieldToggles);
        String body = Http.get(url, headers);

        VideoResult result = new VideoResult();
        result.site = name();
        JSONObject json = new JSONObject(body);
        JSONArray instructions = json.optJSONObject("data") == null ? null
                : json.optJSONObject("data").optJSONObject("tweet")
                == null ? null : json.optJSONObject("data").optJSONObject("tweet")
                .optJSONObject("result") == null ? null : null;
        JSONObject tweet = findTweet(json);
        if (tweet == null) {
            throw new IllegalStateException("x returned no tweet");
        }
        JSONObject legacy = tweet.optJSONObject("legacy");
        if (legacy != null) {
            result.title = legacy.optString("full_text", "");
        }
        JSONObject entities = legacy == null ? null : legacy.optJSONObject("extended_entities");
        JSONArray media = entities == null ? null : entities.optJSONArray("media");
        if (media != null) {
            for (int i = 0; i < media.length(); i++) {
                JSONObject entry = media.optJSONObject(i);
                addVariants(result, entry == null ? null : entry.optJSONObject("video_info"));
            }
        }
        result.logLine = "x: " + result.formats.size() + " formats via guest-token GraphQL";
        if (result.formats.isEmpty()) {
            throw new IllegalStateException("that tweet has no video");
        }
        return result;
    }

    private static JSONObject findTweet(JSONObject root) {
        JSONObject data = root.optJSONObject("data");
        if (data == null) {
            return null;
        }
        JSONObject tweet = data.optJSONObject("tweet");
        if (tweet != null) {
            JSONObject result = tweet.optJSONObject("result");
            if (result != null) {
                return result;
            }
        }
        JSONObject threaded = data.optJSONObject("threaded_conversation_with_injections_v2");
        if (threaded == null) {
            return null;
        }
        JSONArray instructions = threaded.optJSONArray("instructions");
        if (instructions == null) {
            return null;
        }
        for (int i = 0; i < instructions.length(); i++) {
            JSONObject instruction = instructions.optJSONObject(i);
            JSONArray entries = instruction == null ? null : instruction.optJSONArray("entries");
            if (entries == null) {
                continue;
            }
            for (int j = 0; j < entries.length(); j++) {
                JSONObject content = entries.optJSONObject(j);
                JSONObject itemContent = content == null ? null
                        : content.optJSONObject("content") == null ? null
                        : content.optJSONObject("content").optJSONObject("itemContent");
                JSONObject tweetResults = itemContent == null ? null
                        : itemContent.optJSONObject("tweet_results");
                JSONObject result = tweetResults == null ? null : tweetResults.optJSONObject("result");
                if (result != null) {
                    return result;
                }
            }
        }
        return null;
    }

    private void addVariants(VideoResult result, JSONObject info) {
        if (info == null) {
            return;
        }
        result.durationSeconds = info.optInt("duration_millis", 0) / 1000;
        JSONArray variants = info.optJSONArray("variants");
        if (variants == null) {
            return;
        }
        for (int i = 0; i < variants.length(); i++) {
            JSONObject variant = variants.optJSONObject(i);
            if (variant == null) {
                continue;
            }
            String mime = variant.optString("content_type", "");
            String link = variant.optString("url", "");
            if (!mime.startsWith("video/mp4") || link.length() == 0) {
                continue;
            }
            int bitrate = variant.optInt("bitrate", 0) / 1000;
            SiteFormat format = new SiteFormat(link, "mp4", mime, SiteFormat.VIDEO, 0, 0, 0L,
                    bitrate, bitrate > 0 ? bitrate + " kbps" : "video");
            format.withHeader("User-Agent", Http.DESKTOP_UA);
            result.formats.add(format);
        }
        java.util.Collections.sort(result.formats, new java.util.Comparator<SiteFormat>() {
            @Override
            public int compare(SiteFormat a, SiteFormat b) {
                return Integer.compare(b.bitrateKbps, a.bitrateKbps);
            }
        });
    }

    private static String syndicationToken(String id) {
        try {
            double value = Double.parseDouble(id) / 1e15;
            String token = Double.toString(value * Math.PI).replace(".", "");
            StringBuilder sb = new StringBuilder();
            for (char c : token.toCharArray()) {
                if (c != '0') {
                    sb.append(c);
                }
            }
            return sb.toString();
        } catch (Exception e) {
            return "a";
        }
    }

    private static String enc(String value) throws Exception {
        return java.net.URLEncoder.encode(value, "UTF-8");
    }
}
