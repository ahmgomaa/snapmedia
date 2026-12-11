package com.snapmedia.snapmedia;

import android.content.Context;
import android.content.SharedPreferences;
import android.util.Log;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Small persistent log of downloads, so the Flutter downloads list can pick them up.
 *
 * The list is parsed once and kept in memory; every change rewrites it on a background thread.
 * The previous version read, rebuilt and re-serialised up to 200 entries on the calling thread,
 * which meant a share-sheet click paid a JSON round trip before anything happened.
 */
public final class ExtractorHistory {

    private static final String TAG = "SnapMediaHistory";
    private static final String PREFS = "snapmedia_extractor";
    private static final String KEY = "history";
    private static final int MAX = 200;
    private static final Object LOCK = new Object();

    private static final ExecutorService WRITER =
            Executors.newSingleThreadExecutor(runnable -> {
                Thread thread = new Thread(runnable, "snapmedia-history");
                thread.setDaemon(true);
                return thread;
            });

    private static Context appContext;
    private static JSONArray cache;
    private static boolean writePending;
    /** A change arrived while a write was in flight; the writer loops once more for it. */
    private static boolean dirty;

    private ExtractorHistory() {
    }

    private static SharedPreferences prefs(Context context) {
        return context.getApplicationContext().getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    private static JSONArray cacheLocked(Context context) {
        if (appContext == null) {
            appContext = context.getApplicationContext();
        }
        if (cache != null) {
            return cache;
        }
        String raw = prefs(context).getString(KEY, "");
        if (raw == null || raw.length() == 0) {
            cache = new JSONArray();
            return cache;
        }
        try {
            cache = new JSONArray(raw);
        } catch (JSONException e) {
            cache = new JSONArray();
        }
        return cache;
    }

    public static void add(Context context, String id, String title, String pageUrl,
                           String url, String mime, String status) {
        synchronized (LOCK) {
            JSONArray array = cacheLocked(context);
            JSONObject entry = new JSONObject();
            try {
                entry.put("id", id);
                entry.put("title", title == null ? "" : title);
                entry.put("pageUrl", pageUrl == null ? "" : pageUrl);
                entry.put("url", url == null ? "" : url);
                entry.put("mime", mime == null ? "" : mime);
                entry.put("status", status == null ? "" : status);
                entry.put("path", "");
                entry.put("sizeBytes", 0);
                entry.put("doneBytes", 0);
                entry.put("totalBytes", 0);
                entry.put("percent", 0);
                entry.put("speedBytesPerSec", 0);
                entry.put("createdAt", System.currentTimeMillis());
            } catch (JSONException ignored) {
                return;
            }
            JSONArray next = new JSONArray();
            next.put(entry);
            for (int i = 0; i < array.length() && i < MAX; i++) {
                JSONObject existing = array.optJSONObject(i);
                if (existing != null) {
                    next.put(existing);
                }
            }
            cache = next;
            scheduleWriteLocked();
        }
    }

    /** Updates a running entry with its progress. Unknown ids are ignored, not created. */
    public static void progress(Context context, String id, long doneBytes, long totalBytes,
                                String status, long bytesPerSecond) {
        if (id == null) {
            return;
        }
        synchronized (LOCK) {
            JSONArray array = cacheLocked(context);
            for (int i = 0; i < array.length(); i++) {
                JSONObject entry = array.optJSONObject(i);
                if (entry == null || !id.equals(entry.optString("id"))) {
                    continue;
                }
                try {
                    entry.put("status", status == null ? "" : status);
                    entry.put("doneBytes", doneBytes);
                    entry.put("totalBytes", totalBytes);
                    entry.put("speedBytesPerSec", bytesPerSecond);
                    int percent = 0;
                    if (totalBytes > 0) {
                        percent = (int) Math.min(100, (doneBytes * 100L) / totalBytes);
                    }
                    entry.put("percent", percent);
                    entry.put("updatedAt", System.currentTimeMillis());
                } catch (JSONException ignored) {
                }
                // Progress is display state: the list is read from memory while the app runs, so
                // serialising 200 entries every couple of seconds would buy nothing. The write
                // happens on add(), finish() and the periodic flush in the service.
                return;
            }
        }
    }

    public static void finish(Context context, String id, String path, long sizeBytes,
                              String status) {
        if (id == null) {
            return;
        }
        synchronized (LOCK) {
            JSONArray array = cacheLocked(context);
            for (int i = 0; i < array.length(); i++) {
                JSONObject entry = array.optJSONObject(i);
                if (entry == null || !id.equals(entry.optString("id"))) {
                    continue;
                }
                try {
                    entry.put("path", path == null ? "" : path);
                    entry.put("sizeBytes", sizeBytes);
                    entry.put("status", status == null ? "" : status);
                    entry.put("finishedAt", System.currentTimeMillis());
                    if ("done".equals(status)) {
                        entry.put("percent", 100);
                        entry.put("doneBytes", sizeBytes);
                        entry.put("speedBytesPerSec", 0);
                    }
                } catch (JSONException ignored) {
                }
                scheduleWriteLocked();
                return;
            }
        }
    }

    /** The whole list. Returns the in-memory copy, so callers must not mutate it. */
    public static JSONArray read(Context context) {
        synchronized (LOCK) {
            return cacheLocked(context);
        }
    }

    private static void scheduleWriteLocked() {
        if (appContext == null) {
            return;
        }
        dirty = true;
        if (writePending) {
            // The writer is busy; it will pick this change up before it finishes.
            return;
        }
        writePending = true;
        final Context context = appContext;
        WRITER.execute(() -> writeLoop(context));
    }

    /**
     * Writes until nothing is dirty. The old version dropped any change that landed while a write
     * was in flight, which lost the final "done" state of a download.
     */
    private static void writeLoop(Context context) {
        while (true) {
            String body;
            synchronized (LOCK) {
                if (!dirty) {
                    writePending = false;
                    return;
                }
                dirty = false;
                body = cache == null ? "[]" : cache.toString();
            }
            try {
                // commit, not apply: this runs on the writer thread and the last write of a
                // finished download has to be on disk before the process can go away.
                prefs(context).edit().putString(KEY, body).commit();
            } catch (Throwable t) {
                Log.w(TAG, "could not save the download history", t);
            }
        }
    }
}
