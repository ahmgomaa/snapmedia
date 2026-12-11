package com.snapmedia.snapmedia;

import java.util.Locale;

/** Reads the few HTTP headers the resume path depends on. Pure string parsing, JVM tested. */
public final class HttpRange {

    private HttpRange() {
    }

    /**
     * Total size from a {@code Content-Range: bytes 0-0/12345} header, or -1 when the header is
     * missing, malformed, or says the size is unknown ("*").
     */
    public static long totalFromContentRange(String header) {
        if (header == null) {
            return -1L;
        }
        String value = header.trim();
        int slash = value.lastIndexOf('/');
        if (slash < 0 || slash == value.length() - 1) {
            return -1L;
        }
        String total = value.substring(slash + 1).trim();
        if ("*".equals(total)) {
            return -1L;
        }
        try {
            long parsed = Long.parseLong(total);
            return parsed > 0 ? parsed : -1L;
        } catch (NumberFormatException e) {
            return -1L;
        }
    }

    /** First byte of the range a 206 response describes, or -1 when it cannot be read. */
    public static long startFromContentRange(String header) {
        if (header == null) {
            return -1L;
        }
        String value = header.trim().toLowerCase(Locale.US);
        int space = value.indexOf(' ');
        if (space < 0) {
            return -1L;
        }
        String range = value.substring(space + 1).trim();
        int dash = range.indexOf('-');
        if (dash <= 0) {
            return -1L;
        }
        try {
            return Long.parseLong(range.substring(0, dash).trim());
        } catch (NumberFormatException e) {
            return -1L;
        }
    }

    /**
     * Whether a response is a real partial answer to the range we asked for. A 200 means the
     * server sent the whole file, which would overwrite the wrong offsets.
     */
    public static boolean isPartial(int statusCode, String contentRange) {
        return statusCode == 206 && totalFromContentRange(contentRange) != -1L;
    }

    public static boolean acceptsRanges(String acceptRangesHeader) {
        if (acceptRangesHeader == null) {
            return false;
        }
        String value = acceptRangesHeader.trim().toLowerCase(Locale.US);
        return value.contains("bytes");
    }

    /**
     * True when the URL itself carries a {@code range=} query parameter. Google's media URLs for a
     * DASH segment do: the URL serves one fixed byte range, and asking for a different one with a
     * Range header is refused with a 403. Those URLs have to be fetched as they are.
     */
    public static boolean hasFixedRange(String url) {
        if (url == null || url.length() == 0) {
            return false;
        }
        int query = url.indexOf('?');
        if (query < 0) {
            return false;
        }
        String search = url.substring(query + 1).toLowerCase(Locale.US);
        return search.contains("range=") || search.contains("&range=");
    }

    public static String header(long from, long to) {
        if (to < 0) {
            return "bytes=" + from + "-";
        }
        return "bytes=" + from + "-" + to;
    }
}
