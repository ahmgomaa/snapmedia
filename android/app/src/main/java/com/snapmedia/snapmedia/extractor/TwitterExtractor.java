package com.snapmedia.snapmedia.extractor;

import org.json.JSONArray;
import org.json.JSONObject;

import java.net.HttpURLConnection;
import java.net.URL;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * X / Twitter.
 *
 * Two public paths, cheapest first:
 * <ol>
 *   <li>{@code cdn.syndication.twimg.com/tweet-result}: no token and no signature. The {@code token}
 *   parameter is the one the site's own embed widget computes from the tweet id, which this class
 *   reproduces (base-36 of id/1e15*PI, zeros and the dot dropped).</li>
 *   <li>The guest-token GraphQL call the logged-out web app makes: activate a guest token against
 *   the public bearer, then ask for {@code TweetResultByRestId}. This is the path that still
 *   answers when the syndication endpoint refuses a tweet.</li>
 * </ol>
 *
 * Formats are the mp4 variants of {@code video_info}. Sizes are not in the response, so each
 * variant gets a HEAD request for its Content-Length. Verified live against public tweets
 * (Dec 2026).
 */
public class TwitterExtractor implements SiteExtractor {

    private static final Pattern ID = Pattern.compile("/(?:status|statuses)/(\\d{6,})");

    /** Public bearer the logged-out web app ships. Not a user credential. */
    private static final String BEARER = "AAAAAAAAAAAAAAAAAAAAANRILgAAAAAAnNwIzUejRCOuH5E6I8xnZz4puTs"
            + "%3D1Zv7ttfk8LF81IUq16cHjhLTvJu4FA33AGWWjCpTnA";

    /**
     * Query id of the TweetResultByRestId operation as served to logged-out browsers on
     * 2026-12-11. X rotates these with client releases; when it changes, the GraphQL call answers
     * 404 and this constant needs the new id (TweetDetail is not an alternative: it wants a user
     * session, a guest token gets 404 there).
     */
    private static final String QUERY_ID = "U8lc5aomF5krJzZ9vJ9wxg";

    private static final String FEATURES = "{"
            + "\"creator_subscriptions_tweet_preview_api_enabled\":true,"
            + "\"premium_content_api_read_enabled\":false,"
            + "\"communities_web_enable_tweet_community_results_fetch\":true,"
            + "\"c9s_tweet_anatomy_moderator_badge_enabled\":true,"
            + "\"responsive_web_grok_analyze_button_fetch_trends_enabled\":false,"
            + "\"responsive_web_grok_analyze_post_followups_enabled\":true,"
            + "\"rweb_cashtags_composer_attachment_enabled\":true,"
            + "\"responsive_web_jetfuel_frame\":true,"
            + "\"rweb_sports_post_context_enabled\":true,"
            + "\"x_elections_post_context_enabled\":true,"
            + "\"responsive_web_grok_share_attachment_enabled\":true,"
            + "\"responsive_web_grok_annotations_enabled\":true,"
            + "\"articles_preview_enabled\":true,"
            + "\"responsive_web_edit_tweet_api_enabled\":true,"
            + "\"rweb_conversational_replies_downvote_enabled\":false,"
            + "\"graphql_is_translatable_rweb_tweet_is_translatable_enabled\":true,"
            + "\"view_counts_everywhere_api_enabled\":true,"
            + "\"longform_notetweets_consumption_enabled\":true,"
            + "\"responsive_web_twitter_article_tweet_consumption_enabled\":true,"
            + "\"content_disclosure_indicator_enabled\":true,"
            + "\"content_disclosure_ai_generated_indicator_enabled\":true,"
            + "\"responsive_web_grok_show_grok_translated_post\":true,"
            + "\"responsive_web_grok_analysis_button_from_backend\":true,"
            + "\"post_ctas_fetch_enabled\":true,"
            + "\"rweb_cashtags_enabled\":true,"
            + "\"freedom_of_speech_not_reach_fetch_enabled\":true,"
            + "\"standardized_nudges_misinfo\":true,"
            + "\"tweet_with_visibility_results_prefer_gql_limited_actions_policy_enabled\":true,"
            + "\"longform_notetweets_rich_text_read_enabled\":true,"
            + "\"longform_notetweets_inline_media_enabled\":false,"
            + "\"profile_label_improvements_pcf_label_in_post_enabled\":true,"
            + "\"responsive_web_profile_redirect_enabled\":true,"
            + "\"rweb_tipjar_consumption_enabled\":false,"
            + "\"verified_phone_label_enabled\":false,"
            + "\"responsive_web_nested_quote_preview_enabled\":true,"
            + "\"responsive_web_grok_image_annotation_enabled\":true,"
            + "\"responsive_web_grok_imagine_annotation_enabled\":true,"
            + "\"responsive_web_made_on_x_label_enabled\":false,"
            + "\"responsive_web_grok_community_note_auto_translation_is_enabled\":true,"
            + "\"responsive_web_graphql_timeline_navigation_enabled\":true}";

