package com.snapmedia.snapmedia.extractor;

import com.snapmedia.snapmedia.extractor.youtube.HlsMaster;
import com.snapmedia.snapmedia.extractor.youtube.YouTubePoTokens;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * YouTube through InnerTube.
 *
 * The player endpoint is asked once per client, in a ladder. The Android, iOS and Android-VR
 * clients answer without any proof-of-origin token and hand back media URLs that already carry
 * the signature, which is what the app uses. If all three refuse, a token is minted by the hidden
 * WebView ({@code extractor.youtube.PoTokenWebView}) and the web clients are tried with it.
 *
 * Each attempt is recorded and the log line names the client that answered, because which client
 * works is the only thing that changes about this endpoint over time.
 */
public class YouTubeExtractor implements SiteExtractor {

    private static final Pattern ID_PARAM = Pattern.compile("[?&]v=([A-Za-z0-9_-]{11})");
    private static final Pattern ID_SHORTS = Pattern.compile("/(?:shorts|embed|live|v)/([A-Za-z0-9_-]{11})");
    private static final Pattern ID_BARE = Pattern.compile("youtu\\.be/([A-Za-z0-9_-]{11})");
    private static final Pattern N_PARAM = Pattern.compile("[?&]n=([^&]+)");

    private static final String PLAYER = "https://www.youtube.com/youtubei/v1/player";

    /** One InnerTube client: what it calls itself, and the headers it is expected to send. */
    private static final class Client {
        final String name;
        final String version;
        final String key;
        final String headerId;
        final String userAgent;
        final boolean web;

        Client(String name, String version, String key, String headerId, String userAgent, boolean web) {
            this.name = name;
            this.version = version;
            this.key = key;
            this.headerId = headerId;
            this.userAgent = userAgent;
            this.web = web;
        }

        JSONObject context(String visitorData) throws Exception {
            JSONObject client = new JSONObject();
            client.put("clientName", name);
            client.put("clientVersion", version);
            client.put("hl", "en");
            client.put("gl", "US");
            if (visitorData != null && visitorData.length() > 0) {
                client.put("visitorData", visitorData);
            }
            switch (name) {
                case "ANDROID":
                    client.put("androidSdkVersion", 34);
                    client.put("osName", "Android");
                    client.put("osVersion", "14");
                    break;
                case "IOS":
                    client.put("deviceModel", "iPhone16,2");
                    client.put("osName", "iPhone");
                    client.put("osVersion", "18.3.1.22D72");
                    break;
                case "ANDROID_VR":
                    client.put("androidSdkVersion", 32);
                    client.put("osName", "Android");
                    client.put("osVersion", "12");
                    client.put("deviceMake", "Oculus");
                    client.put("deviceModel", "Quest 3");
                    break;
                case "VISIONOS":
                    client.put("deviceMake", "Apple");
                    client.put("deviceModel", "RealityDevice17,1");
                    client.put("osName", "visionOS");
                    client.put("osVersion", "26.5.23O471");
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

        Map<String, String> headers(String visitorData) {
            Map<String, String> headers = new HashMap<>();
            headers.put("Content-Type", "application/json");
            headers.put("X-Youtube-Client-Name", headerId);
            headers.put("X-Youtube-Client-Version", version);
            headers.put("Origin", "https://www.youtube.com");
            headers.put("User-Agent", userAgent == null ? Http.DESKTOP_UA : userAgent);
            if (visitorData != null && visitorData.length() > 0) {
                headers.put("X-Goog-Visitor-Id", visitorData);
            }
            return headers;
        }
    }

    private static final String ANDROID_UA =
            "com.google.android.youtube/20.10.38 (Linux; U; Android 14) gzip";
    private static final String IOS_UA =
            "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_1 like Mac OS X)";
    private static final String VR_UA =
            "com.google.android.apps.youtube.vr.oculus/1.62.27 (Linux; U; Android 12; en_US; Quest 3 Build/SQ3A.220605.009.A1) gzip";

    /** Clients that answer without a token. Verified against the live endpoint, see the PR body. */
    private static final Client[] TOKENLESS = new Client[]{
            new Client("ANDROID", "20.10.38", YouTubeClientKeys.ANDROID, "3", ANDROID_UA, false),
            new Client("IOS", "20.10.4", YouTubeClientKeys.ANDROID, "5", IOS_UA, false),
            new Client("ANDROID_VR", "1.62.27", YouTubeClientKeys.ANDROID, "28", VR_UA, false),
    };

    /**
     * The Apple clients answer with an HLS manifest instead of file URLs. That manifest needs no
     * proof-of-origin token and no JavaScript challenge, which is why it is asked for first: it is
     * the one path that reaches full resolution without either.
     */
    private static final String VISION_UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) "
            + "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15";

