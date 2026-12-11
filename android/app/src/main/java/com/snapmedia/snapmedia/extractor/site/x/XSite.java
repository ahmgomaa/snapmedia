package com.snapmedia.snapmedia.extractor.site.x;

import com.snapmedia.snapmedia.extractor.site.Fetcher;
import com.snapmedia.snapmedia.extractor.site.MediaFormat;
import com.snapmedia.snapmedia.extractor.site.MediaResult;
import com.snapmedia.snapmedia.extractor.site.Site;
import com.snapmedia.snapmedia.extractor.site.SiteFailure;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.IOException;
import java.io.UnsupportedEncodingException;
import java.net.URLEncoder;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * X, formerly Twitter.
 *
 * Two public paths, cheapest first:
 * <ol>
 *   <li>{@code cdn.syndication.twimg.com/tweet-result}: the endpoint the site's own embed widget
 *   calls. The {@code token} parameter is the one the widget computes from the post id, which this
 *   class reproduces (base 36 of id/1e15*PI with the zeros and the dot dropped).</li>
 *   <li>the guest-token GraphQL call the logged-out web app makes: a throwaway guest token against
 *   the public bearer, then {@code TweetResultByRestId}. This answers when the syndication endpoint
 *   refuses a post.</li>
 * </ol>
 *
 * Rows are the mp4 rungs of {@code video_info}, highest bitrate first. X does not say how large a
 * rung is, and asking would mean a second request per row, so size stays unknown here.
 */
public final class XSite implements Site {

    private static final String SYNDICATION = "https://cdn.syndication.twimg.com/tweet-result?id=";

    /** Public bearer the logged-out web app ships. Not a user credential. */
    private static final String BEARER = "AAAAAAAAAAAAAAAAAAAAANRILgAAAAAAnNwIzUejRCOuH5E6I8xnZz4puTs"
            + "%3D1Zv7ttfk8LF81IUq16cHjhLTvJu4FA33AGWWjCpTnA";

