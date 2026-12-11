package com.snapmedia.snapmedia;

import android.content.Context;

/**
 * Native flavor: there is no yt-dlp engine in this build. The class exists so the shared code
 * compiles unchanged in both flavors; the site extractors do all the work here.
 */
public final class YtDlpEngine {

    private YtDlpEngine() {
    }

    public static boolean isAvailable() {
        return false;
    }

    public static void initAsync(Context context) {
    }

    public static boolean isReady() {
        return false;
    }

    public static boolean isUpdating() {
        return false;
    }

    public static String initError() {
        return "";
    }

    public static boolean awaitReady(long timeoutMillis) {
        return false;
    }

    /** Never called in this flavor: isAvailable() is false, so the caller skips it. */
    public static java.util.List<MediaItem> formats(String url) throws Exception {
        throw new IllegalStateException("yt-dlp is not compiled into this build");
    }

    public static String friendlyError(Context context, Throwable error) {
        return "The extractor could not read that link.";
    }
}
