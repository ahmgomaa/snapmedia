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

    /** "3.2 MB/s", or "" when the transfer has not produced a speed yet. */
    public static String speed(long bytesPerSecond) {
        if (bytesPerSecond <= 0) {
            return "";
        }
        String amount = bytes(bytesPerSecond);
        if (amount.length() == 0) {
            return "";
        }
        return amount + "/s";
    }

    /** "45s", "2m 10s", "1h 4m": short enough for a notification line. */
    public static String eta(long seconds) {
        if (seconds < 0) {
            return "";
        }
        if (seconds < 60) {
            return seconds + "s";
        }
        long minutes = seconds / 60;
        if (minutes < 60) {
            long rest = seconds % 60;
            return rest == 0 ? minutes + "m" : minutes + "m " + rest + "s";
        }
        long hours = minutes / 60;
        long restMinutes = minutes % 60;
        return restMinutes == 0 ? hours + "h" : hours + "h " + restMinutes + "m";
    }

    /** The "1.2 MB of 4.0 MB" part of the notification, or just the count when the size is unknown. */
    public static String transfer(long done, long total) {
        if (total > 0) {
            return bytes(done) + " of " + bytes(total);
        }
        return bytes(done);
    }
}
