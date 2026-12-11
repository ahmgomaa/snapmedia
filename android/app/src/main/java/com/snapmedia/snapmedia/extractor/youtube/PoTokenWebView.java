package com.snapmedia.snapmedia.extractor.youtube;

import android.annotation.SuppressLint;
import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import android.util.Base64;
import android.webkit.JavascriptInterface;
import android.webkit.WebChromeClient;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;

/**
 * Mints YouTube's proof-of-origin tokens in a hidden WebView.
 *
 * The token comes from BotGuard, an obfuscated JavaScript virtual machine that probes the real
 * browser it runs in, so the only honest way to run it on a device is a real WebView. This class
 * creates one, never attaches it to a window and never shows it: no address bar, no page, no
 * browsing. The page is a data URL holding our own script, network loads are blocked, and the two
 * token endpoints are called from Java, not from the page.
 *
 * The three steps, all of them network calls to youtube.com:
 *   1. Create      - fetch the BotGuard challenge (VM script + program).
 *   2. run the VM  - snapshot it into a botguardResponse.
 *   3. GenerateIT  - exchange that for an integrity token, then mint per-identifier tokens from it.
 *
 * Everything WebView-shaped happens on the main thread; {@link #mint} blocks the calling thread
 * (the extractor runs on its own thread) until the tokens arrive or the timeout passes.
 */
public final class PoTokenWebView {

    private static final String CREATE_URL = "https://www.youtube.com/api/jnn/v1/Create";
    private static final String GENERATE_URL = "https://www.youtube.com/api/jnn/v1/GenerateIT";
    private static final String DESKTOP_UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
            + "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36";
    private static final String BRIDGE = "SnapMediaPoToken";
    private static final long TIMEOUT_MS = 30000L;

    private PoTokenWebView() {
    }

    /** What one mint produced. Any field may be empty. */
    public static final class Minted {
        public final String videoToken;
        public final String visitorToken;

        Minted(String videoToken, String visitorToken) {
            this.videoToken = videoToken == null ? "" : videoToken;
            this.visitorToken = visitorToken == null ? "" : visitorToken;
        }

        public boolean isEmpty() {
            return videoToken.length() == 0 && visitorToken.length() == 0;
        }
    }

    /**
     * Mints a token bound to {@code videoId} (for the player request) and one bound to
     * {@code visitorData} (for the media URLs). Returns null when no WebView can be created or the
     * mint fails; callers treat a token as an optimisation, never a requirement.
     */
    public static Minted mint(String videoId, String visitorData) {
        Context context = com.snapmedia.snapmedia.extractor.PoTokenStore.context();
        if (context == null || videoId == null || videoId.length() == 0) {
            return null;
        }
        return new Session(context, videoId, visitorData == null ? "" : visitorData).run();
    }

    /** One mint attempt: owns the WebView, the latch and the tokens. */
    private static final class Session {

        private final Context context;
        private final String videoId;
        private final String visitorData;
        private final CountDownLatch done = new CountDownLatch(1);
        private final Handler main = new Handler(Looper.getMainLooper());
        private final Object lock = new Object();

        private WebView webView;
        private String integrityToken;
        private String videoToken = "";
        private String visitorToken = "";
        private String failure;
        private boolean finished;

        Session(Context context, String videoId, String visitorData) {
            this.context = context;
            this.videoId = videoId;
            this.visitorData = visitorData;
        }

        Minted run() {
            main.post(new Runnable() {
                @Override
                public void run() {
                    createWebView();
                }
            });
            try {
                if (!done.await(TIMEOUT_MS, TimeUnit.MILLISECONDS)) {
                    finish("timed out");
                }
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                finish("interrupted");
            }
            main.post(new Runnable() {
                @Override
                public void run() {
                    destroy();
                }
            });
            if (failure != null && videoToken.length() == 0 && visitorToken.length() == 0) {
                return null;
            }
            return new Minted(videoToken, visitorToken);
        }

