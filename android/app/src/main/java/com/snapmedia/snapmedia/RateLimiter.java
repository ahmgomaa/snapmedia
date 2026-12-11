package com.snapmedia.snapmedia;

/**
 * A token bucket that turns "limit downloads to N KB/s" into sleeps the segment readers take
 * between chunks. One instance is shared by every connection of every running download, so the
 * number the settings screen shows is the number the whole app obeys.
 *
 * Pure arithmetic, unit tested on a plain JVM: reserve() returns how long the caller must wait
 * before it may write the bytes it just read.
 */
public final class RateLimiter {

    private static final long MAX_WAIT_MS = 2000L;

    private final double bytesPerSecond;
    private final double burst;
    private double tokens;
    private long lastRefillMs;

    /** @param bytesPerSecond 0 or less means no limit at all. */
    public RateLimiter(long bytesPerSecond) {
        this.bytesPerSecond = bytesPerSecond > 0 ? bytesPerSecond : 0;
        // A second of traffic may be held in reserve so a burst of segments is not serialised.
        this.burst = Math.max(64.0 * 1024.0, this.bytesPerSecond);
        this.tokens = this.burst;
        this.lastRefillMs = 0L;
    }

    public boolean unlimited() {
        return bytesPerSecond <= 0;
    }

    public long bytesPerSecond() {
        return (long) bytesPerSecond;
    }

    /**
     * Books {@code bytes} against the bucket and returns how many milliseconds to wait before
     * sending them. 0 means go ahead now.
     */
    public synchronized long reserve(int bytes, long nowMs) {
        if (bytes <= 0) {
            return 0L;
        }
        if (unlimited()) {
            return 0L;
        }
        if (lastRefillMs == 0L) {
            lastRefillMs = nowMs;
        } else if (nowMs > lastRefillMs) {
            double elapsed = nowMs - lastRefillMs;
            tokens = Math.min(burst, tokens + (elapsed * bytesPerSecond) / 1000.0);
            lastRefillMs = nowMs;
        }
        tokens -= bytes;
        if (tokens >= 0) {
            return 0L;
        }
        double deficit = -tokens;
        long wait = (long) Math.ceil((deficit * 1000.0) / bytesPerSecond);
        if (wait <= 0) {
            return 0L;
        }
        // The debt is paid off by the wait; do not let it grow without bound.
        tokens = 0;
        lastRefillMs = nowMs + wait;
        return Math.min(MAX_WAIT_MS, wait);
    }

    /** True when the limit changed, so a running engine should pick up a new instance. */
    public boolean differsFrom(long otherBytesPerSecond) {
        return (long) bytesPerSecond != Math.max(0L, otherBytesPerSecond);
    }
}
