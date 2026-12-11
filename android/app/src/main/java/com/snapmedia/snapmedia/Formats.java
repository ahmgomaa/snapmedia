package com.snapmedia.snapmedia;

import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

/** Small formatting helpers shared by the lists. */
public final class Formats {

    private Formats() {
    }

    public static String bytes(long bytes) {
        if (bytes <= 0) {
            return "";
        }
        if (bytes < 1024) {
            return bytes + " B";
        }
        double kb = bytes / 1024.0;
        if (kb < 1024) {
            return String.format(Locale.US, "%.0f KB", kb);
        }
        double mb = kb / 1024.0;
        if (mb < 1024) {
            return String.format(Locale.US, "%.1f MB", mb);
        }
        return String.format(Locale.US, "%.2f GB", mb / 1024.0);
    }

    public static String date(long millis) {
        if (millis <= 0) {
            return "";
        }
        return new SimpleDateFormat("d MMM yyyy, HH:mm", Locale.US).format(new Date(millis));
    }

    public static String percent(long done, long total) {
        if (total <= 0) {
            return "";
        }
        int pct = (int) Math.min(100, (done * 100) / total);
        return pct + "%";
    }
}
