package com.snapmedia.snapmedia.extractor;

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
 * YouTube through InnerTube: /youtubei/v1/player per client, a client ladder with the log line
 * naming the client that answered, the streaming data parsed into real formats, and the signature
 * and "n" parameters deciphered by running the player JavaScript in Rhino.
 *
 * A PoToken (minted by PoTokenWebView, a hidden WebView) is used when one is available; without it
 * YouTube increasingly answers "The page needs to be reloaded" instead of formats.
 */
public class YouTubeExtractor implements SiteExtractor {

    private static final Pattern ID_PARAM = Pattern.compile("[?&]v=([A-Za-z0-9_-]{11})");
    private static final Pattern ID_SHORTS = Pattern.compile("/(?:shorts|embed|live|v)/([A-Za-z0-9_-]{11})");
    private static final Pattern ID_BARE = Pattern.compile("youtu\\.be/([A-Za-z0-9_-]{11})");

    private static final String KEY_WEB = "AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8";
    private static final String KEY_ANDROID = "AIzaSyA8eiZmM1FaDVjRy-df2KTyQ_vz_yYM39w";
    private static final String PLAYER = "https://www.youtube.com/youtubei/v1/player";

    /** One InnerTube client. Order matters: cheapest and most permissive first. */
    private static final class Client {
        final String name;
        final String version;
        final String key;
        final String userAgent;

        Client(String name, String version, String key, String userAgent) {
            this.name = name;
            this.version = version;
            this.key = key;
            this.userAgent = userAgent;
        }

        JSONObject context() throws Exception {
            JSONObject client = new JSONObject();
            client.put("clientName", name);
            client.put("clientVersion", version);
            client.put("hl", "en");
            client.put("gl", "US");
            if ("ANDROID".equals(name)) {
                client.put("androidSdkVersion", 30);
                client.put("osName", "Android");
                client.put("osVersion", "11");
            }
            if ("IOS".equals(name)) {
                client.put("deviceModel", "iPhone14,3");
                client.put("osName", "iPhone");
                client.put("osVersion", "15.6.0.19G71");
            }
            if (userAgent != null) {
                client.put("userAgent", userAgent);
            }
            JSONObject context = new JSONObject();
            context.put("client", client);
            return context;
        }
    }

    private static final Client[] CLIENTS = new Client[]{
            new Client("ANDROID", "19.09.37", KEY_ANDROID,
                    "com.google.android.youtube/19.09.37 (Linux; U; Android 11) gzip"),
            new Client("IOS", "19.09.3", KEY_ANDROID,
                    "com.google.ios.youtube/19.09.3 (iPhone14,3; U; CPU iOS 15_6 like Mac OS X)"),
            new Client("TVHTML5_SIMPLY_EMBEDDED_PLAYER", "2.0", KEY_WEB, null),
            new Client("WEB", "2.20240726.00.00", KEY_WEB, null),
            new Client("MWEB", "2.20240726.00.00", KEY_WEB, null),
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
        String lower = url.toLowerCase();
        return lower.contains("youtube.com") || lower.contains("youtu.be");
    }

    @Override
    public VideoResult extract(String url) throws Exception {
        String id = videoId(url);
        if (id.length() == 0) {
            throw new IllegalStateException("no video id in that link");
        }
        List<String> attempts = new ArrayList<>();
        String lastError = "";
        for (Client client : CLIENTS) {
            try {
                VideoResult result = viaClient(client, id);
                if (result != null && !result.isEmpty()) {
                    attempts.add(client.name + " ok");
                    result.logLine = "youtube: " + result.formats.size() + " formats via client "
                            + client.name + " [" + join(attempts) + "]";
                    return result;
                }
                attempts.add(client.name + " no formats");
            } catch (Exception e) {
                lastError = e.getMessage() == null ? e.toString() : e.getMessage();
                attempts.add(client.name + " " + shorten(lastError));
            }
        }
        String message = lastError.toLowerCase(Locale.US);
        if (message.contains("sign in") || message.contains("age")) {
            throw new IllegalStateException("that video needs a sign-in");
        }
        if (message.contains("reload") || message.contains("not a bot") || message.contains("unplayable")) {
            throw new IllegalStateException("youtube refused this client without a token [" + join(attempts) + "]");
        }
        throw new IllegalStateException("youtube could not read that video [" + join(attempts) + "]");
    }