    private static final String FIELD_TOGGLES = "{"
            + "\"withArticleRichContentState\":true,"
            + "\"withArticlePlainText\":false,"
            + "\"withArticleSummaryText\":true,"
            + "\"withArticleVoiceOver\":true,"
            + "\"withPayments\":false}";

    @Override
    public String name() {
        return "x";
    }

    @Override
    public boolean matches(String url) {
        if (url == null) {
            return false;
        }
        String host = hostOf(url);
        boolean hostOk = host.equals("x.com") || host.endsWith(".x.com")
                || host.equals("twitter.com") || host.endsWith(".twitter.com");
        return hostOk && ID.matcher(url).find();
    }

    @Override
    public VideoResult extract(String url) throws Exception {
        Matcher matcher = ID.matcher(url);
        if (!matcher.find()) {
            throw new IllegalStateException("no tweet id in that link");
        }
        String id = matcher.group(1);
        String syndicationError = null;
        try {
            VideoResult syndicated = viaSyndication(id);
            if (!syndicated.isEmpty()) {
                return syndicated;
            }
            syndicationError = "that tweet has no video";
        } catch (Exception e) {
            syndicationError = e.getMessage();
        }
        try {
            return viaGuestToken(id);
        } catch (Exception e) {
            String reason = e.getMessage() == null ? "" : e.getMessage();
            throw new IllegalStateException("x: " + (reason.length() > 0 ? reason : "no video found")
                    + (syndicationError == null ? "" : " (syndication: " + syndicationError + ")"));
        }
    }

    /** No token, no signature: the endpoint the site's embed widget calls. */
    private VideoResult viaSyndication(String id) throws Exception {
        Map<String, String> headers = new HashMap<>();
        headers.put("User-Agent", Http.DESKTOP_UA);
        String body = Http.get("https://cdn.syndication.twimg.com/tweet-result?id=" + id
                + "&token=" + syndicationToken(id) + "&lang=en", headers);
        JSONObject json = new JSONObject(body);

        VideoResult result = new VideoResult();
        result.site = name();
        result.title = json.optString("text", "");
        JSONObject user = json.optJSONObject("user");
        result.author = user == null ? "" : user.optString("screen_name", "");
        List<Variant> variants = new ArrayList<>();
        JSONArray media = json.optJSONArray("mediaDetails");
        if (media != null) {
            for (int i = 0; i < media.length(); i++) {
                JSONObject entry = media.optJSONObject(i);
                if (entry == null) {
                    continue;
                }
                addVariants(result, variants, entry.optJSONObject("video_info"));
                if (result.thumbnailUrl.length() == 0) {
                    result.thumbnailUrl = entry.optString("media_url_https", "");
                }
            }
        }
        buildFormats(result, variants);
        result.logLine = "x: " + result.formats.size() + " mp4 formats via the syndication endpoint";
        return result;
    }

