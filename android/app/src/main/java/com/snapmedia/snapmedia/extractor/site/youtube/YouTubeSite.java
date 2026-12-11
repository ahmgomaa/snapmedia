package com.snapmedia.snapmedia.extractor.site.youtube;

import com.snapmedia.snapmedia.extractor.site.AudioPair;
import com.snapmedia.snapmedia.extractor.site.Fetcher;
import com.snapmedia.snapmedia.extractor.site.MediaFormat;
import com.snapmedia.snapmedia.extractor.site.MediaResult;
import com.snapmedia.snapmedia.extractor.site.Site;
import com.snapmedia.snapmedia.extractor.site.SiteFailure;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.IOException;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * YouTube, resolved through InnerTube.
 *
 * Two routes, in this order:
 *
 * 1. The Apple clients (visionOS, then iOS) answer with an HLS manifest. That manifest needs no
 *    proof-of-origin token and no JavaScript challenge, and the app's segment downloader already
 *    reads HLS, picks a variant by height and joins its separate audio rendition. So the ladder is
 *    read once and each resolution becomes one row.
 * 2. If no manifest comes back, the Android clients answer with file URLs. Their adaptive streams
 *    are video-only, so each one is paired with the best AAC stream in the same answer, which is
 *    the only pair MediaMuxer can join.
 *
 * What this site cannot do: a video YouTube wants a sign-in for stays unresolved, and that is said
 * as SIGN_IN_REQUIRED rather than as a failure of ours.
 */
public final class YouTubeSite implements Site {

    private static final java.util.regex.Pattern EXTINF =
            java.util.regex.Pattern.compile("#EXTINF:([0-9.]+)");

    private static final String PLAYER = "https://www.youtube.com/youtubei/v1/player";
    private static final String REFERER = "https://www.youtube.com/";

    private static final Pattern ID_PARAM = Pattern.compile("[?&]v=([A-Za-z0-9_-]{11})");
    private static final Pattern ID_PATH =
            Pattern.compile("/(?:shorts|embed|live|v|e)/([A-Za-z0-9_-]{11})");
    private static final Pattern ID_BARE = Pattern.compile("youtu\\.be/([A-Za-z0-9_-]{11})");

    /** One InnerTube client: what it calls itself and the headers it is expected to send. */
    private static final class Client {
        final String name;
        final String version;
        final String key;
        final String headerId;
        final String userAgent;
        final boolean hls;

        Client(String name, String version, String key, String headerId, String userAgent,
               boolean hls) {
            this.name = name;
            this.version = version;
            this.key = key;
            this.headerId = headerId;
            this.userAgent = userAgent;
            this.hls = hls;
        }

        JSONObject context() throws Exception {
            JSONObject client = new JSONObject();
            client.put("clientName", name);
            client.put("clientVersion", version);
            client.put("hl", "en");
            client.put("gl", "US");
            switch (name) {
                case "VISIONOS":
                    client.put("deviceMake", "Apple");
                    client.put("deviceModel", "RealityDevice17,1");
                    client.put("osName", "visionOS");
                    client.put("osVersion", "26.5.23O471");
                    break;
                case "IOS":
                    client.put("deviceMake", "Apple");
                    client.put("deviceModel", "iPhone16,2");
                    client.put("osName", "iPhone");
                    client.put("osVersion", "18.3.2.22D82");
                    break;
                case "ANDROID":
                    client.put("androidSdkVersion", 34);
                    client.put("osName", "Android");
                    client.put("osVersion", "14");
                    break;
                case "ANDROID_VR":
                    client.put("androidSdkVersion", 32);
                    client.put("osName", "Android");
                    client.put("osVersion", "12");
                    client.put("deviceMake", "Oculus");
                    client.put("deviceModel", "Quest 3");
                    break;
                default:
                    break;
            }
            if (userAgent != null) {
                client.put("userAgent", userAgent);
            }
            JSONObject context = new JSONObject();
            context.put("client", client);
            return context;
        }

