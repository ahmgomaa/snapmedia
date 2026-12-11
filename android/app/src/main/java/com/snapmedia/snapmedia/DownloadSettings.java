package com.snapmedia.snapmedia;

import android.content.Context;
import android.content.SharedPreferences;

/**
 * The knobs the download engine reads. Kept in its own preferences file so the Flutter settings
 * screen can write the same values later without a channel round trip.
 */
public final class DownloadSettings {

    public static final String PREFS = "snapmedia_downloads";
    public static final String KEY_CONNECTIONS = "connections";
    public static final int DEFAULT_CONNECTIONS = 4;
    public static final int MAX_CONNECTIONS = 6;

    private DownloadSettings() {
    }

    private static SharedPreferences prefs(Context context) {
        return context.getApplicationContext()
                .getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    /** Parallel connections per file, 1 to 6. Servers without Range support get one. */
    public static int connections(Context context) {
        int value = prefs(context).getInt(KEY_CONNECTIONS, DEFAULT_CONNECTIONS);
        if (value < 1) {
            return 1;
        }
        return Math.min(MAX_CONNECTIONS, value);
    }

    public static void setConnections(Context context, int value) {
        int clamped = Math.max(1, Math.min(MAX_CONNECTIONS, value));
        prefs(context).edit().putInt(KEY_CONNECTIONS, clamped).apply();
    }
}
