package com.snapmedia.snapmedia.extractor;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.HashMap;
import java.util.HashSet;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * TikTok.
 *
 * The public page ships the whole item as JSON in
 * {@code <script id="__UNIVERSAL_DATA_FOR_REHYDRATION__">}, so the bitrate ladder, the byte size of
 * every rung, the duration and the music track all come from the site itself. This path needs no
 * signature and no token.
 *
 * The CDN urls in that JSON are signed for the page request; fetched from another client they
 * answer 403. Next to each of them TikTok lists an {@code /aweme/v1/play/} redirector that
 * re-signs the url on the fly and serves the file, so that is the url a format carries. It needs
 * the Referer header, which every format keeps.
 *
 * Photo posts carry images instead of a video; those become image formats, and the music track is
 * offered as audio for both kinds of post.
 */
public class TikTokExtractor implements SiteExtractor {

    private static final Pattern ID = Pattern.compile("/(?:video|photo)/(\\d{6,})");
    private static final Pattern SHORT = Pattern.compile(
            "^(?:https?://)?(?:vt|vm)\\.tiktok\\.com/[A-Za-z0-9]+"
                    + "|^(?:https?://)?(?:www\\.)?tiktok\\.com/t/[A-Za-z0-9]+");
    private static final Pattern SCRIPT = Pattern.compile(
            "<script[^>]+id=\"__UNIVERSAL_DATA_FOR_REHYDRATION__\"[^>]*>(.*?)</script>",
            Pattern.DOTALL);
    private static final Pattern CANONICAL = Pattern.compile(
            "(?:canonical|og:url)\"[^>]*?(?:content|href)=\"(https://www\\.tiktok\\.com/[^\"]+"
                    + "/(?:video|photo)/\\d+)");

    private static final String REFERER = "https://www.tiktok.com/";

    @Override
    public String name() {
        return "tiktok";
    }

    @Override
    public boolean matches(String url) {
        if (url == null) {
            return false;
        }
        String lower = url.toLowerCase(Locale.US);
        if (!hostIsTikTok(lower)) {
            return false;
        }
        return ID.matcher(lower).find() || SHORT.matcher(lower).find();
    }

    @Override
    public VideoResult extract(String url) throws Exception {
        Map<String, String> headers = new HashMap<>();
        headers.put("User-Agent", Http.DESKTOP_UA);
        headers.put("Accept-Language", "en-US,en;q=0.9");
        headers.put("Referer", REFERER);

        String html = Http.get(withScheme(url), headers);
        JSONObject item = itemFrom(html);
        if (item == null) {
            // Short links (vt./vm./t/) land on the real page, but a locale or consent hop can
            // leave us on a shell page: follow the canonical link once and try again.
            Matcher canonical = CANONICAL.matcher(html);
            if (canonical.find() && !canonical.group(1).equals(url)) {
                html = Http.get(canonical.group(1), headers);
                item = itemFrom(html);
            }
        }
        if (item == null) {
            throw new IllegalStateException("tiktok page had no item data");
        }

        VideoResult result = new VideoResult();
        result.site = name();
        result.title = item.optString("desc", "");
        JSONObject author = item.optJSONObject("author");
        result.author = author == null ? "" : author.optString("uniqueId", "");

        JSONObject video = item.optJSONObject("video");
        if (video != null) {
            // Current pages report the duration in seconds; only an absurd value is milliseconds.
            long duration = longOf(video.opt("duration"));
            result.durationSeconds = (int) (duration > 86400L ? duration / 1000L : duration);
            result.thumbnailUrl = firstNonEmpty(video.optString("cover", ""),
                    video.optString("originCover", ""));
            addVideoFormats(result, video);
        }
        addPhotoFormats(result, item.optJSONObject("imagePost"));
        addMusicFormat(result, item.optJSONObject("music"));

        if (result.formats.isEmpty()) {
            throw new IllegalStateException("tiktok item had nothing downloadable");
        }
        result.formats.sort(new java.util.Comparator<SiteFormat>() {
            @Override
            public int compare(SiteFormat a, SiteFormat b) {
                int kindA = a.kind == SiteFormat.VIDEO ? 0 : a.kind == SiteFormat.IMAGE ? 1 : 2;
                int kindB = b.kind == SiteFormat.VIDEO ? 0 : b.kind == SiteFormat.IMAGE ? 1 : 2;
                if (kindA != kindB) {
                    return Integer.compare(kindA, kindB);
                }
                int sideA = Math.min(a.width, a.height);
                int sideB = Math.min(b.width, b.height);
                if (sideA != sideB) {
                    return Integer.compare(sideB, sideA);
                }
                if (a.bitrateKbps != b.bitrateKbps) {
                    return Integer.compare(b.bitrateKbps, a.bitrateKbps);
                }
                return Long.compare(b.sizeBytes, a.sizeBytes);
            }
        });

        int videos = 0;
        int images = 0;
        for (SiteFormat format : result.formats) {
            if (format.kind == SiteFormat.VIDEO) {
                videos++;
            } else if (format.kind == SiteFormat.IMAGE) {
                images++;
            }
        }
        StringBuilder log = new StringBuilder("tiktok: ");
        if (videos > 0) {
            log.append(videos).append(" video formats from page JSON");
        }
        if (images > 0) {
            log.append(videos > 0 ? " + " : "").append(images).append(" images");
        }
        if (result.durationSeconds > 0) {
            log.append(", ").append(result.durationSeconds).append('s');
        }
        result.logLine = log.toString();
        return result;
    }