    private static final Client[] HLS_CLIENTS = new Client[]{
            new Client("VISIONOS", "1.02", YouTubeClientKeys.WEB, "101", VISION_UA, false),
            new Client("IOS", "20.10.4", YouTubeClientKeys.ANDROID, "5", IOS_UA, false),
    };

    /** Clients that only answer with a proof-of-origin token. */
    private static final Client[] WITH_TOKEN = new Client[]{
            new Client("WEB", "2.20261209.09.00", YouTubeClientKeys.WEB, "1", null, true),
            new Client("MWEB", "2.20261209.09.00", YouTubeClientKeys.WEB, "2", null, true),
    };

    @Override
    public String name() {
        return "youtube";
    }

    @Override
    public boolean matches(String url) {
        if (url == null) {
            return false;
        }
        String lower = url.toLowerCase(Locale.US);
        boolean host = lower.contains("youtube.com") || lower.contains("youtu.be");
        // A channel or home page has no video id; claiming it would stop the HTML5 scan running.
        return host && videoId(url).length() > 0;
    }

    @Override
    public VideoResult extract(String url) throws Exception {
        String id = videoId(url);
        if (id.length() == 0) {
            throw new IllegalStateException("no video id in that link");
        }
        List<String> attempts = new ArrayList<>();
        String lastReason = "";

        for (Client client : HLS_CLIENTS) {
            try {
                VideoResult result = viaHls(client, id);
                if (result != null && !result.isEmpty()) {
                    result.logLine = "youtube: " + result.formats.size() + " HLS renditions via client "
                            + client.name + " " + client.version
                            + (attempts.isEmpty() ? "" : " [" + join(attempts) + "]");
                    return result;
                }
                attempts.add(client.name + " no manifest");
            } catch (Exception e) {
                lastReason = message(e);
                attempts.add(client.name + " " + shorten(lastReason));
            }
        }

        for (Client client : TOKENLESS) {
            try {
                VideoResult result = viaClient(client, id);
                if (result != null && !result.isEmpty()) {
                    result.logLine = logLine(result.formats.size(), client, false, attempts);
                    return result;
                }
                attempts.add(client.name + " no formats");
            } catch (Exception e) {
                lastReason = message(e);
                attempts.add(client.name + " " + shorten(lastReason));
            }
        }

        // Every tokenless client refused. Mint a token and try the web clients with it.
        String visitor = PoTokenStore.visitorData();
        boolean minted = YouTubePoTokens.ensure(id, visitor);
        String videoToken = PoTokenStore.videoToken(id);
        if (minted && videoToken.length() > 0) {
            for (Client client : WITH_TOKEN) {
                try {
                    VideoResult result = viaClient(client, id);
                    if (result != null && !result.isEmpty()) {
                        result.logLine = logLine(result.formats.size(), client, true, attempts);
                        return result;
                    }
                    attempts.add(client.name + " no formats");
                } catch (Exception e) {
                    lastReason = message(e);
                    attempts.add(client.name + " " + shorten(lastReason));
                }
            }
        } else {
            attempts.add(YouTubePoTokens.cooling() ? "token cooling" : "no token");
        }

        throw new IllegalStateException(failure(lastReason, attempts));
    }

