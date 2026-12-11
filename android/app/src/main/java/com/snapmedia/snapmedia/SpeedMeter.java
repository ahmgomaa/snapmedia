package com.snapmedia.snapmedia;

/**
 * Turns a running byte counter into the speed and time-left numbers the notification shows.
 * Kept free of Android so the arithmetic is unit tested on a plain JVM.
 */
public final class SpeedMeter {

    private static final int WINDOW_MS = 3000;
    private static final int MAX_SAMPLES = 64;

    private final long[] times = new long[MAX_SAMPLES];
    private final long[] totals = new long[MAX_SAMPLES];
    private int head;
    private int size;

    /** Records the absolute byte count at a moment in time. */
    public synchronized void sample(long bytesDone, long nowMillis) {
        if (size > 0 && nowMillis - times[(head - 1 + MAX_SAMPLES) % MAX_SAMPLES] < 200) {
            // Keep the sample rate sane; 200ms is fine for a notification.
            return;
        }
        times[head] = nowMillis;
        totals[head] = bytesDone;
        head = (head + 1) % MAX_SAMPLES;
        if (size < MAX_SAMPLES) {
            size++;
        }
    }

    /** Bytes per second over the last few seconds, 0 until there is something to average. */
    public synchronized long bytesPerSecond(long nowMillis) {
        if (size < 2) {
            return 0;
        }
        int newest = (head - 1 + MAX_SAMPLES) % MAX_SAMPLES;
        long newestTime = times[newest];
        long newestTotal = totals[newest];
        int oldest = newest;
        for (int i = 1; i < size; i++) {
            int index = (newest - i + MAX_SAMPLES) % MAX_SAMPLES;
            if (newestTime - times[index] > WINDOW_MS) {
                break;
            }
            oldest = index;
        }
        long elapsed = newestTime - times[oldest];
        if (elapsed <= 0) {
            return 0;
        }
        long bytes = newestTotal - totals[oldest];
        if (bytes <= 0) {
            return 0;
        }
        return Math.max(0, (bytes * 1000L) / elapsed);
    }

    /** Seconds left at the current speed, or -1 when that cannot be worked out. */
    public synchronized long secondsRemaining(long bytesLeft, long nowMillis) {
        if (bytesLeft <= 0) {
            return 0;
        }
        long speed = bytesPerSecond(nowMillis);
        if (speed <= 0) {
            return -1;
        }
        return bytesLeft / speed;
    }

    public synchronized void reset() {
        head = 0;
        size = 0;
    }
}
