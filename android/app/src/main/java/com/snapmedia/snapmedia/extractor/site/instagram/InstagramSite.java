package com.snapmedia.snapmedia.extractor.site.instagram;

import com.snapmedia.snapmedia.extractor.site.Fetcher;
import com.snapmedia.snapmedia.extractor.site.MediaFormat;
import com.snapmedia.snapmedia.extractor.site.MediaResult;
import com.snapmedia.snapmedia.extractor.site.Site;
import com.snapmedia.snapmedia.extractor.site.SiteFailure;

import org.json.JSONObject;

import java.io.IOException;
import java.net.URLEncoder;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Instagram.
 *
 * Instagram serves a post's page to a signed-out client as an application shell: the html carries
 * the page's scripts and nothing else, with no {@code og:} tags and no media in it. Measured on
 * 2026-12-11 from a datacenter address, a real shortcode and a made-up one come back as the same
 * document. The shell is not proof that the post does not exist, so it is never read as one.
 *
 * Two things are asked for instead, in this order:
 *
 * <ol>
 *   <li>The post page itself. On a mobile network it can still carry {@code og:video} or
 *   {@code og:image}, and when it does the file url is right there. This route cannot be proven
 *   from a datacenter address, so it is tried and never assumed.</li>
 *   <li>{@code /api/v1/oembed/}: it answers without an account even when the page is a shell, and
 *   it carries the caption, the author, the thumbnail and the media id. It carries no file url.
 *   A 404 there is the one trustworthy "this post does not exist".</li>
 * </ol>
 *
 * So a post whose file cannot be reached is reported as SIGN_IN_REQUIRED - which is what Instagram
 * is doing, not a failure of ours - rather than resolved to the thumbnail. A thumbnail offered as
 * a download is a lie about what the person asked for.
 */
public final class InstagramSite implements Site {

    private static final String DESKTOP_UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
            + "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36";
    private static final String OEMBED = "https://www.instagram.com/api/v1/oembed/?url=";

    /** /p/<code>, /reel/<code>, /reels/<code>, /tv/<code>, and the same under a username. */
    private static final Pattern SHORTCODE =
            Pattern.compile("/(?:p|reel|reels|tv)/([A-Za-z0-9_-]{5,})");
    /** A story has no permalink and no public file. */
    private static final Pattern STORY = Pattern.compile("/stories/[^/?#]+/\\d+");

    private static final Pattern OG_TAG = Pattern.compile("<meta[^>]+>");
    private static final Pattern CONTENT = Pattern.compile(
            "content\\s*=\\s*[\"']([^\"']*)[\"']", Pattern.CASE_INSENSITIVE);
    private static final Pattern JSON_VIDEO = Pattern.compile(
            "\"video_url\"\\s*:\\s*\"(https[^\"]+)\"");

    @Override
    public String id() {
        return "instagram";
    }

    @Override
    public boolean matches(String url) {
        String host = hostOf(url);
        boolean instagramHost = host.equals("instagram.com") || host.endsWith(".instagram.com")
                || host.equals("instagr.am") || host.endsWith(".instagr.am");
        if (!instagramHost) {
            return false;
        }
        return SHORTCODE.matcher(pathOf(url)).find() || STORY.matcher(pathOf(url)).find();
    }

    @Override
    public MediaResult resolve(String url, Fetcher fetcher) throws SiteFailure {
        Map<String, String> headers = headers();
        String link = withScheme(url);
        String path = pathOf(link);

        Matcher shortcode = SHORTCODE.matcher(path);
        if (!shortcode.find()) {
            if (STORY.matcher(path).find()) {
                throw new SiteFailure(SiteFailure.Cause.SIGN_IN_REQUIRED,
                        "Instagram only shows a story to a signed-in account, so this app cannot "
                                + "download it.",
                        "story link " + link);
            }
            throw new SiteFailure(SiteFailure.Cause.UNSUPPORTED_LINK,
                    "That Instagram link is not a post or a reel.", "no shortcode in " + link);
        }
        String canonical = "https://www.instagram.com/p/" + shortcode.group(1) + "/";

        // The page, which is the only route that could carry the file itself.
        String page = "";
        try {
            Fetcher.Response response = fetcher.get(canonical, headers);
            if (response.ok()) {
                page = response.body;
            }
        } catch (IOException ignored) {
            // oembed below is asked either way; the page is the bonus, not the requirement.
        }
        String videoUrl = videoUrl(page);
        String imageUrl = og(page, "og:image");
        String ogType = og(page, "og:type").toLowerCase(Locale.US);

        // oembed: the caption, the author and the thumbnail, and the one real "does not exist".
        JSONObject oembed = null;
        boolean missing = false;
        try {
            Fetcher.Response response = fetcher.get(OEMBED + encode(canonical), headers);
            if (response.status == 404) {
                missing = true;
            } else if (response.ok()) {
                try {
                    oembed = new JSONObject(response.body);
                } catch (Exception e) {
                    throw new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                            "Instagram did not send a page this app can read. Try again in a moment.",
                            "oembed is not JSON", e);
                }
            }
        } catch (IOException ignored) {
            // Without oembed the page alone can still answer.
        }