    private VideoResult viaClient(Client client, String id) throws Exception {
        String visitor = PoTokenStore.visitorData();
        JSONObject body = new JSONObject();
        body.put("context", client.context(visitor));
        body.put("videoId", id);
        body.put("contentCheckOk", true);
        body.put("racyCheckOk", true);
        String token = PoTokenStore.videoToken(id);
        if (token.length() > 0) {
            JSONObject dimensions = new JSONObject();
            dimensions.put("poToken", token);
            body.put("serviceIntegrityDimensions", dimensions);
        }

        String response = Http.post(PLAYER + "?key=" + client.key + "&prettyPrint=false",
                body.toString(), client.headers(visitor));
        JSONObject json = new JSONObject(response);

        JSONObject responseContext = json.optJSONObject("responseContext");
        if (responseContext != null) {
            String visitorData = responseContext.optString("visitorData", "");
            if (visitorData.length() > 0) {
                PoTokenStore.setVisitorData(visitorData);
            }
        }

        JSONObject status = json.optJSONObject("playabilityStatus");
        String state = status == null ? "" : status.optString("status", "");
        if (!"OK".equals(state)) {
            String reason = status == null ? "no playability status" : status.optString("reason", state);
            throw new IllegalStateException(reason.length() == 0 ? state : reason);
        }

        VideoResult result = new VideoResult();
        result.site = name();
        JSONObject details = json.optJSONObject("videoDetails");
        if (details != null) {
            result.title = details.optString("title", "");
            result.author = details.optString("author", "");
            result.durationSeconds = details.optInt("lengthSeconds", 0);
            JSONObject thumbs = details.optJSONObject("thumbnail");
            JSONArray list = thumbs == null ? null : thumbs.optJSONArray("thumbnails");
            if (list != null && list.length() > 0) {
                result.thumbnailUrl = list.optJSONObject(list.length() - 1).optString("url", "");
            }
        }

        JSONObject streaming = json.optJSONObject("streamingData");
        if (streaming == null) {
            return result;
        }
        YouTubeJs js = null;
        if (hasCipher(streaming) || hasN(streaming)) {
            js = playerScript(json);
        }
        collect(result, streaming.optJSONArray("formats"), js, client, false);
        collect(result, streaming.optJSONArray("adaptiveFormats"), js, client, true);
        pairAudio(result);
        return result;
    }