    private VideoResult viaClient(Client client, String id) throws Exception {
        JSONObject body = new JSONObject();
        body.put("context", client.context());
        body.put("videoId", id);
        body.put("contentCheckOk", true);
        body.put("racyCheckOk", true);
        String token = PoTokenStore.token();
        if (token.length() > 0) {
            JSONObject dimensions = new JSONObject();
            dimensions.put("poToken", token);
            body.put("serviceIntegrityDimensions", dimensions);
        }
        Map<String, String> headers = new HashMap<>();
        headers.put("Content-Type", "application/json");
        headers.put("X-Youtube-Client-Name", clientName(client.name));
        headers.put("X-Youtube-Client-Version", client.version);
        headers.put("Origin", "https://www.youtube.com");
        if (client.userAgent != null) {
            headers.put("User-Agent", client.userAgent);
        }
        String visitor = PoTokenStore.visitorData();
        if (visitor.length() > 0) {
            headers.put("X-Goog-Visitor-Id", visitor);
        }

        String response = Http.post(PLAYER + "?key=" + client.key + "&prettyPrint=false",
                body.toString(), headers);
        JSONObject json = new JSONObject(response);
        JSONObject status = json.optJSONObject("playabilityStatus");
        String state = status == null ? "" : status.optString("status", "");
        if (!"OK".equals(state)) {
            String reason = status == null ? "no playability status" : status.optString("reason", state);
            throw new IllegalStateException(reason);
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
        String playerUrl = "";
        JSONObject assets = json.optJSONObject("assets");
        if (assets != null) {
            playerUrl = assets.optString("js", "");
        }
        YouTubeJs js = null;
        if (playerUrl.length() > 0 && hasCipher(streaming)) {
            try {
                Map<String, String> jsHeaders = new HashMap<>();
                jsHeaders.put("User-Agent", Http.DESKTOP_UA);
                js = new YouTubeJs(Http.get(playerUrl, jsHeaders));
            } catch (Throwable ignored) {
                js = null;
            }
        }
        collect(result, streaming.optJSONArray("formats"), js);
        collect(result, streaming.optJSONArray("adaptiveFormats"), js);
        return result;
    }

    private static boolean hasCipher(JSONObject streaming) {
        JSONArray[] arrays = new JSONArray[]{streaming.optJSONArray("formats"),
                streaming.optJSONArray("adaptiveFormats")};
        for (JSONArray array : arrays) {
            if (array == null) {
                continue;
            }
            for (int i = 0; i < array.length(); i++) {
                JSONObject entry = array.optJSONObject(i);
                if (entry != null && entry.has("signatureCipher")) {
                    return true;
                }
            }
        }
        return false;
    }

    private void collect(VideoResult result, JSONArray formats, YouTubeJs js) {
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
            boolean audio = mime.startsWith("audio/");
            String container = mime.contains("mp4") ? "mp4" : (mime.contains("webm") ? "webm" : "bin");
            int height = entry.optInt("height", 0);
            int width = entry.optInt("width", 0);
            int bitrate = entry.optInt("averageBitrate", entry.optInt("bitrate", 0)) / 1000;
            long size = entry.optLong("contentLength", 0L);
            String quality = entry.optString("qualityLabel", "");
            if (quality.length() == 0) {
                quality = audio ? entry.optString("audioQuality", "audio") : "video";
            }
            SiteFormat format = new SiteFormat(link, container, mime,
                    audio ? SiteFormat.AUDIO : SiteFormat.VIDEO, width, height, size, bitrate, quality);
            format.withHeader("User-Agent", Http.DESKTOP_UA)
                    .withHeader("Referer", "https://www.youtube.com/");
            result.formats.add(format);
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
            Matcher matcher = Pattern.compile("[?&]n=([^&]+)").matcher(link);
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

    private static String clientName(String name) {
        switch (name) {
            case "ANDROID":
                return "3";
            case "IOS":
                return "5";
            case "WEB":
                return "1";
            case "MWEB":
                return "2";
            case "TVHTML5_SIMPLY_EMBEDDED_PLAYER":
                return "85";
            default:
                return "1";
        }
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
        return value.length() > 40 ? value.substring(0, 40) : value;
    }
}