    /**
     * Query id of the TweetResultByRestId operation as served to logged-out browsers. X rotates
     * these with client releases; when it changes the call answers 404 and this needs the new id.
     * TweetDetail is not an alternative: it wants a user session, and a guest token gets 404 there.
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

    private static final String DESKTOP_UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
            + "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36";

    private static final Pattern ID = Pattern.compile("/(?:status|statuses)/(\\d{6,})");

    @Override
    public String id() {
        return "x";
    }

    @Override
    public boolean matches(String url) {
        String host = hostOf(url);
        boolean hostOk = host.equals("x.com") || host.endsWith(".x.com")
                || host.equals("twitter.com") || host.endsWith(".twitter.com");
        return hostOk && ID.matcher(url == null ? "" : url).find();
    }

    @Override
    public MediaResult resolve(String url, Fetcher fetcher) throws SiteFailure {
        Matcher matcher = ID.matcher(url == null ? "" : url);
        if (!matcher.find()) {
            throw new SiteFailure(SiteFailure.Cause.UNSUPPORTED_LINK,
                    "That link has no X post in it.");
        }
        String postId = matcher.group(1);

        String syndicationNote = "";
        boolean postExists = false;
        try {
            MediaResult syndicated = viaSyndication(postId, fetcher);
            if (!syndicated.isEmpty()) {
                return syndicated;
            }
            postExists = true;
            syndicationNote = "syndication: the post has no video";
        } catch (SiteFailure failure) {
            if (failure.cause == SiteFailure.Cause.NOT_FOUND) {
                // The endpoint says the post is not there; the GraphQL call can still answer for a
                // post the embed endpoint will not serve, so it is tried before this is believed.
                syndicationNote = "syndication: not found";
            } else if (failure.cause == SiteFailure.Cause.NETWORK) {
                throw failure;
            } else {
                syndicationNote = "syndication: " + failure.detail;
            }
        }

        MediaResult viaGraphQl;
        try {
            viaGraphQl = viaGuestToken(postId, fetcher, syndicationNote);
        } catch (SiteFailure failure) {
            if (postExists) {
                // The post is there and the embed endpoint already said it holds no video, so a
                // refusal from the second path is not the answer: there is nothing to download.
                throw new SiteFailure(SiteFailure.Cause.NO_MEDIA,
                        "That post has no video to download.", failure.detail);
            }
            throw failure;
        }
        if (viaGraphQl != null && !viaGraphQl.isEmpty()) {
            return viaGraphQl;
        }
        if (postExists) {
            throw new SiteFailure(SiteFailure.Cause.NO_MEDIA,
                    "That post has no video to download.", syndicationNote);
        }
        throw new SiteFailure(SiteFailure.Cause.NOT_FOUND,
                "That post does not exist, or it is not public.", syndicationNote);
    }

    /** No token, no signature: the endpoint the site's own embed widget calls. */
    private MediaResult viaSyndication(String postId, Fetcher fetcher) throws SiteFailure {
        Map<String, String> headers = new LinkedHashMap<>();
        headers.put("User-Agent", DESKTOP_UA);
        Fetcher.Response response = get(SYNDICATION + postId + "&token=" + syndicationToken(postId)
                + "&lang=en", headers, fetcher);
        if (response.status == 404) {
            throw new SiteFailure(SiteFailure.Cause.NOT_FOUND,
                    "That post does not exist, or it is not private.", "syndication 404");
        }
        if (!response.ok()) {
            throw new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                    "X did not answer in a way this app can read.",
                    "syndication HTTP " + response.status);
        }
        JSONObject json;
        try {
            json = new JSONObject(response.body);
        } catch (Exception e) {
            throw new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                    "X did not answer in a way this app can read.", "syndication is not JSON", e);
        }
        String text = json.optString("text", "");
        JSONObject user = json.optJSONObject("user");
        String author = user == null ? "" : user.optString("screen_name", "");
        String thumbnail = "";
        int duration = 0;
        List<Variant> variants = new ArrayList<>();
        JSONArray media = json.optJSONArray("mediaDetails");
        if (media != null) {
            for (int i = 0; i < media.length(); i++) {
                JSONObject entry = media.optJSONObject(i);
                if (entry == null) {
                    continue;
                }
                duration = addVariants(variants, entry.optJSONObject("video_info"), duration);
                if (thumbnail.length() == 0) {
                    thumbnail = entry.optString("media_url_https", "");
                }
            }
        }
        List<MediaFormat> formats = formatsOf(variants);
        return new MediaResult(id(), text, author, thumbnail, duration,
                "x: " + formats.size() + " mp4 formats via the syndication endpoint", formats);
    }

    /**
     * The guest-token route: a throwaway guest token against the public bearer, then the same
     * TweetResultByRestId query the logged-out web app runs.
     */
    private MediaResult viaGuestToken(String postId, Fetcher fetcher, String note)
            throws SiteFailure {
        Map<String, String> headers = new LinkedHashMap<>();
        headers.put("Authorization", "Bearer " + BEARER);
        headers.put("User-Agent", DESKTOP_UA);
        headers.put("x-twitter-active-user", "yes");
        headers.put("x-twitter-client-language", "en");

        String guestToken = "";
        String refusal = "";
        for (String host : new String[]{"https://api.x.com", "https://api.twitter.com"}) {
            try {
                Fetcher.Response response = fetcher.post(host + "/1.1/guest/activate.json", "",
                        headers);
                if (response.ok()) {
                    guestToken = new JSONObject(response.body).optString("guest_token", "");
                } else {
                    refusal = "guest token HTTP " + response.status;
                }
                if (guestToken.length() > 0) {
                    break;
                }
            } catch (IOException e) {
                refusal = e.toString();
            } catch (Exception e) {
                refusal = "guest token answer is not JSON";
            }
        }
        if (guestToken.length() == 0) {
            throw new SiteFailure(SiteFailure.Cause.SIGN_IN_REQUIRED,
                    "X will not show that post without an account, so this app cannot fetch it.",
                    refusal.length() > 0 ? refusal : "x refused a guest token");
        }

        Map<String, String> call = new LinkedHashMap<>(headers);
        call.put("x-guest-token", guestToken);
        call.put("x-twitter-auth-type", "OAuth2Guest");
        call.put("Referer", "https://x.com/");
        String variables = "{\"tweetId\":\"" + postId + "\",\"withCommunity\":false,"
                + "\"includePromotedContent\":false,\"withVoice\":false,"
                + "\"withBirdwatchNotes\":true}";
        String url = "https://x.com/i/api/graphql/" + QUERY_ID + "/TweetResultByRestId"
                + "?variables=" + encode(variables)
                + "&features=" + encode(FEATURES)
                + "&fieldToggles=" + encode(FIELD_TOGGLES);
        Fetcher.Response response = get(url, call, fetcher);
        if (response.status == 404) {
            throw new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                    "X did not answer in a way this app can read.",
                    "TweetResultByRestId 404 (query id rotated?)" + (note.length() == 0 ? ""
                            : " - " + note));
        }
        if (response.status == 401 || response.status == 403) {
            throw new SiteFailure(SiteFailure.Cause.SIGN_IN_REQUIRED,
                    "X will not show that post without an account, so this app cannot fetch it.",
                    "graphql HTTP " + response.status);
        }
        if (!response.ok()) {
            throw new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                    "X did not answer in a way this app can read.",
                    "graphql HTTP " + response.status);
        }
        JSONObject json;
        try {
            json = new JSONObject(response.body);
        } catch (Exception e) {
            throw new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                    "X did not answer in a way this app can read.", "graphql is not JSON", e);
        }
        JSONObject tweet = findPost(json);
        if (tweet == null) {
            return null;
        }
        JSONObject legacy = tweet.optJSONObject("legacy");
        String text = legacy == null ? "" : legacy.optString("full_text", "");
        String author = authorOf(tweet);
        JSONObject entities = legacy == null ? null : legacy.optJSONObject("extended_entities");
        JSONArray media = entities == null ? null : entities.optJSONArray("media");
        String thumbnail = "";
        int duration = 0;
        List<Variant> variants = new ArrayList<>();
        if (media != null) {
            for (int i = 0; i < media.length(); i++) {
                JSONObject entry = media.optJSONObject(i);
                if (entry == null) {
                    continue;
                }
                duration = addVariants(variants, entry.optJSONObject("video_info"), duration);
                if (thumbnail.length() == 0) {
                    thumbnail = entry.optString("media_url_https", "");
                }
            }
        }
        List<MediaFormat> formats = formatsOf(variants);
        return new MediaResult(id(), text, author, thumbnail, duration,
                "x: " + formats.size() + " mp4 formats via the guest-token GraphQL call", formats);
    }

    /** The post from the GraphQL answer, unwrapped from TweetWithVisibilityResults. */
    private static JSONObject findPost(JSONObject root) {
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

    /** Collects the mp4 rungs of one media entry and returns the duration seen so far. */
    private static int addVariants(List<Variant> out, JSONObject info, int durationSeconds) {
        if (info == null) {
            return durationSeconds;
        }
        int duration = (int) (info.optLong("duration_millis", 0L) / 1000L);
        JSONArray variants = info.optJSONArray("variants");
        if (variants == null) {
            return duration;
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
        return duration;
    }

    /** Highest bitrate first, which is the order the picker shows. */
    private static List<MediaFormat> formatsOf(List<Variant> variants) {
        Collections.sort(variants, new Comparator<Variant>() {
            @Override
            public int compare(Variant a, Variant b) {
                return Integer.compare(b.bitrateKbps, a.bitrateKbps);
            }
        });
        List<MediaFormat> formats = new ArrayList<>();
        for (Variant variant : variants) {
            formats.add(MediaFormat.video(variant.url, variant.mime, "mp4")
                    .bitrate(variant.bitrateKbps)
                    .label(variant.bitrateKbps > 0 ? variant.bitrateKbps + " kbps" : "video")
                    .header("User-Agent", DESKTOP_UA)
                    .build());
        }
        return formats;
    }

    /** One mp4 rung before it becomes a row. */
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

    private static Fetcher.Response get(String url, Map<String, String> headers, Fetcher fetcher)
            throws SiteFailure {
        try {
            return fetcher.get(url, headers);
        } catch (IOException e) {
            throw new SiteFailure(SiteFailure.Cause.NETWORK,
                    "X could not be reached. Check the connection and try again.", e.toString(), e);
        }
    }

    /**
     * The token the embed widget builds: base 36 of (id / 1e15 * PI) with every zero and the dot
     * removed. The endpoint answers for any token, so this is about matching the widget's shape.
     */
    static String syndicationToken(String postId) {
        try {
            double value = (Double.parseDouble(postId) / 1e15) * Math.PI;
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

    private static String encode(String value) {
        try {
            return URLEncoder.encode(value, "UTF-8");
        } catch (UnsupportedEncodingException e) {
            return value;
        }
    }

    private static String hostOf(String url) {
        if (url == null) {
            return "";
        }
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