        @SuppressLint({"SetJavaScriptEnabled", "AddJavascriptInterface"})
        private void createWebView() {
            try {
                webView = new WebView(context);
                WebSettings settings = webView.getSettings();
                settings.setJavaScriptEnabled(true);
                settings.setUserAgentString(DESKTOP_UA);
                settings.setBlockNetworkLoads(true);
                settings.setDomStorageEnabled(false);
                webView.setWebChromeClient(new WebChromeClient());
                webView.addJavascriptInterface(new Bridge(), BRIDGE);
                webView.setWebViewClient(new WebViewClient() {
                    @Override
                    public void onPageFinished(WebView view, String url) {
                        // The page is ours and holds only the token script; start it once it parses.
                        evaluate("ytPoStart()");
                    }
                });
                webView.loadDataWithBaseURL("https://www.youtube.com", PAGE, "text/html", "utf-8", null);
            } catch (Throwable t) {
                finish("no webview: " + t);
            }
        }

        private void evaluate(String script) {
            final String code = script;
            main.post(new Runnable() {
                @Override
                public void run() {
                    if (webView == null) {
                        return;
                    }
                    try {
                        webView.evaluateJavascript(code, null);
                    } catch (Throwable t) {
                        finish("evaluate failed: " + t);
                    }
                }
            });
        }

        private void requestChallenge() {
            new Thread(new Runnable() {
                @Override
                public void run() {
                    try {
                        String body = post(CREATE_URL,
                                "[" + JSONObject.quote(YouTubeBotGuardKeys.REQUEST) + "]");
                        JSONObject challenge = parseChallenge(body);
                        if (challenge == null) {
                            finish("unreadable challenge");
                            return;
                        }
                        evaluate("ytPoRun(" + challenge.toString() + ")");
                    } catch (Throwable t) {
                        finish("create failed: " + t.getMessage());
                    }
                }
            }, "potoken-create").start();
        }

        private void requestIntegrityToken(final String botguardResponse) {
            new Thread(new Runnable() {
                @Override
                public void run() {
                    try {
                        String body = post(GENERATE_URL, "[" + JSONObject.quote(YouTubeBotGuardKeys.REQUEST)
                                + "," + JSONObject.quote(botguardResponse) + "]");
                        JSONArray array = new JSONArray(body);
                        String token = array.optString(0, "");
                        if (token.length() == 0) {
                            finish("no integrity token");
                            return;
                        }
                        synchronized (lock) {
                            integrityToken = token;
                        }
                        evaluate("ytPoSetIntegrity(" + JSONObject.quote(token) + ");ytPoMint("
                                + JSONObject.quote(videoId) + ")");
                    } catch (Throwable t) {
                        finish("generateit failed: " + t.getMessage());
                    }
                }
            }, "potoken-integrity").start();
        }

        private void handleToken(String identifier, String csv) {
            String token = base64Url(csv);
            if (token.length() == 0) {
                finish("unreadable token bytes");
                return;
            }
            if (videoId.equals(identifier)) {
                videoToken = token;
                if (visitorData.length() > 0) {
                    evaluate("ytPoMint(" + JSONObject.quote(visitorData) + ")");
                } else {
                    finish(null);
                }
                return;
            }
            visitorToken = token;
            finish(null);
        }

        private void finish(String reason) {
            synchronized (lock) {
                if (finished) {
                    return;
                }
                finished = true;
                if (reason != null && failure == null) {
                    failure = reason;
                }
            }
            done.countDown();
        }

        private void destroy() {
            if (webView == null) {
                return;
            }
            try {
                webView.loadUrl("about:blank");
                webView.onPause();
                webView.removeAllViews();
                webView.destroy();
            } catch (Throwable ignored) {
                // Nothing left to release.
            }
            webView = null;
        }

        /** The page's door to Java. Called from JavaScript, so never on the main thread. */
        private final class Bridge {

            @JavascriptInterface
            public void start() {
                requestChallenge();
            }

            @JavascriptInterface
            public void onBotguardResponse(String response) {
                if (response != null && response.length() > 0) {
                    requestIntegrityToken(response);
                } else {
                    finish("empty botguard response");
                }
            }

