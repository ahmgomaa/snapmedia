package com.snapmedia.snapmedia.extractor.site.facebook;

import com.snapmedia.snapmedia.extractor.site.Fetcher;
import com.snapmedia.snapmedia.extractor.site.MediaFormat;
import com.snapmedia.snapmedia.extractor.site.MediaResult;
import com.snapmedia.snapmedia.extractor.site.Site;
import com.snapmedia.snapmedia.extractor.site.SiteFailure;

import java.io.IOException;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Facebook.
 *
 * There is no public api for a post's files, so this site reads two pages, and only one of them
 * produces anything to download:
 *
 * <ol>
 *   <li>The video page ({@code /watch/?v=<id>}, which lands on the page's own url) answers a
 *   desktop client with {@code og:} tags:
 *   the post text in {@code og:description}, a title in {@code og:title} and, on some posts, a
 *   thumbnail. It never carries a file url. A mobile user agent gets a 400 login wall instead, so
 *   the metadata request has to look like a desktop browser.</li>
 *   <li>The embed player ({@code /video/embed?video_id=<id>}) answers a desktop client with
 *   {@code hd_src} and {@code sd_src} in an inline JSON blob. Those two progressive mp4s are the
 *   only files Facebook hands out to a signed-out client, and they carry their own sound. A video
 *   that is gone or not public comes back from the same endpoint as an "unavailable" page, which
 *   is the only signal for that.</li>
 * </ol>
 *
 * The id is the key to both, and every url shape Facebook uses for a video ends at one: the page
 * path, the query, the reel path, and the short links (fb.watch, fb.me, /share/) which only carry
 * the id after their redirect. Reels resolve through the same embed player by id; the reel page
 * itself answers a desktop client with a 400.
 *
 * Sizes are not in either page and a HEAD request is not something the Fetcher can do, so a row
 * carries no size rather than a guessed one, and no bitrate rather than an invented one. For the
 * same reason the two rows are labelled HD and SD, which are Facebook's own names for them, and not
 * a resolution: neither page states a pixel size, and "720p" would be a number nobody measured.
 */
public final class FacebookSite implements Site {

    private static final String DESKTOP_UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
            + "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36";
    private static final String REFERER = "https://www.facebook.com/";

    /** Every url shape that carries a video id. */
    private static final Pattern[] VIDEO_ID = {
            Pattern.compile("/videos/(?:[^/?#]+/)?(\\d{6,})"),
            Pattern.compile("/reels?/(\\d{6,})"),
            Pattern.compile("/video\\.php\\?(?:[^#]*&)?id=(\\d{6,})"),
            Pattern.compile("[?&]v=(\\d{6,})"),
    };

    /** A photo post, which has no video id and is served from the page's own preview. */
    private static final Pattern PHOTO_PATH =
            Pattern.compile("/(?:photo|photos)(?:\\.php)?(?:[/?]|$)");

    /** Short links: the id arrives with the redirect, not with the link. */
    private static final Pattern SHARE_PATH = Pattern.compile("^/share/");

    private static final Pattern HD = Pattern.compile(
            "\"hd_src(?:_no_ratelimit)?\"\\s*:\\s*\"(https[^\"]+)\"");
    private static final Pattern NATIVE_HD = Pattern.compile(
            "\"browser_native_hd_url\"\\s*:\\s*\"(https[^\"]+)\"");
    private static final Pattern PLAYABLE = Pattern.compile(
            "\"playable_url(?:_quality_hd)?\"\\s*:\\s*\"(https[^\"]+)\"");
    private static final Pattern SD = Pattern.compile(
            "\"sd_src(?:_no_ratelimit)?\"\\s*:\\s*\"(https[^\"]+)\"");
    private static final Pattern NATIVE_SD = Pattern.compile(
            "\"browser_native_sd_url\"\\s*:\\s*\"(https[^\"]+)\"");

    private static final Pattern OG_TAG = Pattern.compile("<meta[^>]+>");
    private static final Pattern CONTENT = Pattern.compile(
            "content\\s*=\\s*[\"']([^\"']*)[\"']", Pattern.CASE_INSENSITIVE);

    @Override
    public String id() {
        return "facebook";
    }

    @Override
    public boolean matches(String url) {
        String host = hostOf(url);
        if (host.length() == 0) {
            return false;
        }
        boolean shortHost = host.equals("fb.watch") || host.equals("fb.me");
        boolean facebookHost = host.equals("facebook.com") || host.endsWith(".facebook.com");
        if (!shortHost && !facebookHost) {
            return false;
        }
        if (shortHost) {
            // The short host carries nothing but the code; the redirect decides what it is.
            return true;
        }
        // A profile page, a group or a story is not a post this site can read, so it is not claimed:
        // it falls through to the page scan instead of failing here.
        String path = pathOf(url);
        if (SHARE_PATH.matcher(path).find() || PHOTO_PATH.matcher(path).find()) {
            return true;
        }
        if (videoId(url).length() > 0) {
            return true;
        }
        return path.startsWith("/watch");
    }

    @Override
    public MediaResult resolve(String url, Fetcher fetcher) throws SiteFailure {
        Map<String, String> headers = headers();
        String link = withScheme(url);
        boolean shortLink = isShortLink(link);

        if (shortLink) {
            Fetcher.Response hop = fetch(link, headers, fetcher);
            String landed = hop.finalUrl.length() > 0 ? hop.finalUrl : link;
            if (landed.toLowerCase(Locale.US).contains("/login")) {
                // fb.watch sends an unknown code to its own login page; a real but private video
                // can land there too. Either way there is nothing public behind the link.
                throw new SiteFailure(SiteFailure.Cause.NOT_FOUND,
                        "That Facebook link does not open a public video. Open the video in "
                                + "Facebook and share it from the video itself.",
                        "short link landed on " + landed);
            }
            link = landed;
        }

        String videoId = videoId(link);
        boolean photo = PHOTO_PATH.matcher(pathOf(link)).find();

        if (videoId.length() == 0 && !photo) {
            throw new SiteFailure(SiteFailure.Cause.UNSUPPORTED_LINK,
                    "That Facebook link is not a video or a photo post.",
                    "no video id in " + link);
        }

        // The page is metadata only. It answers a desktop client; a mobile one gets a 400, and a
        // failed metadata request must not stop the embed below from producing the files.
        //
        // The watch url is the one that always answers: /videos/<id>/ is only served with the page's
        // own name in front of the id, and without it Facebook returns 404 for the same video.
        String pageUrl = videoId.length() > 0
                ? "https://www.facebook.com/watch/?v=" + videoId : link;
        String page = "";
        try {
            Fetcher.Response response = fetcher.get(pageUrl, headers);
            if (response.ok()) {
                page = response.body;
            }
        } catch (IOException ignored) {
            // No title and no thumbnail; the files do not come from this page.
        }

        String title = cleanTitle(og(page, "og:title"), og(page, "og:description"));
        String thumbnail = og(page, "og:image");

        if (videoId.length() == 0) {
            return photoResult(link, title, thumbnail, headers);
        }
        return videoResult(videoId, title, thumbnail, headers, fetcher);
    }

    /** The embed player is the only place a video's files are. */
    private MediaResult videoResult(String videoId, String title, String thumbnail,
                                    Map<String, String> headers, Fetcher fetcher)
            throws SiteFailure {
        String embedUrl = "https://www.facebook.com/video/embed?video_id=" + videoId;
        Fetcher.Response embed = fetch(embedUrl, headers, fetcher);
        List<Row> rows = urlsFrom(embed.body);
        if (rows.isEmpty()) {
            if (unavailable(embed.body)) {
                throw new SiteFailure(SiteFailure.Cause.NOT_FOUND,
                        "That Facebook video is not available. It was removed, or it is not public.",
                        "the embed player answered with its unavailable page");
            }
            throw new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                    "Facebook did not send a page this app can read. Try again in a moment.",
                    "no hd_src or sd_src in the embed player");
        }
        List<MediaFormat> formats = new ArrayList<>();
        for (Row row : rows) {
            formats.add(MediaFormat.video(row.url, "video/mp4", "mp4")
                    .label(row.label)
                    .headers(downloadHeaders())
                    .build());
        }
        return new MediaResult(id(), title, "", thumbnail, 0,
                "facebook: " + formats.size() + " progressive urls from the embed player, "
                        + "no sizes in the page", formats);
    }

    /** A photo post: the page's own preview is the file. */
    private MediaResult photoResult(String link, String title, String thumbnail,
                                    Map<String, String> headers) throws SiteFailure {
        if (thumbnail.length() == 0) {
            throw new SiteFailure(SiteFailure.Cause.NO_MEDIA,
                    "That Facebook post has no photo or video this app can download.",
                    "no og:image on " + link);
        }
        String container = extensionOf(thumbnail);
        List<MediaFormat> formats = new ArrayList<>();
        formats.add(MediaFormat.image(thumbnail, mimeFor(container), container)
                .label("image")
                .headers(downloadHeaders())
                .build());
        return new MediaResult(id(), title, "", thumbnail, 0,
                "facebook: 1 photo from the page", formats);
    }

    /** One progressive url found in the embed player, before it becomes a row. */
    private static final class Row {
        final String url;
        final String label;

        Row(String url, String label) {
            this.url = url;
            this.label = label;
        }
    }

    /** Highest quality first, each url once. */
    private static List<Row> urlsFrom(String html) {
        Map<String, Row> rows = new LinkedHashMap<>();
        addAll(rows, HD, html, "HD");
        addAll(rows, NATIVE_HD, html, "HD");
        addAll(rows, PLAYABLE, html, "video");
        addAll(rows, SD, html, "SD");
        addAll(rows, NATIVE_SD, html, "SD");
        return new ArrayList<>(rows.values());
    }

    private static void addAll(Map<String, Row> rows, Pattern pattern, String html, String label) {
        if (html == null || html.length() == 0) {
            return;
        }
        Matcher matcher = pattern.matcher(html);
        while (matcher.find()) {
            String url = unescape(matcher.group(1));
            if (url.length() > 0 && !rows.containsKey(url)) {
                rows.put(url, new Row(url, label));
            }
        }
    }

    private static boolean unavailable(String html) {
        String lower = html == null ? "" : html.toLowerCase(Locale.US);
        return lower.contains("video unavailable") || lower.contains("privacy settings");
    }

    /**
     * The og: tag's content, or "".
     *
     * Facebook writes the property before the content, but the order is not part of the format, so
     * the tag is matched first and its content attribute read out of it.
     */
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
                return unescape(content.group(1));
            }
        }
        return "";
    }

    /**
     * A title a person can read.
     *
     * The description is the post's own text, so it wins. The title is the page's headline -
     * "2.8M views - 1.3K reactions | How to share with just friends. | Facebook" - which is the
     * post text wrapped in numbers and the site name, so those parts are dropped.
     */
    static String cleanTitle(String ogTitle, String ogDescription) {
        if (ogDescription != null && ogDescription.trim().length() > 0) {
            return ogDescription.trim();
        }
        if (ogTitle == null) {
            return "";
        }
        StringBuilder out = new StringBuilder();
        for (String part : ogTitle.split("\\s*\\|\\s*")) {
            String piece = part.trim();
            if (piece.length() == 0 || piece.equalsIgnoreCase("Facebook") || isMetrics(piece)) {
                continue;
            }
            if (out.length() > 0) {
                out.append(" | ");
            }
            out.append(piece);
        }
        return out.toString();
    }

    /** "2.8M views - 1.3K reactions": a count, not something anyone wrote. */
    private static boolean isMetrics(String part) {
        if (part.length() == 0 || !Character.isDigit(part.charAt(0))) {
            return false;
        }
        String lower = part.toLowerCase(Locale.US);
        return lower.contains("view") || lower.contains("reaction") || lower.contains("like")
                || lower.contains("comment") || lower.contains("share");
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
        headers.put("Referer", REFERER);
        return headers;
    }

    private static Fetcher.Response fetch(String url, Map<String, String> headers, Fetcher fetcher)
            throws SiteFailure {
        try {
            Fetcher.Response response = fetcher.get(url, headers);
            if (response.status == 404 || response.status == 410) {
                throw new SiteFailure(SiteFailure.Cause.NOT_FOUND,
                        "That Facebook post does not exist any more.", "HTTP " + response.status);
            }
            if (!response.ok()) {
                throw new SiteFailure(SiteFailure.Cause.NETWORK,
                        "Facebook could not be reached. Try again in a moment.",
                        "HTTP " + response.status + " for " + url);
            }
            return response;
        } catch (IOException e) {
            throw new SiteFailure(SiteFailure.Cause.NETWORK,
                    "Facebook could not be reached. Check the connection and try again.",
                    e.toString(), e);
        }
    }

    private static boolean isShortLink(String url) {
        String host = hostOf(url);
        return host.equals("fb.watch") || host.equals("fb.me")
                || SHARE_PATH.matcher(pathOf(url)).find();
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
