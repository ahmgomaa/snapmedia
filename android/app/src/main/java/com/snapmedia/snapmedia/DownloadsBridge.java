package com.snapmedia.snapmedia;

import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import android.text.TextUtils;
import android.util.Log;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import io.flutter.plugin.common.EventChannel;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * The Flutter door into the download engine.
 *
 * Flutter never owns a transfer: it asks {@link Downloads} to enqueue, pause,
 * resume, cancel or retry, and reads the queue back. Progress comes from a
 * stream that polls the queue on a background thread and emits only when the
 * snapshot actually changed, so a screen watching it costs one comparison per
 * tick rather than one rebuild.
 */
public final class DownloadsBridge
        implements MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    public static final String CHANNEL = "com.snapmedia.app/downloads";
    public static final String EVENTS = "com.snapmedia.app/downloads/progress";

    private static final String TAG = "SnapMediaDownloadsBridge";
    private static final long TICK_MS = 500L;

    private final Context context;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final ExecutorService worker = Executors.newSingleThreadExecutor(runnable -> {
        Thread thread = new Thread(runnable, "snapmedia-downloads-bridge");
        thread.setDaemon(true);
        return thread;
    });

    private EventChannel.EventSink sink;
    private String lastDigest = "";
    private boolean polling;

    public DownloadsBridge(Context context) {
        this.context = context.getApplicationContext();
    }

    // ---------------------------------------------------------------- method

    @Override
    public void onMethodCall(MethodCall call, MethodChannel.Result result) {
        switch (call.method) {
            case "enqueue": {
                final MediaItem item = itemFrom(call.arguments());
                if (item == null) {
                    result.error("INVALID_ARGS", "a url is required", null);
                    return;
                }
                final Downloads.Result queued = Downloads.enqueue(context, item);
                final Map<String, Object> reply = new HashMap<>();
                reply.put("id", queued.id);
                reply.put("error", queued.error);
                reply.put("task", queued.task == null ? null : taskMap(queued.task));
                result.success(reply);
                return;
            }
            case "pause":
                Downloads.pause(context, id(call));
                result.success(true);
                return;
            case "resume":
                Downloads.resume(context, id(call));
                result.success(true);
                return;
            case "cancel":
                Downloads.cancel(context, id(call));
                result.success(true);
                return;
            case "retry":
                Downloads.retry(context, id(call));
                result.success(true);
                return;
            case "resumeAll":
                Downloads.resumeAll(context);
                result.success(true);
                return;
            case "remove":
                Downloads.remove(context, id(call));
                result.success(true);
                return;
            case "tasks": {
                worker.execute(() -> {
                    final List<Map<String, Object>> tasks = new ArrayList<>();
                    try {
                        for (DownloadTask task : Downloads.tasks(context)) {
                            tasks.add(taskMap(task));
                        }
                    } catch (Throwable t) {
                        Log.e(TAG, "could not read the queue", t);
                    }
                    main.post(() -> result.success(tasks));
                });
                return;
            }
            case "task": {
                final String taskId = id(call);
                worker.execute(() -> {
                    Map<String, Object> map = null;
                    try {
                        final DownloadTask task = Downloads.task(context, taskId);
                        if (task != null) map = taskMap(task);
                    } catch (Throwable t) {
                        Log.e(TAG, "could not read one task", t);
                    }
                    final Map<String, Object> reply = map;
                    main.post(() -> result.success(reply));
                });
                return;
            }
            default:
                result.notImplemented();
        }
    }

    private static String id(MethodCall call) {
        final Object id = call.argument("id");
        return id == null ? "" : id.toString();
    }

    /**
     * Flutter sends the format it picked as a map; everything the engine needs
     * to fetch it, including the audio stream when the file has to be joined,
     * is in there.
     */
    private static MediaItem itemFrom(Object arguments) {
        if (!(arguments instanceof Map)) return null;
        final Map<?, ?> map = (Map<?, ?>) arguments;
        final String url = str(map.get("url"));
        if (TextUtils.isEmpty(url)) return null;

        final MediaItem item = new MediaItem(
                url,
                str(map.get("pageUrl")),
                str(map.get("title")),
                str(map.get("mime")),
                str(map.get("extension")),
                intOf(map.get("kind"), MediaItem.KIND_OTHER),
                intOf(map.get("width"), 0),
                intOf(map.get("height"), 0),
                (long) intOf(map.get("sizeHint"), 0),
                str(map.get("origin")),
                emptyToNull(map.get("formatSelector")),
                boolOf(map.get("extractor")));
        item.headers.putAll(stringMap(map.get("headers")));
        // A video-only stream plus the audio stream to join onto it: the engine
        // fetches both and muxes them into one file with sound.
        final String audioUrl = str(map.get("audioUrl"));
        if (!TextUtils.isEmpty(audioUrl)) {
            item.audioUrl = audioUrl;
            item.audioMime = str(map.get("audioMime"));
            item.audioExtension = str(map.get("audioExtension"));
            item.audioHeaders.putAll(stringMap(map.get("audioHeaders")));
        }
        return item;
    }

    private static Map<String, Object> taskMap(DownloadTask task) {
        final Map<String, Object> map = new HashMap<>();
        map.put("id", task.id);
        map.put("url", task.url);
        map.put("pageUrl", task.pageUrl);
        map.put("title", task.title);
        map.put("mime", task.mime);
        map.put("extension", task.extension);
        map.put("fileName", task.fileName);
        map.put("state", task.state);
        map.put("totalBytes", task.totalBytes);
        map.put("doneBytes", task.doneBytes);
        map.put("savedPath", task.savedPath);
        map.put("savedUri", task.savedUri);
        map.put("errorCode", task.errorCode);
        map.put("errorMessage", task.errorMessage);
        map.put("bytesPerSecond", task.bytesPerSecond);
        map.put("attempts", task.attempts);
        map.put("createdAt", task.createdAt);
        map.put("updatedAt", task.updatedAt);
        return map;
    }

    private static String digest(List<Map<String, Object>> tasks) {
        final StringBuilder sb = new StringBuilder(tasks.size() * 64);
        for (Map<String, Object> task : tasks) {
            sb.append(task.get("id")).append(':')
                    .append(task.get("state")).append(':')
                    .append(task.get("doneBytes")).append(':')
                    .append(task.get("totalBytes")).append(':')
                    .append(task.get("errorCode")).append(';');
        }
        return sb.toString();
    }

    // ---------------------------------------------------------------- stream

    @Override
    public void onListen(Object arguments, EventChannel.EventSink events) {
        sink = events;
        if (polling) return;
        polling = true;
        main.postDelayed(this::tick, TICK_MS);
    }

    @Override
    public void onCancel(Object arguments) {
        sink = null;
        polling = false;
    }

    private void tick() {
        if (!polling || sink == null) return;
        worker.execute(() -> {
            List<Map<String, Object>> tasks = null;
            String digest = "";
            try {
                final List<DownloadTask> snapshot = Downloads.tasks(context);
                tasks = new ArrayList<>(snapshot.size());
                for (DownloadTask task : snapshot) {
                    tasks.add(taskMap(task));
                }
                digest = digest(tasks);
            } catch (Throwable t) {
                Log.e(TAG, "could not poll the queue", t);
            }
            final List<Map<String, Object>> payload = tasks;
            final String currentDigest = digest;
            main.post(() -> {
                if (polling && sink != null) {
                    if (payload != null && !currentDigest.equals(lastDigest)) {
                        lastDigest = currentDigest;
                        sink.success(payload);
                    }
                    main.postDelayed(this::tick, TICK_MS);
                }
            });
        });
    }

    // ----------------------------------------------------------------- utils

    private static String str(Object value) {
        return value == null ? "" : value.toString();
    }

    private static String emptyToNull(Object value) {
        final String text = str(value);
        return text.isEmpty() ? null : text;
    }

    private static int intOf(Object value, int fallback) {
        if (value instanceof Number) return ((Number) value).intValue();
        if (value == null) return fallback;
        try {
            return (int) Double.parseDouble(value.toString().toLowerCase(Locale.US));
        } catch (NumberFormatException e) {
            return fallback;
        }
    }

    private static boolean boolOf(Object value) {
        if (value instanceof Boolean) return (Boolean) value;
        return value != null && "true".equals(value.toString().toLowerCase(Locale.US));
    }

    private static Map<String, String> stringMap(Object value) {
        final Map<String, String> out = new HashMap<>();
        if (value instanceof Map) {
            for (Map.Entry<?, ?> entry : ((Map<?, ?>) value).entrySet()) {
                if (entry.getKey() == null || entry.getValue() == null) continue;
                out.put(entry.getKey().toString(), entry.getValue().toString());
            }
        }
        return out;
    }
}