            @JavascriptInterface
            public void onToken(String identifier, String csv) {
                handleToken(identifier, csv);
            }

            @JavascriptInterface
            public void onError(String message) {
                finish("js: " + message);
            }
        }
    }

    /** Decodes the comma-separated byte list the page returns into a URL-safe base64 token. */
    private static String base64Url(String csv) {
        if (csv == null || csv.length() == 0) {
            return "";
        }
        String[] parts = csv.split(",");
        byte[] bytes = new byte[parts.length];
        for (int i = 0; i < parts.length; i++) {
            try {
                int value = Integer.parseInt(parts[i].trim());
                if (value < 0 || value > 255) {
                    return "";
                }
                bytes[i] = (byte) value;
            } catch (NumberFormatException e) {
                return "";
            }
        }
        return Base64.encodeToString(bytes, Base64.URL_SAFE | Base64.NO_WRAP);
    }

    /** Reads the challenge out of the Create response: either inline or base64-scrambled. */
    private static JSONObject parseChallenge(String body) throws Exception {
        JSONArray raw = new JSONArray(body);
        JSONArray fields = null;
        if (raw.length() > 1 && raw.opt(1) instanceof String) {
            fields = new JSONArray(descramble(raw.getString(1)));
        } else if (raw.length() > 0 && raw.opt(0) instanceof JSONArray) {
            fields = raw.getJSONArray(0);
        }
        if (fields == null) {
            return null;
        }
        JSONArray script = fields.optJSONArray(1);
        String interpreter = null;
        if (script != null) {
            for (int i = 0; i < script.length(); i++) {
                Object value = script.opt(i);
                if (value instanceof String) {
                    interpreter = (String) value;
                    break;
                }
            }
        }
        if (interpreter == null) {
            return null;
        }
        JSONObject challenge = new JSONObject();
        challenge.put("interpreterJavascript", interpreter);
        challenge.put("globalName", fields.optString(5, ""));
        challenge.put("program", fields.optString(4, ""));
        return challenge;
    }

    /** The Create response scrambles the challenge: base64, then every byte shifted down by 97. */
    private static String descramble(String scrambled) throws Exception {
        byte[] raw = Base64.decode(scrambled.replace('-', '+').replace('_', '/'), Base64.DEFAULT);
        for (int i = 0; i < raw.length; i++) {
            raw[i] = (byte) (raw[i] + 97);
        }
        return new String(raw, "UTF-8");
    }

    private static String post(String url, String body) throws Exception {
        HttpURLConnection connection = (HttpURLConnection) new URL(url).openConnection();
        connection.setConnectTimeout(15000);
        connection.setReadTimeout(20000);
        connection.setRequestMethod("POST");
        connection.setDoOutput(true);
        connection.setRequestProperty("Content-Type", "application/json+protobuf");
        connection.setRequestProperty("x-goog-api-key", YouTubeBotGuardKeys.API);
        connection.setRequestProperty("x-user-agent", "grpc-web-javascript/0.1");
        connection.setRequestProperty("User-Agent", DESKTOP_UA);
        OutputStream out = connection.getOutputStream();
        out.write(body.getBytes("UTF-8"));
        out.close();
        int code = connection.getResponseCode();
        InputStream stream = code >= 400 ? connection.getErrorStream() : connection.getInputStream();
        if (stream == null) {
            throw new IllegalStateException("HTTP " + code);
        }
        ByteArrayOutputStream buffer = new ByteArrayOutputStream();
        byte[] chunk = new byte[8192];
        int read;
        while ((read = stream.read(chunk)) > 0) {
            buffer.write(chunk, 0, read);
        }
        stream.close();
        if (code >= 400) {
            throw new IllegalStateException("HTTP " + code + " from " + url);
        }
        return buffer.toString("UTF-8");
    }

    /**
     * The page. It holds no YouTube markup and loads nothing: the BotGuard VM script arrives from
     * Java as part of the challenge and is evaluated here, which is the only place it can run,
     * because the VM probes the browser it is in.
     */
    private static final String PAGE = buildPage();