    /**
     * Asks an Apple client and turns its HLS manifest into one row per rendition.
     *
     * Every row points at the same master playlist, suffixed so the app recognises it as HLS; the
     * height on the row is what the segment downloader uses to pick the variant, and the variant's
     * separate audio rendition is followed by the same downloader. Nothing is downloaded here.
     */
    private VideoResult viaHls(Client client, String id) throws Exception {
        String visitor = PoTokenStore.visitorData();
        JSONObject body = new JSONObject();
        body.put("context", client.context(visitor));
        body.put("videoId", id);
        body.put("contentCheckOk", true);
        body.put("racyCheckOk", true);

        String response = Http.post(PLAYER + "?key=" + client.key + "&prettyPrint=false",
                body.toString(), client.headers(visitor));
        JSONObject json = new JSONObject(response);

        JSONObject responseContext = json.optJSONObject("responseContext");
        if (responseContext != null) {
            String visitorData = responseContext.optString("visitorData", "");
            if (visitorData.length() > 0) {
                PoTokenStore.setVisitorData(visitorData);
            }
        }

        JSONObject status = json.optJSONObject("playabilityStatus");
        String state = status == null ? "" : status.optString("status", "");
        if (!"OK".equals(state)) {
            String reason = status == null ? "no playability status" : status.optString("reason", state);
            throw new IllegalStateException(reason.length() == 0 ? state : reason);
        }

        JSONObject streaming = json.optJSONObject("streamingData");
        String manifest = streaming == null ? "" : streaming.optString("hlsManifestUrl", "");
        if (manifest.length() == 0) {
            throw new IllegalStateException("no HLS manifest");
        }

        // The manifest URL has no .m3u8 suffix, and the app tells an HLS task by that suffix, so
        // the master is asked for at its own path with one appended. YouTube answers it as the same
        // master (verified against the live endpoint), and the downloader parses it as a master.
        String masterUrl = manifest.endsWith(".m3u8") ? manifest : manifest + "/index.m3u8";
        Map<String, String> headers = new HashMap<>();
        headers.put("User-Agent", client.userAgent == null ? Http.DESKTOP_UA : client.userAgent);
        headers.put("Referer", "https://www.youtube.com/");
        String playlist = Http.get(masterUrl, headers);
        List<HlsMaster.Variant> variants = HlsMaster.variants(playlist);
        if (variants.isEmpty()) {
            throw new IllegalStateException("empty HLS ladder");
        }

        VideoResult result = new VideoResult();
        result.site = name();
        JSONObject details = json.optJSONObject("videoDetails");
        if (details != null) {
            result.title = details.optString("title", "");
            result.author = details.optString("author", "");
            result.durationSeconds = details.optInt("lengthSeconds", 0);
            JSONObject thumbs = details.optJSONObject("thumbnail");
            JSONArray list = thumbs == null ? null : thumbs.optJSONArray("thumbnails");
            if (list != null && list.length() > 0) {
                result.thumbnailUrl = list.optJSONObject(list.length() - 1).optString("url", "");
            }
        }
        for (HlsMaster.Variant variant : variants) {
            SiteFormat format = new SiteFormat(masterUrl, "mp4", "video/mp4", SiteFormat.VIDEO,
                    variant.width, variant.height, 0L, variant.bandwidthKbps, variant.label());
            format.withAudio(true)
                    .withHeader("User-Agent",
                            client.userAgent == null ? Http.DESKTOP_UA : client.userAgent)
                    .withHeader("Referer", "https://www.youtube.com/");
            result.formats.add(format);
        }
        return result;
    }

    /** The player script that carries the sig and n transforms, or null when there is no URL. */
    private YouTubeJs playerScript(JSONObject json) {
        String playerUrl = "";
        JSONObject assets = json.optJSONObject("assets");
        if (assets != null) {
            playerUrl = assets.optString("js", "");
        }
        if (playerUrl.length() == 0) {
            return null;
        }
        try {
            Map<String, String> headers = new HashMap<>();
            headers.put("User-Agent", Http.DESKTOP_UA);
            return new YouTubeJs(Http.get(playerUrl, headers));
        } catch (Throwable t) {
            return null;
        }
    }

    private static boolean hasCipher(JSONObject streaming) {
        return any(streaming, "signatureCipher");
    }

    private static boolean hasN(JSONObject streaming) {
        return any(streaming, "n");
    }

    private static boolean any(JSONObject streaming, String what) {
        JSONArray[] arrays = new JSONArray[]{streaming.optJSONArray("formats"),
                streaming.optJSONArray("adaptiveFormats")};
        for (JSONArray array : arrays) {
            if (array == null) {
                continue;
            }
            for (int i = 0; i < array.length(); i++) {
                JSONObject entry = array.optJSONObject(i);
                if (entry == null) {
                    continue;
                }
                if ("signatureCipher".equals(what) && entry.has("signatureCipher")) {
                    return true;
                }
                if ("n".equals(what) && N_PARAM.matcher(entry.optString("url", "")).find()) {
                    return true;
                }
            }
        }
        return false;
    }