        List<MediaFormat> formats = new ArrayList<>();
        if (videoUrl.length() > 0) {
            formats.add(MediaFormat.video(videoUrl, "video/mp4", "mp4")
                    .size(intOf(og(page, "og:video:width")), intOf(og(page, "og:video:height")))
                    .label(labelFor(intOf(og(page, "og:video:width")),
                            intOf(og(page, "og:video:height"))))
                    .headers(downloadHeaders())
                    .build());
        } else if (imageUrl.length() > 0 && !ogType.contains("video")) {
            // Only when the page does not say the post is a video: on a video post og:image is the
            // poster, and a poster is not what the person asked for.
            formats.add(MediaFormat.image(imageUrl, mimeFor(extensionOf(imageUrl)),
                            extensionOf(imageUrl))
                    .size(intOf(og(page, "og:image:width")), intOf(og(page, "og:image:height")))
                    .label("image")
                    .headers(downloadHeaders())
                    .build());
        }

        if (formats.isEmpty()) {
            if (missing) {
                throw new SiteFailure(SiteFailure.Cause.NOT_FOUND,
                        "That Instagram post does not exist, or it is not public.",
                        "oembed answered 404 for " + canonical);
            }
            if (oembed != null) {
                throw new SiteFailure(SiteFailure.Cause.SIGN_IN_REQUIRED,
                        "Instagram only shows this post's file to a signed-in account, so this app "
                                + "cannot download it.",
                        "the page is a signed-out shell and oembed carries no file url");
            }
            throw new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                    "Instagram did not send a page this app can read. Try again in a moment.",
                    "no media on the page and no oembed answer");
        }

        String title = oembed == null ? "" : oembed.optString("title", "");
        String author = oembed == null ? "" : oembed.optString("author_name", "");
        String thumbnail = oembed == null ? "" : oembed.optString("thumbnail_url", "");
        if (thumbnail.length() == 0) {
            thumbnail = imageUrl;
        }
        String logLine = videoUrl.length() > 0
                ? "instagram: 1 video url from the page"
                : "instagram: 1 image from the page";
        return new MediaResult(id(), title, author, thumbnail, 0, logLine, formats);
    }

    /** The video url the page offers, if it offers one at all. */
    static String videoUrl(String html) {
        for (String property : new String[]{"og:video", "og:video:url", "og:video:secure_url"}) {
            String value = og(html, property);
            if (value.startsWith("http") && !value.contains("/embed/")) {
                return value;
            }
        }
        Matcher json = JSON_VIDEO.matcher(html == null ? "" : html);
        if (json.find()) {
            return json.group(1).replace("\\/", "/");
        }
        return "";
    }

    /** The og: tag's content, or "". */
    static String og(String html, String property) {
        if (html == null || html.length() == 0) {
            return "";
        }
        Matcher tag = OG_TAG.matcher(html);
        String quoted = Pattern.quote(property);
        while (tag.find()) {
            String one = tag.group();
            if (!one.matches("(?is).*(?:property|name)\\s*=\\s*[\"']" + quoted + "[\"'].*")) {
                continue;
            }
            Matcher content = CONTENT.matcher(one);
            if (content.find()) {
                return content.group(1).replace("&amp;", "&");
            }
        }
        return "";
    }

    /** The short side names the resolution, the way every picker in the app reads it. */
    private static String labelFor(int width, int height) {
        int shortSide = width > 0 && height > 0 ? Math.min(width, height) : Math.max(width, height);
        return shortSide > 0 ? shortSide + "p" : "video";
    }

    private static Map<String, String> headers() {
        Map<String, String> headers = new LinkedHashMap<>();
        headers.put("User-Agent", DESKTOP_UA);
        headers.put("Accept-Language", "en-US,en;q=0.9");
        return headers;
    }

    private static Map<String, String> downloadHeaders() {
        Map<String, String> headers = new LinkedHashMap<>();
        headers.put("User-Agent", DESKTOP_UA);
        return headers;
    }

    private static int intOf(String value) {
        if (value == null || value.length() == 0) {
            return 0;
        }
        try {
            return Integer.parseInt(value.trim());
        } catch (NumberFormatException ignored) {
            return 0;
        }
    }

    private static String encode(String value) {
        try {
            return URLEncoder.encode(value, "UTF-8");
        } catch (Exception e) {
            return value;
        }
    }

    private static String mimeFor(String container) {
        if ("png".equals(container)) {
            return "image/png";
        }
        if ("webp".equals(container)) {
            return "image/webp";
        }
        return "image/jpeg";
    }

    private static String extensionOf(String url) {
        String path = url;
        int cut = path.indexOf('?');
        if (cut >= 0) {
            path = path.substring(0, cut);
        }
        int slash = path.lastIndexOf('/');
        int dot = path.lastIndexOf('.');
        if (dot < 0 || dot < slash) {
            return "jpg";
        }
        String extension = path.substring(dot + 1).toLowerCase(Locale.US);
        return extension.length() >= 2 && extension.length() <= 5 ? extension : "jpg";
    }

    private static String withScheme(String url) {
        String trimmed = url == null ? "" : url.trim();
        if (trimmed.startsWith("http://") || trimmed.startsWith("https://")) {
            return trimmed;
        }
        return "https://" + trimmed;
    }

    private static String pathOf(String url) {
        String rest = url == null ? "" : url.trim();
        int scheme = rest.indexOf("://");
        if (scheme >= 0) {
            rest = rest.substring(scheme + 3);
        }
        int slash = rest.indexOf('/');
        return slash >= 0 ? rest.substring(slash) : "/";
    }

    private static String hostOf(String url) {
        String rest = url == null ? "" : url.trim();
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
