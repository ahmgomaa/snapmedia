package com.snapmedia.snapmedia;

/**
 * Where a transfer stopped, said in terms a person can read and copy.
 *
 * A failed download used to arrive at the card as one generic line, which told the user nothing and
 * left no way to tell a refused segment from a full disk. Every failure now names its stage, the
 * HTTP status or exception that stopped it, and the host that answered - the three facts that
 * separate "the site refused us" from "the connection dropped" from "the phone has no room".
 *
 * {@link TransferLog} keeps the same line, and the retries before it, on the device.
 */
public final class TransferDiagnostic {

    private static final int MAX_DETAIL = 160;

    /** The stages a transfer can stop in, each already phrased for a sentence. */
    public static final String STAGE_PLAYLIST = "the playlist";
    public static final String STAGE_VARIANT = "the chosen playlist";
    public static final String STAGE_INIT = "the init segment";
    public static final String STAGE_SEGMENT = "segment";
    public static final String STAGE_SAVING = "saving the file";
    public static final String STAGE_FILE = "the file";

    private TransferDiagnostic() {
    }

    /** The host of a URL, with no path, query or credentials: safe to show and to keep. */
    public static String hostOf(String url) {
        if (url == null) {
            return "";
        }
        String value = url.trim();
        if (value.isEmpty()) {
            return "";
        }
        int scheme = value.indexOf("://");
        if (scheme >= 0) {
            value = value.substring(scheme + 3);
        }
        // Credentials sit before the host; an '@' inside the path or the query is not one.
        int at = value.indexOf('@');
        int firstSlash = value.indexOf('/');
        if (at >= 0 && (firstSlash < 0 || at < firstSlash)) {
            value = value.substring(at + 1);
        }
        int stop = value.length();
        for (int i = 0; i < value.length(); i++) {
            char c = value.charAt(i);
            if (c == '/' || c == '?' || c == '#') {
                stop = i;
                break;
            }
        }
        value = value.substring(0, stop);
        int colon = value.indexOf(':');
        if (colon > 0) {
            String port = value.substring(colon + 1);
            boolean digits = !port.isEmpty();
            for (int i = 0; i < port.length(); i++) {
                if (!Character.isDigit(port.charAt(i))) {
                    digits = false;
                    break;
                }
            }
            if (digits) {
                value = value.substring(0, colon);
            }
        }
        return value;
    }

    /** "segment 12 of 181", or the stage's own phrase when it is not a numbered segment. */
    public static String where(String stage, int index, int total) {
        String label = stage == null ? "" : stage;
        if (STAGE_SEGMENT.equals(label)) {
            if (total > 0) {
                return "segment " + index + " of " + total;
            }
            return index > 0 ? "segment " + index : "a segment";
        }
        return label.isEmpty() ? "the transfer" : label;
    }

    /** "HTTP 403 from host", "SocketTimeoutException from host", "IOException (no space left)". */
    public static String what(int status, String host, Throwable error) {
        StringBuilder text = new StringBuilder();
        if (status > 0) {
            text.append("HTTP ").append(status);
        } else if (error != null) {
            text.append(error.getClass().getSimpleName());
        }
        if (host != null && !host.isEmpty()) {
            if (text.length() > 0) {
                text.append(" from ");
            }
            text.append(host);
        }
        String detail = clean(error == null ? "" : error.getMessage());
        if (!detail.isEmpty() && !detail.startsWith("HTTP ")) {
            text.append(text.length() > 0 ? " (" : "(").append(detail).append(')');
        }
        return text.length() == 0 ? "an unknown error" : text.toString();
    }

    /** One line: "segment 12 of 181: HTTP 403 from rr4---sn-abc.googlevideo.com". */
    public static String describe(String stage, int index, int total, int status, String host,
                                  Throwable error) {
        return where(stage, index, total) + ": " + what(status, host, error);
    }

    /**
     * True when an exception is the HTTP stack's own "Canceled" - the request was torn down from
     * under it, by us or by the platform - rather than the site refusing or the network dropping.
     */
    public static boolean isCancellation(String message) {
        String value = message == null ? "" : message.trim().toLowerCase(java.util.Locale.US);
        return value.equals("canceled") || value.equals("cancelled")
                || value.equals("call canceled") || value.startsWith("canceled ")
                || value.startsWith("cancelled ");
    }

    /**
     * How long to wait before trying a segment again. A refusal that will not change (403) never
     * reaches here; a busy or throttling host answers 429 or 5xx and needs room to recover.
     */
    public static long backoffMillis(int failures, int status) {
        long base = status == 429 || status >= 500 ? 2000L : 500L;
        long wait = base * Math.max(1, failures);
        return Math.min(wait, 15000L);
    }

    /** Keeps the technical tail to one line and a readable length. */
    static String clean(String message) {
        if (message == null) {
            return "";
        }
        String value = message.replace('\n', ' ').replace('\r', ' ').trim();
        if (value.length() > MAX_DETAIL) {
            value = value.substring(0, MAX_DETAIL) + "...";
        }
        return value;
    }
}
