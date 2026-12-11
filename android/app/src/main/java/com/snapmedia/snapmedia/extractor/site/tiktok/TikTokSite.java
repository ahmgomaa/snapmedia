package com.snapmedia.snapmedia.extractor.site.tiktok;

import com.snapmedia.snapmedia.extractor.site.Fetcher;
import com.snapmedia.snapmedia.extractor.site.MediaFormat;
import com.snapmedia.snapmedia.extractor.site.MediaResult;
import com.snapmedia.snapmedia.extractor.site.Site;
import com.snapmedia.snapmedia.extractor.site.SiteFailure;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.IOException;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * TikTok.
 *
 * The public page carries the whole post as JSON in
 * {@code <script id="__UNIVERSAL_DATA_FOR_REHYDRATION__">}: the bitrate ladder, the size of every
 * rung, the duration and the music track all come from the site itself, with no signature and no
 * token.
 *
 * A share from the app is a vt./vm./t. short link. The Fetcher follows its redirects and says where
 * they ended, so the landing page is used when it is the post; when TikTok answers with its home
 * page instead, the post id cannot be recovered from it and that is reported as such.
 *
 * The CDN URLs in the JSON are signed for the page request; next to each one TikTok lists an
 * {@code /aweme/v1/play/} redirector that re-signs on the fly, so that is what a row carries.
 */
public final class TikTokSite implements Site {

    private static final String REFERER = "https://www.tiktok.com/";
    private static final String DESKTOP_UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
            + "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36";

    private static final Pattern ID = Pattern.compile("/(?:video|photo)/(\\d{6,})");
    private static final Pattern SCRIPT = Pattern.compile(
            "<script[^>]+id=\"__UNIVERSAL_DATA_FOR_REHYDRATION__\"[^>]*>(.*?)</script>",
            Pattern.DOTALL);
    private static final Pattern CANONICAL = Pattern.compile(
            "(?:canonical|og:url)\"[^>]*?(?:content|href)=\"(https://www\\.tiktok\\.com/[^\"]+"
                    + "/(?:video|photo)/\\d+)");

    @Override
    public String id() {
        return "tiktok";
    }

    @Override
    public boolean matches(String url) {
        String host = hostOf(url);
        if (!(host.equals("tiktok.com") || host.endsWith(".tiktok.com"))) {
            return false;
        }
        String lower = url.toLowerCase(Locale.US);
        return ID.matcher(lower).find() || lower.contains("/t/")
                || host.startsWith("vt.") || host.startsWith("vm.");
    }

