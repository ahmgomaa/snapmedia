package com.snapmedia.snapmedia;

import java.util.ArrayList;
import java.util.List;

/**
 * Splits a file into byte ranges so several connections can pull it at once, and keeps track of
 * how much of each range is already on disk. Pure arithmetic on purpose: the whole resume path
 * depends on it, so it is unit tested on a plain JVM without Android.
 */
public final class SegmentPlan {

    /** Never open a second connection for less than this much data. */
    public static final long MIN_SEGMENT_BYTES = 1024L * 1024L;

    /** One byte range of a file, and how many of its bytes are already written. */
    public static final class Segment {
        public long start;
        /** Last byte of the range, inclusive. -1 when the server did not tell us the size. */
        public long end;
        /** Bytes already written to the part file, counted from {@link #start}. */
        public long done;

        public Segment(long start, long end, long done) {
            this.start = start;
            this.end = end;
            this.done = done;
        }

        public long length() {
            return end < 0 ? -1 : end - start + 1;
        }

        public long remaining() {
            long length = length();
            if (length < 0) {
                return -1;
            }
            return Math.max(0, length - done);
        }

        public boolean complete() {
            long length = length();
            return length >= 0 && done >= length;
        }

        /** First byte this segment still needs, as an absolute file offset. */
        public long nextOffset() {
            return start + done;
        }

        /** The Range header for what is left of this segment, or "" when it is done. */
        public String rangeHeader() {
            if (complete()) {
                return "";
            }
            long from = nextOffset();
            if (end < 0) {
                return "bytes=" + from + "-";
            }
            return "bytes=" + from + "-" + end;
        }
    }

    private SegmentPlan() {
    }

    /**
     * How many connections this file is worth. Small files stay on one connection because the
     * handshake costs more than the parallelism saves.
     */
    public static int connectionsFor(long totalBytes, int maxConnections) {
        int max = Math.max(1, maxConnections);
        if (totalBytes <= 0) {
            return 1;
        }
        long bySize = totalBytes / MIN_SEGMENT_BYTES;
        if (bySize < 1) {
            return 1;
        }
        return (int) Math.min(max, bySize);
    }

    /**
     * The segment table for a file. With an unknown size the plan is a single open-ended range,
     * which is also what a server without Range support gets.
     */
    public static List<Segment> split(long totalBytes, int maxConnections) {
        List<Segment> segments = new ArrayList<>();
        if (totalBytes <= 0) {
            segments.add(new Segment(0, -1, 0));
            return segments;
        }
        int count = connectionsFor(totalBytes, maxConnections);
        long base = totalBytes / count;
        long cursor = 0;
        for (int i = 0; i < count; i++) {
            long length = (i == count - 1) ? totalBytes - cursor : base;
            segments.add(new Segment(cursor, cursor + length - 1, 0));
            cursor += length;
        }
        return segments;
    }

    /**
     * Rebuilds the plan after the file size became known or changed, keeping the bytes already
     * written wherever they still fall inside the new table. A size change throws the progress
     * away: the old offsets mean nothing.
     */
    public static List<Segment> replan(List<Segment> existing, long totalBytes, int maxConnections) {
        long done = totalDone(existing);
        if (existing.size() == 1 && existing.get(0).end < 0 && totalBytes > 0 && done == 0) {
            return split(totalBytes, maxConnections);
        }
        List<Segment> planned = split(totalBytes, maxConnections);
        for (Segment segment : planned) {
            long covered = 0;
            for (Segment old : existing) {
                if (old.end < 0) {
                    continue;
                }
                long overlapStart = Math.max(old.start, segment.start);
                long overlapEnd = Math.min(old.end, segment.end);
                if (overlapEnd < overlapStart) {
                    continue;
                }
                long written = Math.min(old.done, old.length());
                long oldWrittenEnd = old.start + written - 1;
                long usableEnd = Math.min(oldWrittenEnd, overlapEnd);
                if (usableEnd >= overlapStart) {
                    covered += usableEnd - overlapStart + 1;
                }
            }
            segment.done = Math.min(covered, segment.length());
        }
        return planned;
    }

    /**
     * Closes an open-ended segment (one the server gave no size for) at the bytes written so far.
     * Only the server ending the stream proves the file is complete: if a pause or a cancel cut
     * the connection, the segment stays open and the resume asks for bytes=(done)- instead of
     * publishing a truncated file as finished.
     *
     * @return true when the segment is now closed and therefore complete.
     */
    public static boolean closeOpenEnded(Segment segment, boolean streamEnded) {
        if (segment.end >= 0) {
            return true;
        }
        if (!streamEnded) {
            return false;
        }
        segment.end = segment.start + segment.done - 1;
        return true;
    }

    public static long totalDone(List<Segment> segments) {
        long done = 0;
        for (Segment segment : segments) {
            long length = segment.length();
            long written = length < 0 ? segment.done : Math.min(segment.done, length);
            done += written;
        }
        return done;
    }

    public static boolean allComplete(List<Segment> segments) {
        if (segments.isEmpty()) {
            return false;
        }
        for (Segment segment : segments) {
            if (!segment.complete()) {
                return false;
            }
        }
        return true;
    }

    /** Clamps every done counter to its segment so a corrupted queue file cannot overshoot. */
    public static void sanitize(List<Segment> segments, long fileLength) {
        for (Segment segment : segments) {
            if (segment.start < 0) {
                segment.start = 0;
            }
            if (segment.end >= 0 && segment.end < segment.start) {
                segment.end = segment.start;
            }
            if (segment.done < 0) {
                segment.done = 0;
            }
            long length = segment.length();
            if (length >= 0) {
                segment.done = Math.min(segment.done, length);
            }
            if (fileLength >= 0 && segment.end >= 0) {
                // The part file is authoritative: never claim bytes past what is on disk.
                long onDisk = Math.max(0, fileLength - segment.start);
                segment.done = Math.min(segment.done, onDisk);
            }
        }
    }
}
