package com.snapmedia.snapmedia;

import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import android.text.TextUtils;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import io.flutter.plugin.common.EventChannel;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/** Flutter side of the yt-dlp engine: format listing, download start, and a progress stream. */
public final class ExtractorBridge implements MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    public static final String CHANNEL = "com.snapmedia.app/extractor";
    public static final String EVENTS = "com.snapmedia.app/extractor_progress";

    private static volatile EventChannel.EventSink sink;
    private static final Handler MAIN = new Handler(Looper.getMainLooper());

    private final Context context;

    public ExtractorBridge(Context context) {
        this.context = context.getApplicationContext();
        com.snapmedia.snapmedia.extractor.PoTokenStore.attach(this.context);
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
                map.put("extractors", com.snapmedia.snapmedia.extractor.ExtractorRegistry.names());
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
                        try {
                            com.snapmedia.snapmedia.extractor.SiteExtractor site =
                                    com.snapmedia.snapmedia.extractor.ExtractorRegistry.find(url);
                            if (site == null) {
                                MAIN.post(new Runnable() {
                                    @Override
                                    public void run() {
                                        result.error("NO_EXTRACTOR", "no extractor for that site", null);
                                    }
                                });
                                return;
                            }
                            final com.snapmedia.snapmedia.extractor.VideoResult found = site.extract(url);
                            final Map<String, Object> payload = new HashMap<>();
                            payload.put("title", found.title);
                            payload.put("author", found.author);
                            payload.put("thumbnailUrl", found.thumbnailUrl);
                            payload.put("durationSeconds", found.durationSeconds);
                            payload.put("site", found.site);
                            payload.put("logLine", found.logLine);
                            List<Map<String, Object>> formats = new ArrayList<>();
                            for (com.snapmedia.snapmedia.extractor.SiteFormat format : found.formats) {
                                Map<String, Object> entry = new HashMap<>();
                                entry.put("label", format.label());
                                entry.put("quality", format.quality);
                                entry.put("container", format.extension);
                                entry.put("mime", format.mime);
                                // The Dart side decides audio/image/video from this
                                // string alone, so an image must never arrive as
                                // "video" and be offered as a playable stream.
                                entry.put("kind", kindOf(format.kind));
                                entry.put("height", format.height);
                                entry.put("width", format.width);
                                entry.put("sizeBytes", format.sizeBytes);
                                entry.put("bitrateKbps", format.bitrateKbps);
                                entry.put("url", format.url);
                                entry.put("hasAudio", format.hasAudio);
                                entry.put("headers", format.headers);
                                // The audio stream this video-only format should be muxed with,
                                // and the headers its request needs. Empty when the extractor
                                // could not find one it can be joined with.
                                entry.put("audioUrl", format.audioUrl);
                                entry.put("audioMime", format.audioMime);
                                entry.put("audioExtension", format.audioExtension);
                                entry.put("audioHeaders", format.audioHeaders);
                                formats.add(entry);
                            }
                            payload.put("formats", formats);
                            MAIN.post(new Runnable() {
                                @Override
                                public void run() {
                                    result.success(payload);
                                }
                            });
                        } catch (final Throwable t) {
                            final String message = t.getMessage() == null
                                    ? "could not read that link" : t.getMessage();
                            MAIN.post(new Runnable() {
                                @Override
                                public void run() {
                                    result.error("EXTRACT_FAILED", message, null);
                                }
                            });
                        }
                    }
                }, "extractor-resolve").start();
                return;
            }
            case "recentDownloads":
                result.success(ExtractorHistory.read(context).toString());
                return;
            case "openPicker": {
                String link = call.argument("url");
                if (TextUtils.isEmpty(link)) {
                    result.error("INVALID_ARGS", "url is required", null);
                    return;
                }
                ShareReceiverActivity.open(context, link);
                result.success(true);
                return;
            }
            default:
                result.notImplemented();
        }
    }

    /** The kind the Flutter side maps to its own format flags. */
    private static String kindOf(int kind) {
        if (kind == com.snapmedia.snapmedia.extractor.SiteFormat.AUDIO) {
            return "audio";
        }
        if (kind == com.snapmedia.snapmedia.extractor.SiteFormat.IMAGE) {
            return "image";
        }
        return "video";
    }

    @SuppressWarnings("unused")
    private static String kindName(int kind) {
        if (kind == com.snapmedia.snapmedia.extractor.SiteFormat.AUDIO) {
            return "audio";
        }
        if (kind == com.snapmedia.snapmedia.extractor.SiteFormat.IMAGE) {
            return "image";
        }
        return "video";
    }

    @SuppressWarnings("unused")
    private static Map<String, Object> toMap(MediaItem item) {
        Map<String, Object> map = new HashMap<>();
        map.put("label", item.metaLine());
        map.put("quality", item.qualityLabel());
        map.put("container", item.extension == null ? "" : item.extension);
        map.put("mime", item.mime == null ? "" : item.mime);
        map.put("selector", item.formatSelector == null ? "" : item.formatSelector);
        map.put("kind", item.kindLabel());
        map.put("height", item.height);
        map.put("width", item.width);
        map.put("sizeBytes", item.sizeHint);
        map.put("title", item.title == null ? "" : item.title);
        map.put("url", item.url == null ? "" : item.url);
        map.put("pageUrl", item.pageUrl == null ? "" : item.pageUrl);
        return map;
    }
}