    @Override
    public MediaResult resolve(String url, Fetcher fetcher) throws SiteFailure {
        Map<String, String> headers = new LinkedHashMap<>();
        headers.put("User-Agent", DESKTOP_UA);
        headers.put("Accept-Language", "en-US,en;q=0.9");
        headers.put("Referer", REFERER);

        String link = withScheme(url);
        Fetcher.Response response = fetch(link, headers, fetcher);
        String landed = response.finalUrl;
        boolean landedOnPost = ID.matcher(landed.toLowerCase(Locale.US)).find();
        if (landedOnPost) {
            link = landed;
        } else if (!landed.equals(link)) {
            // TikTok answered with a hop that carries no post id. Its home page does this for links
            // it will not resolve for this client, and nothing in that page names the post.
            throw new SiteFailure(SiteFailure.Cause.NOT_FOUND,
                    "TikTok would not open that short link, so there is no video to download. Open "
                            + "the video in TikTok and share it from the video screen, or paste the "
                            + "full tiktok.com link.",
                    "landed on " + landed);
        }

        JSONObject item = itemFrom(response.body);
        if (item == null) {
            Matcher canonical = CANONICAL.matcher(response.body);
            if (canonical.find() && !canonical.group(1).equals(link)) {
                Fetcher.Response again = fetch(canonical.group(1), headers, fetcher);
                item = itemFrom(again.body);
            }
        }
        if (item == null) {
            throw new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                    "TikTok did not send a page this app can read. Try again in a moment.",
                    "no itemStruct in the rehydration blob");
        }
        return result(item, headers);
    }

    private MediaResult result(JSONObject item, Map<String, String> headers) throws SiteFailure {
        String title = item.optString("desc", "");
        JSONObject author = item.optJSONObject("author");
        String authorName = author == null ? "" : author.optString("uniqueId", "");
        JSONObject video = item.optJSONObject("video");
        String thumbnail = "";
        int duration = 0;
        List<MediaFormat> formats = new ArrayList<>();
        if (video != null) {
            long seconds = longOf(video.opt("duration"));
            duration = (int) (seconds > 86400L ? seconds / 1000L : seconds);
            thumbnail = firstNonEmpty(video.optString("cover", ""),
                    video.optString("originCover", ""));
            addVideo(formats, video, headers);
        }
        addPhotos(formats, item.optJSONObject("imagePost"), headers);
        addMusic(formats, item.optJSONObject("music"), headers);
        if (formats.isEmpty()) {
            throw new SiteFailure(SiteFailure.Cause.NO_MEDIA,
                    "TikTok listed no downloadable file for this post.");
        }
        int videos = 0;
        for (MediaFormat format : formats) {
            if (format.kind == com.snapmedia.snapmedia.extractor.site.Kind.VIDEO) {
                videos++;
            }
        }
        return new MediaResult(id(), title, authorName, thumbnail, duration,
                "tiktok: " + videos + " video formats from page JSON", formats);
    }

    private void addVideo(List<MediaFormat> formats, JSONObject video,
                          Map<String, String> headers) {
        Set<String> seen = new HashSet<>();
        JSONArray bitrates = video.optJSONArray("bitrateInfo");
        if (bitrates != null) {
            for (int i = 0; i < bitrates.length(); i++) {
                JSONObject entry = bitrates.optJSONObject(i);
                JSONObject play = entry == null ? null : entry.optJSONObject("PlayAddr");
                String link = playUrl(play);
                if (link.length() == 0 || !seen.add(link)) {
                    continue;
                }
                int width = play.optInt("Width", 0);
                int height = play.optInt("Height", 0);
                int bitrate = entry.optInt("Bitrate", 0) / 1000;
                long size = longOf(play.opt("DataSize"));
                int shortSide = Math.min(width, height);
                formats.add(MediaFormat.video(link, "video/mp4", "mp4")
                        .size(width, height)
                        .bytes(size)
                        .bitrate(bitrate)
                        .label(shortSide > 0 ? shortSide + "p" : "video")
                        .headers(headers)
                        .build());
            }
        }
        if (formats.isEmpty()) {
            String fallback = firstNonEmpty(video.optString("downloadAddr", ""),
                    video.optString("playAddr", ""));
            if (fallback.length() > 0) {
                formats.add(MediaFormat.video(fallback, "video/mp4", "mp4")
                        .size(video.optInt("width", 0), video.optInt("height", 0))
                        .label(video.optString("ratio", "video"))
                        .headers(headers)
                        .build());
            }
        }
    }

    private void addPhotos(List<MediaFormat> formats, JSONObject imagePost,
                           Map<String, String> headers) {
        if (imagePost == null) {
            return;
        }
        JSONArray images = imagePost.optJSONArray("images");
        if (images == null) {
            return;
        }
        Set<String> seen = new HashSet<>();
        for (int i = 0; i < images.length(); i++) {
            JSONObject image = images.optJSONObject(i);
            JSONObject urls = image == null ? null : image.optJSONObject("imageURL");
            String link = firstUrl(urls);
            if (link.length() == 0 || !seen.add(link)) {
                continue;
            }
            int width = image.optInt("imageWidth", 0);
            int height = image.optInt("imageHeight", 0);
            formats.add(MediaFormat.image(link, "image/jpeg", "jpg")
                    .size(width, height)
                    .label(width > 0 && height > 0 ? "image " + width + "x" + height
                            : "image " + (i + 1))
                    .headers(headers)
                    .build());
        }
    }

    private void addMusic(List<MediaFormat> formats, JSONObject music,
                          Map<String, String> headers) {
        String playUrl = music == null ? "" : music.optString("playUrl", "");
        if (playUrl.length() == 0) {
            return;
        }
        String title = music.optString("title", "");
        formats.add(MediaFormat.audio(playUrl, "audio/mpeg", "mp3")
                .label(title.length() > 0 ? "audio - " + title : "audio")
                .headers(headers)
                .build());
    }

    /** The JSON item, or null when the page carries none. */
    private static JSONObject itemFrom(String html) throws SiteFailure {
        Matcher script = SCRIPT.matcher(html == null ? "" : html);
        if (!script.find()) {
            return null;
        }
        JSONObject root;
        try {
            root = new JSONObject(script.group(1));
        } catch (Exception e) {
            throw new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                    "TikTok did not send a page this app can read.",
                    "rehydration blob is not JSON", e);
        }
        JSONObject scope = root.optJSONObject("__DEFAULT_SCOPE__");
        JSONObject detail = scope == null ? null : scope.optJSONObject("webapp.video-detail");
        if (detail == null) {
            return null;
        }
        JSONObject info = detail.optJSONObject("itemInfo");
        JSONObject item = info == null ? null : info.optJSONObject("itemStruct");
        if (item == null) {
            throw causeOf(detail.optString("statusMsg", ""));
        }
        return item;
    }

    /** TikTok's statusMsg is written for developers, so it becomes a cause and a sentence. */
    private static SiteFailure causeOf(String statusMessage) {
        String text = statusMessage == null ? "" : statusMessage.toLowerCase(Locale.US);
        if (text.contains("private")) {
            return new SiteFailure(SiteFailure.Cause.PRIVATE, "That TikTok post is private.",
                    statusMessage);
        }
        if (text.contains("not available") || text.contains("removed")
                || text.contains("couldn't find") || text.contains("could not find")) {
            return new SiteFailure(SiteFailure.Cause.NOT_FOUND,
                    "That TikTok post is not available any more.", statusMessage);
        }
        if (text.contains("age") || text.contains("sign in") || text.contains("log in")) {
            return new SiteFailure(SiteFailure.Cause.SIGN_IN_REQUIRED,
                    "That TikTok post needs an account to watch, so this app cannot fetch it.",
                    statusMessage);
        }
        return new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                "TikTok did not send a page this app can read. Try again in a moment.",
                statusMessage);
    }

    private static Fetcher.Response fetch(String url, Map<String, String> headers, Fetcher fetcher)
            throws SiteFailure {
        try {
            Fetcher.Response response = fetcher.get(url, headers);
            if (response.status == 404) {
                throw new SiteFailure(SiteFailure.Cause.NOT_FOUND,
                        "That TikTok post does not exist.", "HTTP 404");
            }
            if (!response.ok()) {
                throw new SiteFailure(SiteFailure.Cause.NETWORK,
                        "TikTok could not be reached. Try again in a moment.",
                        "HTTP " + response.status);
            }
            return response;
        } catch (IOException e) {
            throw new SiteFailure(SiteFailure.Cause.NETWORK,
                    "TikTok could not be reached. Check the connection and try again.",
                    e.toString(), e);
        }
    }

    private static String playUrl(JSONObject play) {
        if (play == null) {
            return "";
        }
        JSONArray urls = play.optJSONArray("UrlList");
        if (urls != null) {
            for (int i = 0; i < urls.length(); i++) {
                String candidate = urls.optString(i, "");
                if (candidate.contains("/aweme/v1/play/")) {
                    return candidate;
                }
            }
        }
        String single = play.optString("Url", "");
        return single.length() > 0 ? single : firstUrl(play.optJSONObject("urlList"));
    }

    private static String firstUrl(JSONObject urls) {
        if (urls == null) {
            return "";
        }
        for (String key : new String[]{"Uri", "url", "Url", "urlList"}) {
            String value = urls.optString(key, "");
            if (value.length() > 0) {
                return value;
            }
        }
        return "";
    }

    private static String firstNonEmpty(String first, String second) {
        return first != null && first.length() > 0 ? first : (second == null ? "" : second);
    }

    private static long longOf(Object value) {
        if (value instanceof Number) {
            return ((Number) value).longValue();
        }
        if (value instanceof String) {
            try {
                return Long.parseLong(((String) value).trim());
            } catch (NumberFormatException ignored) {
                return 0L;
            }
        }
        return 0L;
    }

    private static String withScheme(String url) {
        String trimmed = url == null ? "" : url.trim();
        if (trimmed.startsWith("http://") || trimmed.startsWith("https://")) {
            return trimmed;
        }
        return "https://" + trimmed;
    }

    private static String hostOf(String url) {
        if (url == null) {
            return "";
        }
        String rest = url;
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
