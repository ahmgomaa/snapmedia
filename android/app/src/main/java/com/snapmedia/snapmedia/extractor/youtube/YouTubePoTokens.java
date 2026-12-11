package com.snapmedia.snapmedia.extractor.youtube;

import com.snapmedia.snapmedia.extractor.PoTokenStore;

/**
 * Decides when it is worth minting a token and keeps the result in {@link PoTokenStore}.
 *
 * Minting costs a WebView, two network calls and a few hundred milliseconds of BotGuard, so it
 * happens at most once every few minutes per session and only when the tokenless clients have
 * already been refused.
 */
public final class YouTubePoTokens {

    private static final long RETRY_AFTER_FAILURE_MS = 5L * 60L * 1000L;

    private static long lastFailureAt;

    private YouTubePoTokens() {
    }

    /**
     * Ensures a token bound to {@code videoId} is in the store, minting one if needed.
     *
     * @return true when a token for this video is available afterwards.
     */
    public static boolean ensure(String videoId, String visitorData) {
        if (videoId == null || videoId.length() == 0) {
            return false;
        }
        if (PoTokenStore.videoToken(videoId).length() > 0) {
            return true;
        }
        synchronized (YouTubePoTokens.class) {
            if (PoTokenStore.videoToken(videoId).length() > 0) {
                return true;
            }
            if (lastFailureAt > 0
                    && System.currentTimeMillis() - lastFailureAt < RETRY_AFTER_FAILURE_MS) {
                return false;
            }
            PoTokenStore.setVisitorData(visitorData);
            PoTokenWebView.Minted minted = PoTokenWebView.mint(videoId, visitorData);
            if (minted == null) {
                lastFailureAt = System.currentTimeMillis();
                return false;
            }
            PoTokenStore.setVideoToken(videoId, minted.videoToken);
            PoTokenStore.setVisitorToken(minted.visitorToken);
            lastFailureAt = 0L;
            return PoTokenStore.videoToken(videoId).length() > 0;
        }
    }

    /** True when the last mint attempt failed recently, so a caller can say why it did not try. */
    public static boolean cooling() {
        return lastFailureAt > 0
                && System.currentTimeMillis() - lastFailureAt < RETRY_AFTER_FAILURE_MS;
    }
}
