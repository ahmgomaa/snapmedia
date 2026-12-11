package com.snapmedia.snapmedia;

import android.content.Context;
import android.text.TextUtils;

/**
 * The reasons a download can stop, and the sentence the user reads about it. A failed download
 * used to show nothing but "Could not start the download"; every failure now carries a code the
 * UI can act on and a message that says what happened.
 */
public final class DownloadError {

    public static final String NONE = "";
    public static final String NETWORK = "network";
    public static final String HTTP = "http";
    public static final String NO_SPACE = "no_space";
    public static final String PERMISSION = "permission";
    public static final String DISK = "disk";
    public static final String SOURCE = "source";
    public static final String FORBIDDEN = "forbidden";
    public static final String PUBLISH = "publish";
    /** The two streams cannot be joined by MediaMuxer (VP9/Opus/WebM). */
    /** A stream playlist that could not be read, was empty, or is live. */
    /** The transfer moved no bytes for long enough that something is wrong. */
    public static final String STALL = "stalled";
    /** A request torn down from under the transfer: our own pause or cancel, not the network. */
    public static final String INTERRUPTED = "interrupted";
    /** The server refused the byte range we asked for; the segment restarts from zero. */
    public static final String RANGE_REJECTED = "range_rejected";
    public static final String STREAM_MANIFEST = "stream_manifest";
    public static final String STREAM_EMPTY = "stream_empty";
    public static final String STREAM_LIVE = "stream_live";
    public static final String STREAM_ENCRYPTED = "stream_encrypted";
    public static final String STREAM_UNSUPPORTED = "stream_unsupported";
    public static final String MUX_UNSUPPORTED = "mux_unsupported";
    public static final String MUX_FAILED = "mux_failed";
    public static final String CANCELED = "canceled";
    /** Parked because the download is Wi-Fi only and the connection is metered. */
    public static final String WAITING_WIFI = "waiting_wifi";
    public static final String UNKNOWN = "unknown";

    private DownloadError() {
    }

    /** True when a detail string is an exception's text rather than something a person can use. */
    public static boolean looksTechnical(String detail) {
        if (detail == null) {
            return true;
        }
        String value = detail.toLowerCase(java.util.Locale.US);
        return value.contains("exception") || value.contains("status code of")
                || value.contains("java.") || value.contains("javax.")
                || value.contains("okhttp") || value.contains("dio")
                || value.contains("socket") || value.contains("null pointer");
    }

    /** True for failures that are worth retrying on their own (the network came back). */
    public static boolean isRetryable(String code) {
        return NETWORK.equals(code) || HTTP.equals(code);
    }

    /**
     * The sentence for a transfer that stopped partway, naming where it stopped and what stopped
     * it: "The download failed at segment 12 of 181: HTTP 403 from rr4---sn-abc.googlevideo.com."
     *
     * The second half is the one thing the user can act on, so a failure the app can name never
     * reaches the card as a generic line.
     */
    public static String transfer(Context context, String code, String where, String what) {
        String base = context.getString(R.string.download_error_transfer,
                where == null || where.isEmpty() ? "the transfer" : where,
                what == null || what.isEmpty() ? "an unknown error" : what);
        String action = action(context, code);
        return action.isEmpty() ? base : base + " " + action;
    }

    /** The one step that helps after a given failure, or "" when the failure speaks for itself. */
    public static String action(Context context, String code) {
        if (FORBIDDEN.equals(code)) {
            return context.getString(R.string.download_error_action_refused);
        }
        if (SOURCE.equals(code)) {
            return context.getString(R.string.download_error_action_source);
        }
        if (NO_SPACE.equals(code)) {
            return context.getString(R.string.download_error_action_space);
        }
        if (PERMISSION.equals(code) || DISK.equals(code)) {
            return context.getString(R.string.download_error_action_storage);
        }
        if (INTERRUPTED.equals(code)) {
            return context.getString(R.string.download_error_action_interrupted);
        }
        if (NETWORK.equals(code) || STALL.equals(code) || HTTP.equals(code)) {
            return context.getString(R.string.download_error_action_network);
        }
        if (MUX_UNSUPPORTED.equals(code)) {
            return context.getString(R.string.download_error_action_codec);
        }
        return context.getString(R.string.download_error_action_retry);
    }

    public static String message(Context context, String code, String detail) {
        String extra = detail == null ? "" : detail.trim();
        if (NO_SPACE.equals(code)) {
            return TextUtils.isEmpty(extra)
                    ? context.getString(R.string.download_error_space_short)
                    : extra;
        }
        if (PUBLISH.equals(code)) {
            return TextUtils.isEmpty(extra)
                    ? context.getString(R.string.download_error_publish_short) : extra;
        }
        if (HTTP.equals(code)) {
            return TextUtils.isEmpty(extra)
                    ? context.getString(R.string.download_error_http, "?") : extra;
        }
        if (SOURCE.equals(code)) {
            return context.getString(R.string.download_error_source);
        }
        if (FORBIDDEN.equals(code)) {
            return context.getString(R.string.download_error_forbidden);
        }
        if (PERMISSION.equals(code)) {
            return context.getString(R.string.download_error_permission);
        }
        if (STREAM_ENCRYPTED.equals(code)) {
            return context.getString(R.string.download_error_stream_encrypted);
        }
        if (STREAM_UNSUPPORTED.equals(code)) {
            return TextUtils.isEmpty(extra)
                    ? context.getString(R.string.download_error_stream_ranges) : extra;
        }
        if (INTERRUPTED.equals(code)) {
            // Never the stack's own word for it: "Canceled" says nothing a person can use, and the
            // sentence has to make clear this was not their network.
            return context.getString(R.string.download_error_interrupted);
        }
        if (STALL.equals(code)) {
            return context.getString(R.string.download_error_stalled);
        }
        if (STREAM_LIVE.equals(code)) {
            return context.getString(R.string.download_error_stream_live);
        }
        if (STREAM_EMPTY.equals(code)) {
            return context.getString(R.string.download_error_stream_empty);
        }
        if (STREAM_MANIFEST.equals(code)) {
            return TextUtils.isEmpty(extra)
                    ? context.getString(R.string.download_error_stream_manifest, "?") : extra;
        }
        if (MUX_UNSUPPORTED.equals(code) || MUX_FAILED.equals(code)) {
            return TextUtils.isEmpty(extra)
                    ? context.getString(R.string.download_error_mux_short) : extra;
        }
        if (WAITING_WIFI.equals(code)) {
            return context.getString(R.string.download_error_waiting_wifi);
        }
        if (NETWORK.equals(code)) {
            return context.getString(R.string.download_error_network);
        }
        if (DISK.equals(code)) {
            return context.getString(R.string.download_error_disk, extra);
        }
        // Never put a raw exception into a message a person reads: an HTTP client's own text
        // ("status code of 403", "java.io.IOException") belongs in the log, not the UI.
        return TextUtils.isEmpty(extra) || looksTechnical(extra)
                ? context.getString(R.string.download_error_unknown_short)
                : context.getString(R.string.download_error_unknown, extra);
    }
}