    /** The itemStruct out of the page JSON, or null when this page does not carry one. */
    private static JSONObject itemFrom(String html) throws Exception {
        Matcher script = SCRIPT.matcher(html);
        if (!script.find()) {
            return null;
        }
        JSONObject root = new JSONObject(script.group(1));
        JSONObject scope = root.optJSONObject("__DEFAULT_SCOPE__");
        if (scope == null) {
            return null;
        }
        JSONObject detail = scope.optJSONObject("webapp.video-detail");
        if (detail == null) {
            return null;
        }
        JSONObject info = detail.optJSONObject("itemInfo");
        JSONObject item = info == null ? null : info.optJSONObject("itemStruct");
        if (item == null) {
            String reason = detail.optString("statusMsg", "");
            if (reason.length() > 0) {
                throw new IllegalStateException(reason);
            }
        }
        return item;
    }

    private void addVideoFormats(VideoResult result, JSONObject video) {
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
                int bitrate = entry.optInt("Bitrate", 0);
                // DataSize is a JSON string on the web page and a number elsewhere.
                long size = longOf(play.opt("DataSize"));
                int shortSide = Math.min(width, height);
                SiteFormat format = new SiteFormat(link, "mp4", "video/mp4", SiteFormat.VIDEO,
                        width, height, size, bitrate / 1000,
                        shortSide > 0 ? shortSide + "p" : "video");
                format.withHeader("User-Agent", Http.DESKTOP_UA).withHeader("Referer", REFERER);
                result.formats.add(format);
            }
        }
        if (result.formats.isEmpty()) {
            String fallback = firstNonEmpty(video.optString("downloadAddr", ""),
                    video.optString("playAddr", ""));
            if (fallback.length() > 0) {
                SiteFormat format = new SiteFormat(fallback, "mp4", "video/mp4", SiteFormat.VIDEO,
                        video.optInt("width", 0), video.optInt("height", 0), 0L, 0,
                        video.optString("ratio", "video"));
                format.withHeader("User-Agent", Http.DESKTOP_UA).withHeader("Referer", REFERER);
                result.formats.add(format);
            }
        }
    }

    /**
     * A photo post is a list of stills, not a video: every one of them is emitted as
     * {@link SiteFormat#IMAGE} and its quality label says "image", so nothing downstream can
     * mistake it for something that plays.
     *
     * The kind still has to survive the trip to Flutter. {@code ExtractorBridge} currently maps
     * every format that is not audio to "video", and {@code ExtractorFormat.fromMap} only reads
     * "audio", so an image reaches the picker as a video. The two lines that fix it are in files
     * this branch does not own; they are written out in the pull request body.
     */
    private void addPhotoFormats(VideoResult result, JSONObject imagePost) {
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
            int imageWidth = image.optInt("imageWidth", 0);
            int imageHeight = image.optInt("imageHeight", 0);
            SiteFormat format = new SiteFormat(link, "jpg", "image/jpeg", SiteFormat.IMAGE,
                    imageWidth, imageHeight, 0L, 0,
                    imageWidth > 0 && imageHeight > 0
                            ? "image " + imageWidth + "x" + imageHeight
                            : "image " + (i + 1));
            format.withHeader("User-Agent", Http.DESKTOP_UA).withHeader("Referer", REFERER);
            result.formats.add(format);
        }
    }

    private void addMusicFormat(VideoResult result, JSONObject music) {
        String playUrl = music == null ? "" : music.optString("playUrl", "");
        if (playUrl.length() == 0) {
            return;
        }
        String title = music.optString("title", "");
        SiteFormat format = new SiteFormat(playUrl, "mp3", "audio/mpeg", SiteFormat.AUDIO, 0, 0,
                probeSize(playUrl), 0, title.length() > 0 ? "audio - " + title : "audio");
        format.withHeader("User-Agent", Http.DESKTOP_UA).withHeader("Referer", REFERER);
        result.formats.add(format);
    }

    /**
     * The playable url for one rung: the /aweme/v1/play/ redirector when TikTok lists it, because
     * the direct CDN url answers 403 outside the page request that minted it.
     */
    private static String playUrl(JSONObject play) {
        if (play == null) {
            return "";
        }
        JSONArray urls = play.optJSONArray("UrlList");
        if (urls == null || urls.length() == 0) {
            return "";
        }
        String first = "";
        for (int i = 0; i < urls.length(); i++) {
            String link = urls.optString(i, "");
            if (link.length() == 0) {
                continue;
            }
            if (first.length() == 0) {
                first = link;
            }
            if (link.contains("/aweme/v1/play/")) {
                return link;
            }
        }
        return first;
    }

    private static String firstUrl(JSONObject urls) {
        if (urls == null) {
            return "";
        }
        JSONArray list = urls.optJSONArray("urlList");
        if (list == null || list.length() == 0) {
            return "";
        }
        return list.optString(0, "");
    }

    /** The music url carries no size, so ask the CDN for its Content-Length. */
    private static long probeSize(String url) {
        java.net.HttpURLConnection conn = null;
        try {
            conn = (java.net.HttpURLConnection) new java.net.URL(url).openConnection();
            conn.setConnectTimeout(10000);
            conn.setReadTimeout(10000);
            conn.setInstanceFollowRedirects(true);
            conn.setRequestMethod("HEAD");
            conn.setRequestProperty("User-Agent", Http.DESKTOP_UA);
            conn.setRequestProperty("Referer", REFERER);
            int code = conn.getResponseCode();
            if (code >= 200 && code < 400) {
                String length = conn.getHeaderField("Content-Length");
                if (length != null) {
                    return Long.parseLong(length.trim());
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

    private static String firstNonEmpty(String a, String b) {
        return a != null && a.length() > 0 ? a : (b == null ? "" : b);
    }

    /** The link tab lets a user type without a scheme; Http needs one. */
    private static String withScheme(String url) {
        return url.contains("://") ? url : "https://" + url;
    }

    private static boolean hostIsTikTok(String lowerUrl) {
        String host = hostOf(lowerUrl);
        return host.equals("tiktok.com") || host.endsWith(".tiktok.com");
    }

    /** Host of a link that may arrive from the share sheet without a scheme. */
    static String hostOf(String url) {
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
