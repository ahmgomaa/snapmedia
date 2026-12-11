package com.snapmedia.snapmedia.extractor;

import android.content.Context;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * Holds the proof-of-origin tokens and visitorData minted by the hidden WebView
 * ({@code extractor.youtube.PoTokenWebView}).
 *
 * A token is short-lived and bound to one identifier, so this keeps the visitorData for the
 * session plus the last few video-bound tokens, and drops anything older than the six hours
 * YouTube gives a token. In memory only: nothing here is worth writing to disk.
 */
public final class PoTokenStore {

    private static final long TTL_MS = 6L * 60L * 60L * 1000L;
    private static final int MAX_VIDEO_TOKENS = 8;

    private static volatile Context appContext;

    private static final Object LOCK = new Object();
    private static final Map<String, PoTokenStore.Entry> VIDEO_TOKENS =
            new LinkedHashMap<String, PoTokenStore.Entry>(MAX_VIDEO_TOKENS, 0.75f, true) {
                @Override
                protected boolean removeEldestEntry(Map.Entry<String, PoTokenStore.Entry> eldest) {
                    return size() > MAX_VIDEO_TOKENS;
                }
            };

    private static volatile String visitorData = "";
    private static volatile String visitorToken = "";
    private static volatile long visitorTokenAt;

    private PoTokenStore() {
    }

    /** Handed the application context once at start-up, so the token minter needs no reflection. */
    public static void attach(Context context) {
        if (context != null) {
            appContext = context.getApplicationContext();
        }
    }

    public static Context context() {
        return appContext;
    }

    /** Kept so an existing caller can still hand over a token and visitorData in one go. */
    public static void set(String poToken, String visitor) {
        if (visitor != null && visitor.length() > 0) {
            visitorData = visitor;
        }
        if (poToken != null && poToken.length() > 0) {
            visitorToken = poToken;
            visitorTokenAt = System.currentTimeMillis();
        }
    }

    public static String visitorData() {
        return visitorData;
    }

    public static void setVisitorData(String visitor) {
        if (visitor != null && visitor.length() > 0) {
            visitorData = visitor;
        }
    }

    public static String videoToken(String videoId) {
        if (videoId == null) {
            return "";
        }
        synchronized (LOCK) {
            Entry entry = VIDEO_TOKENS.get(videoId);
            if (entry == null) {
                return "";
            }
            if (System.currentTimeMillis() - entry.at > TTL_MS) {
                VIDEO_TOKENS.remove(videoId);
                return "";
            }
            return entry.token;
        }
    }

    public static void setVideoToken(String videoId, String token) {
        if (videoId == null || videoId.length() == 0 || token == null || token.length() == 0) {
            return;
        }
        synchronized (LOCK) {
            VIDEO_TOKENS.put(videoId, new Entry(token, System.currentTimeMillis()));
        }
    }

    /** The token bound to the visitorData, which is the one the media URLs want. */
    public static String visitorToken() {
        String token = visitorToken;
        if (token.length() == 0) {
            return "";
        }
        if (System.currentTimeMillis() - visitorTokenAt > TTL_MS) {
            visitorToken = "";
            return "";
        }
        return token;
    }

    public static void setVisitorToken(String token) {
        if (token != null && token.length() > 0) {
            visitorToken = token;
            visitorTokenAt = System.currentTimeMillis();
        }
    }

    private static final class Entry {
        final String token;
        final long at;

        Entry(String token, long at) {
            this.token = token;
            this.at = at;
        }
    }
}