    /**
     * Turns one format array into picker choices.
     *
     * {@code adaptive} matters: entries in {@code adaptiveFormats} are single-track streams, so a
     * video entry there has no audio at all. Those are labelled "(video only, no sound)" and
     * {@link #pairAudio} attaches the audio stream that can actually be joined onto them, or
     * leaves the pair empty when none can. Entries in {@code formats} are muxed by YouTube and are
     * labelled normally.
     */
    private void collect(VideoResult result, JSONArray formats, YouTubeJs js, Client client,
                         boolean adaptive) {
        if (formats == null) {
            return;
        }
        for (int i = 0; i < formats.length(); i++) {
            JSONObject entry = formats.optJSONObject(i);
            if (entry == null) {
                continue;
            }
            String mime = entry.optString("mimeType", "");
            if (!mime.startsWith("video/") && !mime.startsWith("audio/")) {
                continue;
            }
            String link = entry.optString("url", "");
            if (link.length() == 0 && js != null) {
                link = decipherUrl(entry, js);
            }
            if (link.length() == 0) {
                continue;
            }
            if (js != null) {
                link = refreshN(link, js);
            }
            if (client.web) {
                link = withVisitorToken(link);
            }
            boolean audio = mime.startsWith("audio/");
            String container = mime.contains("mp4") ? "mp4" : (mime.contains("webm") ? "webm" : "bin");
            int height = entry.optInt("height", 0);
            int width = entry.optInt("width", 0);
            int bitrate = entry.optInt("averageBitrate", entry.optInt("bitrate", 0)) / 1000;
            long size = entry.optLong("contentLength", 0L);
            String quality = entry.optString("qualityLabel", "");
            boolean videoOnly = adaptive && !audio
                    && !entry.has("audioQuality") && !entry.has("audioSampleRate");
            if (quality.length() == 0) {
                quality = audio ? entry.optString("audioQuality", "audio") : "video";
            }
            if (videoOnly) {
                // A silent file must never look like a normal video download.
                quality = quality + " (video only, no sound)";
            }
            SiteFormat format = new SiteFormat(link, container, mime,
                    audio ? SiteFormat.AUDIO : SiteFormat.VIDEO, width, height, size, bitrate, quality);
            if (!audio) {
                // A progressive stream names its audio quality and codec; a
                // DASH video-only stream leaves them empty or "none".
                String audioQuality = entry.optString("audioQuality", "");
                String acodec = entry.optString("acodec", "");
                boolean silent = acodec.equalsIgnoreCase("none")
                        || (audioQuality.length() == 0 && acodec.length() == 0);
                format.withAudio(!silent);
            }
            format.withHeader("User-Agent",
                            client.userAgent == null ? Http.DESKTOP_UA : client.userAgent)
                    .withHeader("Referer", "https://www.youtube.com/");
            result.formats.add(format);
        }
    }

    /**
     * Attaches the audio stream each video-only format should be muxed with.
     *
     * MediaMuxer copies samples without re-encoding, so the only pair it can join is H.264 video
     * with AAC audio in an MP4 (see {@code com.snapmedia.snapmedia.MuxPolicy}, which is the
     * authority for that rule and re-checks it at download time). A VP9 or AV1 video is therefore
     * left without a pair even though the result has Opus and AAC audio sitting next to it, and
     * the picker hides that row rather than offering a file it cannot make. The audio chosen is
     * the highest-bitrate AAC stream, which is the one YouTube means for this video.
     */
    private static void pairAudio(VideoResult result) {
        SiteFormat bestAudio = null;
        for (SiteFormat format : result.formats) {
            if (format.kind == SiteFormat.AUDIO && isMuxableAudio(format)
                    && (bestAudio == null || format.bitrateKbps > bestAudio.bitrateKbps)) {
                bestAudio = format;
            }
        }
        if (bestAudio == null) {
            return;
        }
        for (SiteFormat format : result.formats) {
            if (format.kind != SiteFormat.VIDEO || format.hasAudio || !isMuxableVideo(format)) {
                continue;
            }
            // The audio request is made from the same client that minted the URL, so it needs
            // that client's User-Agent and the same Referer the video request carries.
            format.withAudioTrack(bestAudio.url, bestAudio.mime, bestAudio.extension,
                    bestAudio.headers);
        }
    }

    /** H.264 in an MP4, the only video MediaMuxer will copy. Mirrors MuxPolicy.isH264. */
    private static boolean isMuxableVideo(SiteFormat format) {
        String mime = format.mime.toLowerCase(Locale.US);
        if (mime.contains("avc") || mime.contains("h264")) {
            return true;
        }
        if (mime.contains("vp9") || mime.contains("vp8") || mime.contains("av01")
                || mime.contains("av1") || mime.contains("hevc") || mime.contains("h265")) {
            return false;
        }
        return "mp4".equals(format.extension);
    }

