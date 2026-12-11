package com.snapmedia.snapmedia;

import android.content.Context;
import android.content.SharedPreferences;

/**
 * The knobs the download engine reads: parallel connections per file, how many files run at once,
 * Wi-Fi only, and the speed limit.
 *
 * The values are shared with the Flutter settings screen, which writes them through
 * shared_preferences. Android stores those under {@code FlutterSharedPreferences} with a
 * {@code flutter.} prefix, so the engine reads the same keys the settings screen writes instead of
 * keeping a second copy that can drift. Its own preferences file is the fallback for a native
 * caller (or a test) that never opened the Flutter screen.
 */
public final class DownloadSettings {

    public static final String PREFS = "snapmedia_downloads";
    public static final String FLUTTER_PREFS = "FlutterSharedPreferences";

    public static final String KEY_CONNECTIONS = "connections";
    public static final String KEY_MAX_CONCURRENT = "snapmedia_max_concurrent";
    public static final String KEY_WIFI_ONLY = "snapmedia_wifi_only";
    public static final String KEY_SPEED_LIMIT = "snapmedia_speed_limit_kbps";

    public static final int DEFAULT_CONNECTIONS = 4;
    public static final int MAX_CONNECTIONS = 6;
    public static final int DEFAULT_MAX_CONCURRENT = 2;
    public static final int MAX_CONCURRENT = 4;
    /** 0 means unlimited. */
    public static final int DEFAULT_SPEED_LIMIT_KBPS = 0;

    private static final String FLUTTER_PREFIX = "flutter.";

    private static volatile RateLimiter limiter;
    private static volatile long limiterBytesPerSecond = -1L;

    private DownloadSettings() {
    }

    private static SharedPreferences prefs(Context context) {
        return context.getApplicationContext()
                .getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    private static SharedPreferences flutterPrefs(Context context) {
        return context.getApplicationContext()
                .getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE);
    }

    /** Parallel connections per file, 1 to 6. Servers without Range support get one. */
    public static int connections(Context context) {
        int value = prefs(context).getInt(KEY_CONNECTIONS, DEFAULT_CONNECTIONS);
        return Math.max(1, Math.min(MAX_CONNECTIONS, value));
    }

    public static void setConnections(Context context, int value) {
        prefs(context).edit().putInt(KEY_CONNECTIONS,
                Math.max(1, Math.min(MAX_CONNECTIONS, value))).apply();
    }

    /** How many files transfer at the same time, 1 to 4. The settings screen offers the same range. */
    public static int maxConcurrent(Context context) {
        int value = flutterPrefs(context).getInt(FLUTTER_PREFIX + KEY_MAX_CONCURRENT, -1);
        if (value < 0) {
            value = prefs(context).getInt(KEY_MAX_CONCURRENT, DEFAULT_MAX_CONCURRENT);
        }
        return Math.max(1, Math.min(MAX_CONCURRENT, value));
    }

    public static void setMaxConcurrent(Context context, int value) {
        prefs(context).edit().putInt(KEY_MAX_CONCURRENT,
                Math.max(1, Math.min(MAX_CONCURRENT, value))).apply();
    }

    /** When true, a download waits for an unmetered network instead of using mobile data. */
    public static boolean wifiOnly(Context context) {
        if (flutterPrefs(context).contains(FLUTTER_PREFIX + KEY_WIFI_ONLY)) {
            return flutterPrefs(context).getBoolean(FLUTTER_PREFIX + KEY_WIFI_ONLY, false);
        }
        return prefs(context).getBoolean(KEY_WIFI_ONLY, false);
    }

    public static void setWifiOnly(Context context, boolean value) {
        prefs(context).edit().putBoolean(KEY_WIFI_ONLY, value).apply();
    }

    /** Kilobytes per second, 0 for unlimited. Matches the "KB/s" and "MB/s" labels on the screen. */
    public static int speedLimitKbps(Context context) {
        int value = flutterPrefs(context).getInt(FLUTTER_PREFIX + KEY_SPEED_LIMIT, -1);
        if (value < 0) {
            value = prefs(context).getInt(KEY_SPEED_LIMIT, DEFAULT_SPEED_LIMIT_KBPS);
        }
        return Math.max(0, value);
    }

    public static void setSpeedLimitKbps(Context context, int kbps) {
        prefs(context).edit().putInt(KEY_SPEED_LIMIT, Math.max(0, kbps)).apply();
    }

    /**
     * One bucket for the whole app, so the limit is what the user set rather than that number per
     * connection. Rebuilt when the setting changes.
     */
    public static RateLimiter limiter(Context context) {
        long bytesPerSecond = speedLimitKbps(context) * 1024L;
        RateLimiter current = limiter;
        if (current != null && !current.differsFrom(bytesPerSecond)) {
            return current;
        }
        synchronized (DownloadSettings.class) {
            if (limiter == null || limiter.differsFrom(bytesPerSecond)) {
                limiter = new RateLimiter(bytesPerSecond);
                limiterBytesPerSecond = bytesPerSecond;
            }
            return limiter;
        }
    }

    static long limiterBytesPerSecond() {
        return limiterBytesPerSecond;
    }
}
