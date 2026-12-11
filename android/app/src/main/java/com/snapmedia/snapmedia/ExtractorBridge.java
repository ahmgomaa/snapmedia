package com.snapmedia.snapmedia;

import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import android.text.TextUtils;

import com.snapmedia.snapmedia.extractor.site.HttpFetcher;
import com.snapmedia.snapmedia.extractor.site.Kind;
import com.snapmedia.snapmedia.extractor.site.MediaFormat;
import com.snapmedia.snapmedia.extractor.site.MediaResult;
import com.snapmedia.snapmedia.extractor.site.Site;
import com.snapmedia.snapmedia.extractor.site.SiteFailure;
import com.snapmedia.snapmedia.extractor.site.Sites;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import io.flutter.plugin.common.EventChannel;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * Flutter side of the extractors: format listing, download start, and a progress stream.
 *
 * Every site goes through {@link Sites} and the contract behind it. There is no second path: a link
 * no engine claims comes back as a sentence, never as a result from older code.
 */
public final class ExtractorBridge implements MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    public static final String CHANNEL = "com.snapmedia.app/extractor";
    public static final String EVENTS = "com.snapmedia.app/extractor_progress";

    private static volatile EventChannel.EventSink sink;
    private static final Handler MAIN = new Handler(Looper.getMainLooper());

    private final Context context;

    public ExtractorBridge(Context context) {
        this.context = context.getApplicationContext();
        // Native flavor: isAvailable() is false and nothing starts. ytdlp flavor: this is the
        // call that used to be missing, which left the whole engine inert.
        if (YtDlpEngine.isAvailable()) {
            YtDlpEngine.initAsync(this.context);
        }
    }

    @Override
    public void onListen(Object arguments, EventChannel.EventSink events) {
        sink = events;
    }

    @Override
    public void onCancel(Object arguments) {
        sink = null;
    }

    /** Sends one progress line to Flutter, if a listener is attached. */
    public static void emit(final String id, final String title, final int percent,
                            final String status, final String path, final long sizeBytes,
                            final String error) {
        final EventChannel.EventSink target = sink;
        if (target == null) {
            return;
        }
        MAIN.post(new Runnable() {
            @Override
            public void run() {
                Map<String, Object> event = new HashMap<>();
                event.put("id", id);
                event.put("title", title);
                event.put("percent", percent);
                event.put("status", status);
                event.put("path", path);
                event.put("sizeBytes", sizeBytes);
                event.put("error", error);
                target.success(event);
            }
        });
    }

    @Override
    public void onMethodCall(MethodCall call, MethodChannel.Result result) {
        switch (call.method) {
            case "init":
                // The site extractors need no warm-up; kept so the Flutter side has one entry point.
                result.success(true);
                return;
            case "status": {
                Map<String, Object> map = new HashMap<>();
                map.put("ready", true);
                map.put("updating", false);
                map.put("error", "");
                map.put("extractors", Sites.displayNames());
                map.put("engine", YtDlpEngine.isAvailable() ? "ytdlp+native" : "native");
                result.success(map);
                return;
            }
            case "resolve": {
                final String url = call.argument("url");
                if (TextUtils.isEmpty(url)) {
                    result.error("INVALID_ARGS", "url is required", null);
                    return;
                }
                new Thread(new Runnable() {
                    @Override
                    public void run() {
                        final Site site = Sites.find(url);
                        if (site == null) {
                            fail(result, Sites.isPending(url)
                                    ? Sites.pendingFailure() : Sites.unknownLinkFailure());
                            return;
                        }
                        try {
                            MediaResult found = site.resolve(url, new HttpFetcher());
                            final Map<String, Object> payload = new HashMap<>();
                            payload.put("title", found.title);
                            payload.put("author", found.author);
                            payload.put("thumbnailUrl", found.thumbnailUrl);
                            payload.put("durationSeconds", found.durationSeconds);
                            payload.put("site", Sites.displayName(found.site));
                            payload.put("logLine", found.logLine);
                            List<Map<String, Object>> formats = new ArrayList<>();
                            for (MediaFormat format : found.formats) {
                                Map<String, Object> entry = new HashMap<>();
                                entry.put("label", format.qualityLabel);
                                entry.put("quality", format.qualityLabel);
                                entry.put("container", format.container);
                                entry.put("mime", format.mime);
                                // The Dart side decides audio/image/video from this
                                // string alone, so an image must never arrive as
                                // "video" and be offered as a playable stream.
                                entry.put("kind", kindOf(format.kind));
                                entry.put("height", format.height);
                                entry.put("width", format.width);
                                entry.put("sizeBytes", format.sizeBytes);
                                // A size worked out from the stream's own numbers, not stated by
                                // the site, travels flagged so the picker can mark it as an estimate.
                                entry.put("sizeApproximate", format.sizeApproximate);
                                entry.put("bitrateKbps", format.bitrateKbps);
                                entry.put("url", format.url);
                                entry.put("hasAudio", format.hasAudio);
                                entry.put("headers", new HashMap<>(format.headers));
                                // The audio stream this video-only format is joined with, and the
                                // headers its request needs. Empty when the site found none it can
                                // be joined with.
                                entry.put("audioUrl", format.pair == null ? "" : format.pair.url);
                                entry.put("audioMime", format.pair == null ? "" : format.pair.mime);
                                entry.put("audioExtension",
                                        format.pair == null ? "" : format.pair.container);
                                entry.put("audioHeaders", format.pair == null
                                        ? new HashMap<String, String>()
                                        : new HashMap<>(format.pair.headers));
                                formats.add(entry);
                            }
                            payload.put("formats", formats);
                            MAIN.post(new Runnable() {
                                @Override
                                public void run() {
                                    result.success(payload);
                                }
                            });
                        } catch (final SiteFailure failure) {
                            fail(result, failure);
                        } catch (final Throwable t) {
                            fail(result, new SiteFailure(SiteFailure.Cause.NETWORK,
                                    "Something went wrong reading that link. Try again in a moment.",
                                    String.valueOf(t)));
                        }
                    }
                }, "extractor-resolve").start();
                return;
            }
            case "recentDownloads":
                result.success(ExtractorHistory.read(context).toString());
                return;
            default:
                result.notImplemented();
        }
    }

    /**
     * Reports a failure to Flutter. The code is the cause, so the app can pick its own words; the
     * message is the sentence written for a person, never a developer string.
     */
    private static void fail(MethodChannel.Result result, final SiteFailure failure) {
        final String code = failure.cause.name();
        final String message = failure.sentence;
        MAIN.post(new Runnable() {
            @Override
            public void run() {
                result.error(code, message, null);
            }
        });
    }

    /** The kind the Flutter side maps to its own format flags. */
    private static String kindOf(Kind kind) {
        if (kind == Kind.AUDIO) {
            return "audio";
        }
        if (kind == Kind.IMAGE) {
            return "image";
        }
        return "video";
    }
}