    /** AAC, the only audio MediaMuxer will copy. Mirrors MuxPolicy.isAac. */
    private static boolean isMuxableAudio(SiteFormat format) {
        String mime = format.mime.toLowerCase(Locale.US);
        if (mime.contains("mp4a") || mime.contains("aac")) {
            return true;
        }
        if (mime.contains("opus") || mime.contains("vorbis") || mime.contains("webm")) {
            return false;
        }
        return "m4a".equals(format.extension) || "mp4".equals(format.extension);
    }

    /** The web clients want the visitor-bound token on the media URL itself. */
    private static String withVisitorToken(String link) {
        String token = PoTokenStore.visitorToken();
        if (token.length() == 0 || link.contains("pot=")) {
            return link;
        }
        try {
            // The token is URL-safe base64, but padding and any future change of alphabet would
            // still have to survive the query string, and a misread token is a 403 on the media.
            return link + "&pot=" + java.net.URLEncoder.encode(token, "UTF-8");
        } catch (java.io.UnsupportedEncodingException e) {
            return link;
        }
    }

    private static String decipherUrl(JSONObject entry, YouTubeJs js) {
        try {
            JSONObject cipher = new JSONObject(entry.optString("signatureCipher", ""));
            String scrambled = cipher.optString("s", "");
            String base = cipher.optString("url", "");
            String param = cipher.optString("sp", "signature");
            String sig = js.decipherSignature(scrambled);
            if (sig == null || base.length() == 0) {
                return "";
            }
            return base + "&" + param + "=" + java.net.URLEncoder.encode(sig, "UTF-8");
        } catch (Exception e) {
            return "";
        }
    }

    private static String refreshN(String link, YouTubeJs js) {
        try {
            Matcher matcher = N_PARAM.matcher(link);
            if (!matcher.find()) {
                return link;
            }
            String original = matcher.group(1);
            String decoded = js.decipherN(original);
            if (decoded == null) {
                return link;
            }
            return link.replace("n=" + original, "n=" + java.net.URLEncoder.encode(decoded, "UTF-8"));
        } catch (Exception e) {
            return link;
        }
    }

    private static String logLine(int count, Client client, boolean token, List<String> attempts) {
        return "youtube: " + count + " formats via client " + client.name + " " + client.version
                + " (token: " + (token ? "yes" : "no") + ")" + (attempts.isEmpty() ? "" : " [" + join(attempts) + "]");
    }

    private static String failure(String lastReason, List<String> attempts) {
        String message = lastReason == null ? "" : lastReason.toLowerCase(Locale.US);
        String ladder = " [" + join(attempts) + "]";
        if (message.contains("sign in") || message.contains("not a bot")) {
            return "youtube wants a sign-in for this video, which this app does not do" + ladder;
        }
        if (message.contains("reload") || message.contains("unplayable")) {
            return "youtube refused every client for this video" + ladder;
        }
        if (message.contains("private") || message.contains("unavailable")) {
            return "that video is private or unavailable" + ladder;
        }
        return "youtube could not read that video" + ladder;
    }

    static String videoId(String url) {
        Matcher matcher = ID_PARAM.matcher(url);
        if (matcher.find()) {
            return matcher.group(1);
        }
        matcher = ID_SHORTS.matcher(url);
        if (matcher.find()) {
            return matcher.group(1);
        }
        matcher = ID_BARE.matcher(url);
        if (matcher.find()) {
            return matcher.group(1);
        }
        return "";
    }

    private static String message(Exception e) {
        return e.getMessage() == null ? e.toString() : e.getMessage();
    }

    private static String join(List<String> parts) {
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < parts.size(); i++) {
            if (i > 0) {
                sb.append("; ");
            }
            sb.append(parts.get(i));
        }
        return sb.toString();
    }

    private static String shorten(String value) {
        if (value == null) {
            return "";
        }
        return value.length() > 48 ? value.substring(0, 48) : value;
    }
}