        Map<String, String> headers() {
            Map<String, String> headers = new LinkedHashMap<>();
            headers.put("Content-Type", "application/json");
            headers.put("X-Youtube-Client-Name", headerId);
            headers.put("X-Youtube-Client-Version", version);
            headers.put("Origin", "https://www.youtube.com");
            headers.put("Referer", REFERER);
            if (userAgent != null) {
                headers.put("User-Agent", userAgent);
            }
            return headers;
        }
    }

    private static final String VISION_UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) "
            + "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15";
    private static final String IOS_UA =
            "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)";
    private static final String ANDROID_UA =
            "com.google.android.youtube/20.10.38 (Linux; U; Android 14) gzip";
    private static final String VR_UA = "com.google.android.apps.youtube.vr.oculus/1.62.27 "
            + "(Linux; U; Android 12; en_US; Quest 3 Build/SQ3A.220605.009.A1) gzip";

    private static final Client[] CLIENTS = new Client[]{
            new Client("VISIONOS", "1.02", ClientKeys.WEB, "101", VISION_UA, true),
            new Client("IOS", "20.10.4", ClientKeys.ANDROID, "5", IOS_UA, true),
            new Client("ANDROID", "20.10.38", ClientKeys.ANDROID, "3", ANDROID_UA, false),
            new Client("ANDROID_VR", "1.62.27", ClientKeys.ANDROID, "28", VR_UA, false),
    };

    @Override
    public String id() {
        return "youtube";
    }

    @Override
    public boolean matches(String url) {
        String host = hostOf(url);
        return host.equals("youtube.com") || host.endsWith(".youtube.com")
                || host.equals("youtu.be") || host.endsWith(".youtu.be");
    }

    @Override
    public MediaResult resolve(String url, Fetcher fetcher) throws SiteFailure {
        String id = videoId(url);
        if (id.length() == 0) {
            throw new SiteFailure(SiteFailure.Cause.UNSUPPORTED_LINK,
                    "That link has no YouTube video in it.");
        }
        List<String> tried = new ArrayList<>();
        SiteFailure lastFailure = null;
        for (Client client : CLIENTS) {
            try {
                JSONObject answer = player(client, id, fetcher);
                MediaResult result = client.hls
                        ? fromHls(client, answer, fetcher)
                        : fromFiles(client, answer);
                if (result != null && !result.isEmpty()) {
                    return new MediaResult(id(), result.title, result.author, result.thumbnailUrl,
                            result.durationSeconds,
                            "youtube: " + result.formats.size()
                                    + (client.hls ? " HLS renditions" : " formats")
                                    + " via client " + client.name + " " + client.version
                                    + (tried.isEmpty() ? "" : " [" + join(tried) + "]"),
                            result.formats);
                }
                tried.add(client.name + " no formats");
            } catch (SiteFailure failure) {
                // The cause of the last refusal is the answer: four clients refusing for the same
                // reason is a sign-in wall, not a site that changed under us.
                lastFailure = failure;
                tried.add(shortReason(client, failure));
            }
        }
        if (lastFailure != null) {
            throw new SiteFailure(lastFailure.cause, lastFailure.sentence,
                    lastFailure.detail + " [" + join(tried) + "]");
        }
        throw failureFor("", tried);
    }

    /** The player answer for one client, or a SiteFailure saying why there is none. */
    private JSONObject player(Client client, String id, Fetcher fetcher) throws SiteFailure {
        JSONObject body = new JSONObject();
        try {
            body.put("context", client.context());
            body.put("videoId", id);
            body.put("contentCheckOk", true);
            body.put("racyCheckOk", true);
        } catch (Exception e) {
            throw new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                    "YouTube could not be asked for that video.", e.toString(), e);
        }
        Fetcher.Response response;
        try {
            response = fetcher.post(PLAYER + "?key=" + client.key + "&prettyPrint=false",
                    body.toString(), client.headers());
        } catch (IOException e) {
            throw new SiteFailure(SiteFailure.Cause.NETWORK,
                    "YouTube could not be reached. Check the connection and try again.",
                    e.toString(), e);
        }
        JSONObject answer;
        try {
            answer = new JSONObject(response.body);
        } catch (Exception e) {
            throw new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                    "YouTube answered in a way this app does not understand.",
                    "HTTP " + response.status, e);
        }
        JSONObject status = answer.optJSONObject("playabilityStatus");
        String state = status == null ? "" : status.optString("status", "");
        if (!"OK".equals(state)) {
            String reason = status == null ? "" : status.optString("reason", state);
            throw failureFor(reason.length() == 0 ? state : reason, new ArrayList<String>());
        }
        return answer;
    }

    /** Rows from the HLS manifest: one per rendition, the height being what the downloader picks by. */
    private MediaResult fromHls(Client client, JSONObject answer, Fetcher fetcher)
            throws SiteFailure {
        JSONObject streaming = answer.optJSONObject("streamingData");
        String manifest = streaming == null ? "" : streaming.optString("hlsManifestUrl", "");
        if (manifest.length() == 0) {
            throw new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                    "YouTube did not offer a stream for that video.", client.name + ": no manifest");
        }
        // The manifest URL carries no suffix and the app tells an HLS task by one, so the master is
        // asked for at its own path with one appended. YouTube answers it as the same master.
        String masterUrl = manifest.endsWith(".m3u8") ? manifest : manifest + "/index.m3u8";
        Map<String, String> headers = headersFor(client);
        String playlist;
        try {
            Fetcher.Response response = fetcher.get(masterUrl, headers);
            playlist = response.body;
        } catch (IOException e) {
            throw new SiteFailure(SiteFailure.Cause.NETWORK,
                    "YouTube's stream list could not be fetched.", e.toString(), e);
        }
        List<HlsMaster.Variant> variants = HlsMaster.variants(playlist);
        if (variants.isEmpty()) {
            throw new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                    "YouTube's stream list was empty.", "no EXT-X-STREAM-INF in the master");
        }
        List<MediaFormat> formats = new ArrayList<>();
        for (HlsMaster.Variant variant : variants) {
            // The ladder states a bitrate and the media playlist states a duration, so the size of
            // the rung follows from the two. It is an estimate - the segments' own lengths are the
            // truth - so the row carries it as approximate rather than passing it off as measured.
            long estimate = estimateBytes(variant, headers, fetcher);
            formats.add(MediaFormat.video(masterUrl, "video/mp4", "mp4")
                    .size(variant.width, variant.height)
                    .bitrate(variant.bandwidthKbps)
                    .label(variant.label())
                    .approximateBytes(estimate)
                    .headers(headers)
                    .build());
        }
        return withDetails(answer, formats);
    }

    /**
     * How large one rendition is, from the numbers the playlist itself carries: the rung's bitrate
     * times the summed EXTINF durations of its segments. Zero when the playlist cannot be read or
     * says nothing usable, which leaves the row without a size rather than with an invented one.
     */
    private static long estimateBytes(HlsMaster.Variant variant, Map<String, String> headers,
                                      Fetcher fetcher) {
        if (variant.uri.length() == 0 || variant.bandwidthKbps <= 0) {
            return 0L;
        }
        try {
            Fetcher.Response response = fetcher.get(variant.uri, headers);
            if (!response.ok()) {
                return 0L;
            }
            double seconds = 0;
            Matcher durations = EXTINF.matcher(response.body);
            while (durations.find()) {
                try {
                    seconds += Double.parseDouble(durations.group(1));
                } catch (NumberFormatException ignored) {
                    // One unreadable duration does not spoil the rest of the sum.
                }
            }
            if (seconds <= 0) {
                return 0L;
            }
            return (long) (variant.bandwidthKbps * 1000L / 8.0 * seconds);
        } catch (IOException e) {
            return 0L;
        }
    }

    /** Rows from the file clients: muxed streams as they are, video-only ones paired with AAC. */
    private MediaResult fromFiles(Client client, JSONObject answer) throws SiteFailure {
        JSONObject streaming = answer.optJSONObject("streamingData");
        if (streaming == null) {
            throw new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                    "YouTube did not offer a stream for that video.", client.name + ": no streams");
        }
        Map<String, String> headers = headersFor(client);
        List<MediaFormat> formats = new ArrayList<>();
        MediaFormat.Builder bestAudio = null;
        String bestAudioUrl = "";
        String bestAudioMime = "";
        String bestAudioContainer = "";
        int bestAudioBitrate = -1;

        JSONArray[] arrays = new JSONArray[]{streaming.optJSONArray("formats"),
                streaming.optJSONArray("adaptiveFormats")};
        for (int pass = 0; pass < arrays.length; pass++) {
            JSONArray array = arrays[pass];
            if (array == null) {
                continue;
            }
            boolean adaptive = pass == 1;
            for (int i = 0; i < array.length(); i++) {
                JSONObject entry = array.optJSONObject(i);
                if (entry == null) {
                    continue;
                }
                String mime = entry.optString("mimeType", "");
                boolean audio = mime.startsWith("audio/");
                if (!audio && !mime.startsWith("video/")) {
                    continue;
                }
                String link = entry.optString("url", "");
                if (link.length() == 0) {
                    // A cipher we do not run a player script for: the row is not offered.
                    continue;
                }
                String container = mime.contains("mp4") ? "mp4"
                        : (mime.contains("webm") ? "webm" : "bin");
                int height = entry.optInt("height", 0);
                int width = entry.optInt("width", 0);
                int bitrate = entry.optInt("averageBitrate", entry.optInt("bitrate", 0)) / 1000;
                long size = entry.optLong("contentLength", 0L);
                String label = entry.optString("qualityLabel", "");
                if (label.length() == 0) {
                    label = audio ? "audio" : "video";
                }
                boolean videoOnly = adaptive && !audio
                        && !entry.has("audioQuality") && !entry.has("audioSampleRate");
                if (audio) {
                    if (isAac(mime, container) && bitrate > bestAudioBitrate) {
                        bestAudioBitrate = bitrate;
                        bestAudioUrl = link;
                        bestAudioMime = mime;
                        bestAudioContainer = container;
                    }
                    formats.add(MediaFormat.audio(link, mime, container)
                            .bitrate(bitrate)
                            .bytes(size)
                            .label(label)
                            .headers(headers)
                            .build());
                    continue;
                }
                MediaFormat.Builder row = MediaFormat.video(link, mime, container)
                        .size(width, height)
                        .bitrate(bitrate)
                        .bytes(size)
                        .label(videoOnly ? label + " (video only)" : label)
                        .headers(headers);
                if (videoOnly) {
                    row.videoOnly();
                }
                formats.add(row.build());
            }
        }

        // A link to a video must come back with a video row. An answer whose video streams are all
        // ciphered (so only the audio rungs have addresses) is not a usable answer: taking it would
        // hand the picker nothing but audio and the download nothing that works, which is exactly
        // what a picker full of "Audio only" rows is. Throwing lets the next client be asked.
        int videoRows = 0;
        for (MediaFormat format : formats) {
            if (format.kind == com.snapmedia.snapmedia.extractor.site.Kind.VIDEO) {
                videoRows++;
            }
        }
        if (videoRows == 0) {
            throw new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                    "YouTube did not offer a video stream for that video.",
                    client.name + ": " + formats.size() + " audio rows and no video");
        }

        if (bestAudioUrl.length() > 0) {
            AudioPair pair = new AudioPair(bestAudioUrl, bestAudioMime, bestAudioContainer, headers);
            List<MediaFormat> paired = new ArrayList<>();
            for (MediaFormat format : formats) {
                if (format.kind == com.snapmedia.snapmedia.extractor.site.Kind.VIDEO
                        && !format.hasAudio && isH264(format.mime, format.container)) {
                    paired.add(MediaFormat.video(format.url, format.mime, format.container)
                            .size(format.width, format.height)
                            .bitrate(format.bitrateKbps)
                            .bytes(format.sizeBytes)
                            .label(format.qualityLabel)
                            .headers(format.headers)
                            .videoOnly()
                            .pair(pair)
                            .build());
                } else {
                    paired.add(format);
                }
            }
            formats = paired;
        }
        return withDetails(answer, formats);
    }

    private MediaResult withDetails(JSONObject answer, List<MediaFormat> formats) {
        String title = "";
        String author = "";
        String thumbnail = "";
        int duration = 0;
        JSONObject details = answer.optJSONObject("videoDetails");
        if (details != null) {
            title = details.optString("title", "");
            author = details.optString("author", "");
            duration = details.optInt("lengthSeconds", 0);
            JSONObject thumbs = details.optJSONObject("thumbnail");
            JSONArray list = thumbs == null ? null : thumbs.optJSONArray("thumbnails");
            if (list != null && list.length() > 0) {
                thumbnail = list.optJSONObject(list.length() - 1).optString("url", "");
            }
        }
        return new MediaResult(id(), title, author, thumbnail, duration, "", formats);
    }

    private static Map<String, String> headersFor(Client client) {
        Map<String, String> headers = new HashMap<>();
        headers.put("User-Agent", client.userAgent == null ? VISION_UA : client.userAgent);
        headers.put("Referer", REFERER);
        return headers;
    }

    /** H.264 in an MP4: the only video MediaMuxer will copy. */
    private static boolean isH264(String mime, String container) {
        String m = mime == null ? "" : mime.toLowerCase(Locale.US);
        if (m.contains("avc") || m.contains("h264")) {
            return true;
        }
        if (m.contains("vp9") || m.contains("vp8") || m.contains("av01") || m.contains("av1")
                || m.contains("hevc") || m.contains("h265")) {
            return false;
        }
        return "mp4".equals(container);
    }

    /** AAC: the only audio MediaMuxer will copy. */
    private static boolean isAac(String mime, String container) {
        String m = mime == null ? "" : mime.toLowerCase(Locale.US);
        if (m.contains("mp4a") || m.contains("aac")) {
            return true;
        }
        if (m.contains("opus") || m.contains("vorbis") || m.contains("webm")) {
            return false;
        }
        return "m4a".equals(container) || "mp4".equals(container);
    }

    /** Turns YouTube's own refusal into a cause a person can act on. */
    private static SiteFailure failureFor(String reason, List<String> tried) {
        String text = reason == null ? "" : reason.toLowerCase(Locale.US);
        String detail = tried.isEmpty() ? reason : reason + " [" + join(tried) + "]";
        if (text.contains("sign in") || text.contains("sign-in") || text.contains("not a bot")) {
            return new SiteFailure(SiteFailure.Cause.SIGN_IN_REQUIRED,
                    "YouTube wants a sign-in for this video, which this app cannot do.", detail);
        }
        if (text.contains("private")) {
            return new SiteFailure(SiteFailure.Cause.PRIVATE,
                    "That YouTube video is private.", detail);
        }
        if (text.contains("unavailable") || text.contains("removed")
                || text.contains("does not exist")) {
            return new SiteFailure(SiteFailure.Cause.NOT_FOUND,
                    "That YouTube video is not available any more.", detail);
        }
        if (text.contains("country") || text.contains("region")) {
            return new SiteFailure(SiteFailure.Cause.REGION,
                    "YouTube does not allow that video in this country.", detail);
        }
        if (text.contains("reload") || text.contains("unplayable")) {
            return new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                    "YouTube refused every way this app knows to ask for that video.", detail);
        }
        return new SiteFailure(SiteFailure.Cause.SITE_CHANGED,
                "YouTube did not send a playable stream for that video.", detail);
    }

    /** A few words about one client's refusal, for the log line. The client names itself once. */
    private static String shortReason(Client client, SiteFailure failure) {
        String detail = failure.detail;
        if (detail == null || detail.length() == 0) {
            detail = failure.sentence;
        }
        String prefix = client.name + " ";
        if (detail.startsWith(prefix)) {
            detail = detail.substring(prefix.length());
        }
        return detail.length() > 40 ? detail.substring(0, 40) : detail;
    }

    private static String join(List<String> parts) {
        StringBuilder out = new StringBuilder();
        for (int i = 0; i < parts.size(); i++) {
            if (i > 0) {
                out.append("; ");
            }
            out.append(parts.get(i));
        }
        return out.toString();
    }

    static String videoId(String url) {
        if (url == null) {
            return "";
        }
        Matcher matcher = ID_PARAM.matcher(url);
        if (matcher.find()) {
            return matcher.group(1);
        }
        matcher = ID_BARE.matcher(url);
        if (matcher.find()) {
            return matcher.group(1);
        }
        matcher = ID_PATH.matcher(url);
        if (matcher.find()) {
            return matcher.group(1);
        }
        return "";
    }

    /** The host of a link, without scheme, port or path. */
    static String hostOf(String url) {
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