    /**
     * The guest-token route: a throwaway guest token from the public bearer, then the same
     * TweetResultByRestId query the logged-out web app runs.
     */
    private VideoResult viaGuestToken(String id) throws Exception {
        Map<String, String> headers = new HashMap<>();
        headers.put("Authorization", "Bearer " + BEARER);
        headers.put("User-Agent", Http.DESKTOP_UA);
        headers.put("x-twitter-active-user", "yes");
        headers.put("x-twitter-client-language", "en");

        String guestToken = "";
        Exception last = null;
        for (String host : new String[]{"https://api.x.com", "https://api.twitter.com"}) {
            try {
                String guest = Http.post(host + "/1.1/guest/activate.json", "", headers);
                guestToken = new JSONObject(guest).optString("guest_token", "");
                if (guestToken.length() > 0) {
                    break;
                }
            } catch (Exception e) {
                last = e;
            }
        }
        if (guestToken.length() == 0) {
            throw new IllegalStateException(last != null && last.getMessage() != null
                    ? "x refused a guest token: " + last.getMessage() : "x refused a guest token");
        }

        Map<String, String> call = new HashMap<>(headers);
        call.put("x-guest-token", guestToken);
        call.put("x-twitter-auth-type", "OAuth2Guest");
        call.put("Referer", "https://x.com/");
        String variables = "{\"tweetId\":\"" + id + "\",\"withCommunity\":false,"
                + "\"includePromotedContent\":false,\"withVoice\":false,"
                + "\"withBirdwatchNotes\":true}";
        String url = "https://x.com/i/api/graphql/" + QUERY_ID + "/TweetResultByRestId"
                + "?variables=" + enc(variables)
                + "&features=" + enc(FEATURES)
                + "&fieldToggles=" + enc(FIELD_TOGGLES);
        JSONObject json = new JSONObject(Http.get(url, call));

        JSONObject tweet = findTweet(json);
        if (tweet == null) {
            throw new IllegalStateException("x returned no tweet");
        }
        VideoResult result = new VideoResult();
        result.site = name();
        JSONObject legacy = tweet.optJSONObject("legacy");
        if (legacy != null) {
            result.title = legacy.optString("full_text", "");
        }
        result.author = authorOf(tweet);

        List<Variant> variants = new ArrayList<>();
        JSONObject entities = legacy == null ? null : legacy.optJSONObject("extended_entities");
        JSONArray media = entities == null ? null : entities.optJSONArray("media");
        if (media != null) {
            for (int i = 0; i < media.length(); i++) {
                JSONObject entry = media.optJSONObject(i);
                if (entry == null) {
                    continue;
                }
                addVariants(result, variants, entry.optJSONObject("video_info"));
                if (result.thumbnailUrl.length() == 0) {
                    result.thumbnailUrl = entry.optString("media_url_https", "");
                }
            }
        }
        buildFormats(result, variants);
        if (result.formats.isEmpty()) {
            throw new IllegalStateException("that tweet has no video");
        }
        result.logLine = "x: " + result.formats.size() + " mp4 formats via the guest-token GraphQL call";
        return result;
    }

    /** Screen name from the user object, which the newer schema nests under core.screen_name. */
    private static String authorOf(JSONObject tweet) {
        JSONObject core = tweet.optJSONObject("core");
        JSONObject users = core == null ? null : core.optJSONObject("user_results");
        JSONObject user = users == null ? null : users.optJSONObject("result");
        if (user == null) {
            return "";
        }
        JSONObject userCore = user.optJSONObject("core");
        String name = userCore == null ? "" : userCore.optString("screen_name", "");
        if (name.length() == 0) {
            JSONObject legacy = user.optJSONObject("legacy");
            name = legacy == null ? "" : legacy.optString("screen_name", "");
        }
        return name;
    }

