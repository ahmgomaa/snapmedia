package com.snapmedia.snapmedia;

import android.content.Context;
import android.content.SharedPreferences;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/** Small persistent log of extractor downloads, so the Flutter downloads list can pick them up. */
public final class ExtractorHistory {

    private static final String PREFS = "snapmedia_extractor";
    private static final String KEY = "history";
    private static final int MAX = 200;

    private ExtractorHistory() {
    }

    private static SharedPreferences prefs(Context context) {
        return context.getApplicationContext().getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    public static synchronized void add(Context context, String id, String title, String pageUrl,
                                       String url, String mime, String status) {
        JSONArray array = read(context);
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
            entry.put("createdAt", System.currentTimeMillis());
        } catch (JSONException ignored) {
            return;
        }
        JSONArray next = new JSONArray();
        next.put(entry);
        for (int i = 0; i < array.length() && i < MAX; i++) {
            try {
                next.put(array.get(i));
            } catch (JSONException ignored) {
            }
        }
        prefs(context).edit().putString(KEY, next.toString()).apply();
    }

    public static synchronized void finish(Context context, String id, String path, long sizeBytes,
                                           String status) {
        JSONArray array = read(context);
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
            } catch (JSONException ignored) {
            }
            prefs(context).edit().putString(KEY, array.toString()).apply();
            return;
        }
    }

    public static synchronized JSONArray read(Context context) {
        String raw = prefs(context).getString(KEY, "");
        if (raw == null || raw.length() == 0) {
            return new JSONArray();
        }
        try {
            return new JSONArray(raw);
        } catch (JSONException e) {
            return new JSONArray();
        }
    }
}
