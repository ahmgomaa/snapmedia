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
    /** On mobile data two connections is plenty; four is for an unmetered network. */
    public static final int METERED_CONNECTIONS = 2;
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

    /**
     * shared_preferences on Android stores a Dart int as a Long, so getInt() throws
     * ClassCastException on a value the settings screen wrote. Read the raw object and narrow it.
     */
    private static long readLong(SharedPreferences prefs, String key, long fallback) {
        Object value;
        try {
            value = prefs.getAll().get(key);
        } catch (Exception e) {
            return fallback;
        }
        if (value instanceof Number) {
            return ((Number) value).longValue();
        }
        if (value instanceof String) {
            try {
                return Long.parseLong(((String) value).trim());
            } catch (NumberFormatException e) {
                return fallback;
            }
        }
        return fallback;
    }

    private static boolean readBoolean(SharedPreferences prefs, String key, boolean fallback) {
        Object value;
        try {
            value = prefs.getAll().get(key);
        } catch (Exception e) {
            return fallback;
        }
        if (value instanceof Boolean) {
            return (Boolean) value;
        }
        if (value instanceof String) {
            return "true".equalsIgnoreCase(((String) value).trim());
        }
        if (value instanceof Number) {
            return ((Number) value).longValue() != 0L;
        }
        return fallback;
    }

    /** Parallel connections per file, 1 to 6. Servers without Range support get one. */
    public static int connections(Context context) {
        long value = readLong(prefs(context), KEY_CONNECTIONS, DEFAULT_CONNECTIONS);
        return (int) Math.max(1, Math.min(MAX_CONNECTIONS, value));
    }

    /** True when the active connection is mobile data (or the user marked it metered). */
    public static boolean isMetered(Context context) {
        try {
            android.net.ConnectivityManager manager =
                    (android.net.ConnectivityManager) context.getApplicationContext()
                            .getSystemService(Context.CONNECTIVITY_SERVICE);
            if (manager == null) {
                return false;
            }
            android.net.Network network = manager.getActiveNetwork();
            if (network == null) {
                return false;
            }
            android.net.NetworkCapabilities capabilities =
                    manager.getNetworkCapabilities(network);
            return capabilities != null
                    && !capabilities.hasCapability(
                    android.net.NetworkCapabilities.NET_CAPABILITY_NOT_METERED);
        } catch (Exception e) {
            return false;
        }
    }

    /** True when the user picked a connection count instead of living with the default. */
    public static boolean hasCustomConnections(Context context) {
        return prefs(context).contains(KEY_CONNECTIONS);
    }

    public static void setConnections(Context context, int value) {
        prefs(context).edit().putInt(KEY_CONNECTIONS,
                Math.max(1, Math.min(MAX_CONNECTIONS, value))).apply();
    }

    /** How many files transfer at the same time, 1 to 4. The settings screen offers the same range. */
    public static int maxConcurrent(Context context) {
        long value = readLong(flutterPrefs(context),
                FLUTTER_PREFIX + KEY_MAX_CONCURRENT, Long.MIN_VALUE);
        if (value == Long.MIN_VALUE) {
            value = readLong(prefs(context), KEY_MAX_CONCURRENT, DEFAULT_MAX_CONCURRENT);
        }
        return (int) Math.max(1, Math.min(MAX_CONCURRENT, value));
    }

    public static void setMaxConcurrent(Context context, int value) {
        prefs(context).edit().putInt(KEY_MAX_CONCURRENT,
                Math.max(1, Math.min(MAX_CONCURRENT, value))).apply();
    }

    /** When true, a download waits for an unmetered network instead of using mobile data. */
    public static boolean wifiOnly(Context context) {
        SharedPreferences flutter = flutterPrefs(context);
        if (flutter.contains(FLUTTER_PREFIX + KEY_WIFI_ONLY)) {
            return readBoolean(flutter, FLUTTER_PREFIX + KEY_WIFI_ONLY, false);
        }
        return readBoolean(prefs(context), KEY_WIFI_ONLY, false);
    }

    public static void setWifiOnly(Context context, boolean value) {
        prefs(context).edit().putBoolean(KEY_WIFI_ONLY, value).apply();
    }

    /** Kilobytes per second, 0 for unlimited. Matches the "KB/s" and "MB/s" labels on the screen. */
    public static int speedLimitKbps(Context context) {
        long value = readLong(flutterPrefs(context),
                FLUTTER_PREFIX + KEY_SPEED_LIMIT, Long.MIN_VALUE);
        if (value == Long.MIN_VALUE) {
            value = readLong(prefs(context), KEY_SPEED_LIMIT, DEFAULT_SPEED_LIMIT_KBPS);
        }
        return (int) Math.max(0, Math.min(Integer.MAX_VALUE, value));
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
