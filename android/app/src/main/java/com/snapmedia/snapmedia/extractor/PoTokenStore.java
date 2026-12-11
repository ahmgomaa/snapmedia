package com.snapmedia.snapmedia.extractor;

/**
 * Holds the PoToken and visitorData minted by the hidden WebView (PoTokenWebView). Kept in memory
 * only: a token is short-lived and device-bound.
 */
public final class PoTokenStore {

    private static volatile String token = "";
    private static volatile String visitorData = "";
    private static volatile long mintedAt;

    private PoTokenStore() {
    }

    public static void set(String poToken, String visitor) {
        token = poToken == null ? "" : poToken;
        if (visitor != null && visitor.length() > 0) {
            visitorData = visitor;
        }
        mintedAt = System.currentTimeMillis();
    }

    public static String token() {
        if (token.length() == 0) {
            return "";
        }
        // Tokens are good for hours; drop one older than 6 hours rather than send a stale one.
        if (System.currentTimeMillis() - mintedAt > 6L * 60L * 60L * 1000L) {
            token = "";
            return "";
        }
        return token;
    }

    public static String visitorData() {
        return visitorData;
    }
}
