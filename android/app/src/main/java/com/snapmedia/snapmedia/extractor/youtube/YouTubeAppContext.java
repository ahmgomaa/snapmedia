package com.snapmedia.snapmedia.extractor.youtube;

import android.content.Context;

/**
 * The application Context the hidden WebView needs.
 *
 * The extractor interface ({@code SiteExtractor.extract(String)}) carries no Context, and this
 * branch does not touch the bridge, the service or the interface that call them, so the Context
 * is looked up instead of passed in. Both lookups are the standard ones: the ActivityThread that
 * every Android process has, then AppGlobals' initial application. Either can be refused by the
 * platform's hidden-API policy; when both are refused {@link #get()} returns null and the caller
 * skips the token rather than failing the resolution.
 *
 * If the integrator ever passes a Context down to the extractors, delete this class and hand the
 * Context in directly.
 */
public final class YouTubeAppContext {

    private static volatile Context cached;

    private YouTubeAppContext() {
    }

    /** The application Context, or null when this process will not hand one over. */
    public static Context get() {
        Context known = cached;
        if (known != null) {
            return known;
        }
        synchronized (YouTubeAppContext.class) {
            if (cached == null) {
                Context found = fromActivityThread();
                if (found == null) {
                    found = fromAppGlobals();
                }
                if (found != null) {
                    cached = found.getApplicationContext() == null
                            ? found : found.getApplicationContext();
                }
                return cached;
            }
            return cached;
        }
    }

    private static Context fromActivityThread() {
        try {
            Class<?> type = Class.forName("android.app.ActivityThread");
            Object application = type.getMethod("currentApplication").invoke(null);
            if (application instanceof Context) {
                return (Context) application;
            }
        } catch (Throwable ignored) {
            // Refused or absent on this build.
        }
        return null;
    }

    private static Context fromAppGlobals() {
        try {
            Class<?> type = Class.forName("android.app.AppGlobals");
            Object application = type.getMethod("getInitialApplication").invoke(null);
            if (application instanceof Context) {
                return (Context) application;
            }
        } catch (Throwable ignored) {
            // Refused or absent on this build.
        }
        return null;
    }
}