    private static String buildPage() {
        StringBuilder js = new StringBuilder();
        js.append("var ytPoSignal = [];\n");
        js.append("var ytPoIntegrity = null;\n");
        js.append("var ytPoVm = null;\n");
        js.append("function ytPoU8(text) {\n");
        js.append("  var out = new Uint8Array(text.length);\n");
        js.append("  for (var i = 0; i < text.length; i++) { out[i] = text.charCodeAt(i) & 0xff; }\n");
        js.append("  return out;\n");
        js.append("}\n");
        js.append("function ytPoB64ToU8(b64) {\n");
        js.append("  var norm = b64.replace(/-/g, '+').replace(/_/g, '/');\n");
        js.append("  var raw = atob(norm);\n");
        js.append("  return ytPoU8(raw);\n");
        js.append("}\n");
        js.append("function ytPoStart() {\n");
        js.append("  try { window.").append(BRIDGE).append(".start(); }\n");
        js.append("  catch (e) { window.").append(BRIDGE).append(".onError(String(e)); }\n");
        js.append("}\n");
        js.append("function ytPoRun(challenge) {\n");
        js.append("  try {\n");
        js.append("    var script = challenge.interpreterJavascript;\n");
        js.append("    if (!script) { throw new Error('no interpreter script'); }\n");
        js.append("    new Function(script)();\n");
        js.append("    var vm = window[challenge.globalName];\n");
        js.append("    if (!vm || !vm.a) { throw new Error('no vm'); }\n");
        js.append("    ytPoVm = vm;\n");
        js.append("    ytPoSignal = [];\n");
        js.append("    var fns = null;\n");
        js.append("    vm.a(challenge.program, function (snapshot) { fns = { snapshot: snapshot }; },\n");
        js.append("      true, undefined, function () {}, [[], []]);\n");
        js.append("    var started = Date.now();\n");
        js.append("    var timer = setInterval(function () {\n");
        js.append("      if (fns && fns.snapshot) {\n");
        js.append("        clearInterval(timer);\n");
        js.append("        fns.snapshot(function (response) {\n");
        js.append("          window.").append(BRIDGE).append(".onBotguardResponse(String(response));\n");
        js.append("        }, [undefined, undefined, ytPoSignal, undefined]);\n");
        js.append("      } else if (Date.now() - started > 20000) {\n");
        js.append("        clearInterval(timer);\n");
        js.append("        window.").append(BRIDGE).append(".onError('snapshot never became available');\n");
        js.append("      }\n");
        js.append("    }, 5);\n");
        js.append("  } catch (e) {\n");
        js.append("    window.").append(BRIDGE).append(".onError(String(e));\n");
        js.append("  }\n");
        js.append("}\n");
        js.append("function ytPoSetIntegrity(token) { ytPoIntegrity = token; }\n");
        js.append("function ytPoMint(identifier) {\n");
        js.append("  try {\n");
        js.append("    var getMinter = ytPoSignal[0];\n");
        js.append("    if (!getMinter) { throw new Error('no minter'); }\n");
        js.append("    Promise.resolve(getMinter(ytPoB64ToU8(ytPoIntegrity))).then(function (mint) {\n");
        js.append("      return Promise.resolve(mint(ytPoU8(identifier)));\n");
        js.append("    }).then(function (result) {\n");
        js.append("      var out = '';\n");
        js.append("      for (var i = 0; i < result.length; i++) { if (i) { out += ','; } out += result[i]; }\n");
        js.append("      window.").append(BRIDGE).append(".onToken(identifier, out);\n");
        js.append("    }, function (e) {\n");
        js.append("      window.").append(BRIDGE).append(".onError(String(e));\n");
        js.append("    });\n");
        js.append("  } catch (e) {\n");
        js.append("    window.").append(BRIDGE).append(".onError(String(e));\n");
        js.append("  }\n");
        js.append("}\n");
        return "<!DOCTYPE html><html><head><meta charset=\"utf-8\"><script>\n"
                + js.toString() + "</script></head><body></body></html>";
    }
}