    /** data.tweetResult.result, unwrapped from TweetWithVisibilityResults when it is wrapped. */
    private static JSONObject findTweet(JSONObject root) {
        JSONObject data = root.optJSONObject("data");
        JSONObject tweetResult = data == null ? null : data.optJSONObject("tweetResult");
        JSONObject result = tweetResult == null ? null : tweetResult.optJSONObject("result");
        if (result == null) {
            return null;
        }
        if ("TweetWithVisibilityResults".equals(result.optString("__typename", ""))) {
            JSONObject inner = result.optJSONObject("tweet");
            if (inner != null) {
                return inner;
            }
        }
        return result;
    }

    /** Collects the mp4 rungs of one media entry; sizes are filled in once every rung is known. */
    private void addVariants(VideoResult result, List<Variant> out, JSONObject info) {
        if (info == null) {
            return;
        }
        result.durationSeconds = (int) (info.optLong("duration_millis", 0L) / 1000L);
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
            out.add(new Variant(link, mime, variant.optInt("bitrate", 0) / 1000));
        }
    }

    /** Highest bitrate first, with the size each variant reports to a HEAD request. */
    private void buildFormats(VideoResult result, List<Variant> variants) {
        variants.sort(new java.util.Comparator<Variant>() {
            @Override
            public int compare(Variant a, Variant b) {
                return Integer.compare(b.bitrateKbps, a.bitrateKbps);
            }
        });
        Map<String, String> headers = new HashMap<>();
        headers.put("User-Agent", Http.DESKTOP_UA);
        for (Variant variant : variants) {
            long size = probeSize(variant.url, headers);
            SiteFormat format = new SiteFormat(variant.url, "mp4", variant.mime, SiteFormat.VIDEO,
                    0, 0, size, variant.bitrateKbps,
                    variant.bitrateKbps > 0 ? variant.bitrateKbps + " kbps" : "video");
            format.withHeader("User-Agent", Http.DESKTOP_UA);
            result.formats.add(format);
        }
    }

    /** One mp4 variant before its size is known. */
    private static final class Variant {
        final String url;
        final String mime;
        final int bitrateKbps;

        Variant(String url, String mime, int bitrateKbps) {
            this.url = url;
            this.mime = mime;
            this.bitrateKbps = bitrateKbps;
        }
    }

    private static long probeSize(String url, Map<String, String> headers) {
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
                String length = conn.getHeaderField("Content-Length");
                if (length != null) {
                    try {
                        return Long.parseLong(length.trim());
                    } catch (NumberFormatException ignored) {
                        return 0L;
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

    /**
     * The token the embed widget builds: base-36 of (id / 1e15 * PI) with every '0' and the dot
     * removed.
     */
    private static String syndicationToken(String id) {
        // The embed widget builds the token as ((id / 1e15) * PI).toString(36) and then removes
        // every "0" and "." from it. Measured, not assumed: the endpoint answers 200 for any
        // token value, so this is about matching the documented shape, not about passing a check.
        try {
            double value = (Double.parseDouble(id) / 1e15) * Math.PI;
            String digits = "0123456789abcdefghijklmnopqrstuvwxyz";
            long whole = (long) Math.floor(value);
            StringBuilder sb = new StringBuilder();
            if (whole == 0) {
                sb.append('0');
            } else {
                StringBuilder reversed = new StringBuilder();
                long w = whole;
                while (w > 0) {
                    reversed.append(digits.charAt((int) (w % 36)));
                    w /= 36;
                }
                sb.append(reversed.reverse());
            }
            sb.append('.');
            double fraction = value - whole;
            for (int i = 0; i < 13 && fraction > 0; i++) {
                fraction *= 36;
                int digit = (int) fraction;
                sb.append(digits.charAt(digit));
                fraction -= digit;
            }
            return sb.toString().replace("0", "").replace(".", "");
        } catch (Exception e) {
            return "";
        }
    }

    private static String enc(String value) throws Exception {
        return java.net.URLEncoder.encode(value, "UTF-8");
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
