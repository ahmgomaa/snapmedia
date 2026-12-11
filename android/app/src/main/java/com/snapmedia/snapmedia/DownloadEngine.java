package com.snapmedia.snapmedia;

import android.content.Context;
import android.text.TextUtils;
import android.util.Log;

import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.MalformedURLException;
import java.net.SocketTimeoutException;
import java.net.URL;
import java.net.UnknownHostException;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.atomic.AtomicLong;
import java.util.zip.GZIPInputStream;

/**
 * Moves the bytes for one task: probes what the server allows, splits the file across as many
 * connections as it is worth, writes ranges into a part file at their real offsets, and stops
 * cleanly on pause or cancel so the next run continues from where this one stopped.
 *
 * The engine owns no queue and no notification. It reports progress and state changes to its
 * listener, which is the foreground service.
 */
public final class DownloadEngine implements Download {

    private static final String TAG = "SnapMediaEngine";
    private static final int CHUNK = 64 * 1024;
    private static final int CONNECT_TIMEOUT_MS = 15000;
    private static final int READ_TIMEOUT_MS = 30000;
    private static final int MAX_SEGMENT_RETRIES = 3;
    private static final long PROGRESS_TICK_MS = 500L;
    private static final long REPORT_INTERVAL_MS = 1000L;
    /** How long a running transfer may move no bytes before it is called stalled. */
    private static final long STALL_TIMEOUT_MS = 20000L;

    public interface Listener {
        void onProgress(DownloadTask task, long bytesPerSecond, long secondsLeft);

        /** Called whenever {@link DownloadTask#state} or the error fields changed. */
        void onState(DownloadTask task);
    }

    /** A server answered with something the engine cannot use. */
    private static final class HttpStatusException extends IOException {
        final int status;

        HttpStatusException(int status) {
            super("HTTP " + status);
            this.status = status;
        }
    }

    private final Context context;
    private final DownloadTask task;
    private final Listener listener;
    private volatile RateLimiter limiter;
    private final Object writeLock = new Object();
    private final SpeedMeter speed = new SpeedMeter();
    private final AtomicLong done = new AtomicLong();
    private final List<HttpURLConnection> openConnections =
            Collections.synchronizedList(new ArrayList<>());

    private volatile boolean paused;
    private volatile boolean canceled;
    private volatile boolean restartFromZero;
    private volatile boolean stalled;
    private DownloadStorage.Sink sink;
    private String firstErrorCode = "";
    private volatile int lastStatus;
    private String firstErrorDetail = "";

    public DownloadEngine(Context context, DownloadTask task, Listener listener) {
        this.context = context.getApplicationContext();
        this.task = task;
        this.listener = listener;
        this.limiter = DownloadSettings.limiter(this.context);
    }

    @Override
    public void pause() {
        paused = true;
        closeConnections();
    }

    @Override
    public void cancel() {
        canceled = true;
        closeConnections();
    }

    public boolean isPaused() {
        return paused;
    }

    @Override
    public DownloadTask task() {
        return task;
    }

    /** Runs the whole download. Blocking: call it from a worker thread. */
    public void start() {
        try {
            run();
        } catch (HttpStatusException e) {
            String code = codeForStatus(e.status);
            TransferLog.append(context, task, "failed - "
                    + TransferDiagnostic.describe(TransferDiagnostic.STAGE_FILE, 0, 0,
                    e.status, TransferDiagnostic.hostOf(task.url), e));
            failWithMessage(code, DownloadError.transfer(context, code,
                    TransferDiagnostic.where(TransferDiagnostic.STAGE_FILE, 0, 0),
                    TransferDiagnostic.what(e.status, TransferDiagnostic.hostOf(task.url), e)));
        } catch (IOException e) {
            if (canceled) {
                // Tell the service the task is over: a worker that returns without a state leaves
                // its queue slot held and nothing starts behind it.
                finishCanceled();
                return;
            }
            if (paused) {
                finishPaused();
                return;
            }
            String code = codeForIo(e);
            TransferLog.append(context, task, "failed - "
                    + TransferDiagnostic.describe(TransferDiagnostic.STAGE_FILE, 0, 0,
                    lastStatus, TransferDiagnostic.hostOf(task.url), e));
            failWithMessage(code, DownloadError.transfer(context, code,
                    TransferDiagnostic.where(TransferDiagnostic.STAGE_FILE, 0, 0),
                    TransferDiagnostic.what(lastStatus, TransferDiagnostic.hostOf(task.url), e)));
        } catch (Throwable t) {
            Log.e(TAG, "download blew up", t);
            TransferLog.append(context, task, "failed - "
                    + TransferDiagnostic.describe(TransferDiagnostic.STAGE_FILE, 0, 0, 0,
                    TransferDiagnostic.hostOf(task.url), t));
            failWithMessage(DownloadError.UNKNOWN, DownloadError.transfer(
                    context, DownloadError.UNKNOWN,
                    TransferDiagnostic.where(TransferDiagnostic.STAGE_FILE, 0, 0),
                    TransferDiagnostic.what(0, TransferDiagnostic.hostOf(task.url), t)));
        } finally {
            closeFile();
            closeConnections();
        }
    }

    private void run() throws IOException {
        // The speed limit may have changed since the last download ran.
        limiter = DownloadSettings.limiter(context);
        if (TextUtils.isEmpty(task.partPath)) {
            task.partPath = DownloadStorage.partPath(context, task.displayName(), task.id);
        }
        File part = new File(task.partPath);
        File parent = part.getParentFile();
        if (parent != null && !parent.exists() && !parent.mkdirs()) {
            throw new IOException(context.getString(R.string.download_error_no_folder));
        }

        if (!task.probed) {
            if (HttpRange.hasFixedRange(task.url)) {
                // The URL is one fixed byte range: a probe with our own Range header would be
                // refused. Ask for the whole thing and take what the server sends.
                task.supportsRange = false;
                task.probed = true;
            } else {
                probe();
            }
            if (canceled) {
                task.state = DownloadTask.STATE_CANCELED;
                listener.onState(task);
                return;
            }
            if (paused) {
                finishPaused();
                return;
            }
        }

        int wanted = DownloadSettings.connections(context);
        if (DownloadSettings.isMetered(context) && !DownloadSettings.hasCustomConnections(context)) {
            // The default of four is for an unmetered network. On mobile data the default drops to
            // two, but a number the user picked themselves is left alone.
            wanted = Math.min(wanted, DownloadSettings.METERED_CONNECTIONS);
        }
        int allowed = task.supportsRange ? wanted : 1;
        task.connections = SegmentPlan.connectionsFor(task.totalBytes, allowed);
        if (task.segments.isEmpty()) {
            task.segments = SegmentPlan.split(task.totalBytes, task.connections);
        } else if (task.totalBytes > 0 && task.segments.size() != task.connections) {
            task.segments = SegmentPlan.replan(task.segments, task.totalBytes, task.connections);
        }

        String spaceProblem = DownloadStorage.spaceProblem(context, task.totalBytes, parent);
        if (!spaceProblem.isEmpty()) {
            fail(DownloadError.NO_SPACE, spaceProblem);
            return;
        }

        openSink();
        SegmentPlan.sanitize(task.segments, sink.length());
        done.set(SegmentPlan.totalDone(task.segments));
        task.doneBytes = done.get();

        // Everything already on disk (a pause right before publishing, say): skip to the save.
        if (SegmentPlan.allComplete(task.segments) && lengthMatches()) {
            publish();
            return;
        }

        setState(DownloadTask.STATE_RUNNING);
        Thread ticker = startTicker();
        try {
            transfer();
        } finally {
            ticker.interrupt();
        }

        if (canceled) {
            abortSink();
            task.state = DownloadTask.STATE_CANCELED;
            task.bytesPerSecond = 0;
            listener.onState(task);
            return;
        }
        if (stalled) {
            fail(DownloadError.STALL, context.getString(R.string.download_error_stalled));
            return;
        }
        if (paused) {
            finishPaused();
            return;
        }
        if (restartFromZero) {
            // A server that ignored our ranges answered with the whole file. Throw the partial
            // data away and pull it in one stream instead of stitching the wrong offsets together.
            abortSink();
            task.supportsRange = false;
            task.connections = 1;
            task.segments = SegmentPlan.split(task.totalBytes, 1);
            task.doneBytes = 0;
            // The segment workers start from zero, and the ticker reads this counter: without it
            // the progress bar keeps showing the bytes from before the restart.
            done.set(0);
            openSink();
            setState(DownloadTask.STATE_RUNNING);
            Thread second = startTicker();
            try {
                transfer();
            } finally {
                second.interrupt();
            }
            if (canceled || paused) {
                if (canceled) {
                    abortSink();
                    task.state = DownloadTask.STATE_CANCELED;
                    listener.onState(task);
                } else {
                    finishPaused();
                }
                return;
            }
        }

        if (!SegmentPlan.allComplete(task.segments)) {
            fail(TextUtils.isEmpty(firstErrorCode) ? DownloadError.NETWORK : firstErrorCode,
                    TextUtils.isEmpty(firstErrorDetail)
                            ? context.getString(R.string.download_error_stopped) : firstErrorDetail);
            return;
        }
        if (task.totalBytes > 0 && sink.length() != task.totalBytes) {
            try {
                sink.truncate(task.totalBytes);
            } catch (IOException e) {
                fail(DownloadError.DISK, describe(e));
                return;
            }
        }
        publish();
    }

    // ---------------------------------------------------------------- probe

    /**
     * Asks the server for one byte to learn the size and whether ranges are allowed. Some servers
     * refuse HEAD but answer a one-byte range, which is why this is a GET.
     */
    private void probe() throws IOException {
        HttpURLConnection conn = null;
        try {
            conn = open(0, 0);
            int code = conn.getResponseCode();
            lastStatus = code;
            String contentRange = conn.getHeaderField("Content-Range");
            if (code == HttpURLConnection.HTTP_PARTIAL) {
                task.supportsRange = true;
                long total = HttpRange.totalFromContentRange(contentRange);
                if (total > 0) {
                    task.totalBytes = total;
                }
            } else if (code == HttpURLConnection.HTTP_OK) {
                task.supportsRange = HttpRange.acceptsRanges(conn.getHeaderField("Accept-Ranges"));
                long length = conn.getContentLengthLong();
                if (length > 0) {
                    task.totalBytes = length;
                }
            } else if (code == 416) {
                // "Range Not Satisfiable" still tells us the size when it says bytes *\/0.
                task.supportsRange = true;
                long total = HttpRange.totalFromContentRange(contentRange);
                if (total >= 0) {
                    task.totalBytes = total;
                }
            } else if (code >= 400) {
                throw new HttpStatusException(code);
            }
            String etag = conn.getHeaderField("ETag");
            if (!TextUtils.isEmpty(etag)) {
                task.etag = etag;
            }
            String modified = conn.getHeaderField("Last-Modified");
            if (!TextUtils.isEmpty(modified)) {
                task.lastModified = modified;
            }
            if (TextUtils.isEmpty(task.mime)) {
                String type = conn.getContentType();
                if (!TextUtils.isEmpty(type) && !type.toLowerCase(Locale.US).startsWith("text/html")) {
                    task.mime = type;
                }
            }
            task.probed = true;
        } finally {
            disconnect(conn);
        }
    }

    // ---------------------------------------------------------------- transfer

    private void transfer() throws IOException {
        List<Thread> threads = new ArrayList<>();
        List<SegmentWorker> workers = new ArrayList<>();
        for (SegmentPlan.Segment segment : task.segments) {
            SegmentWorker worker = new SegmentWorker(segment);
            workers.add(worker);
            Thread thread = new Thread(worker, "snapmedia-segment-" + segment.start);
            thread.setDaemon(true);
            threads.add(thread);
            thread.start();
        }
        for (Thread thread : threads) {
            try {
                thread.join();
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                break;
            }
        }
        for (SegmentWorker worker : workers) {
            if (!worker.errorCode.isEmpty() && firstErrorCode.isEmpty()) {
                firstErrorCode = worker.errorCode;
                firstErrorDetail = worker.errorDetail;
            }
        }
    }

    private final class SegmentWorker implements Runnable {
        final SegmentPlan.Segment segment;
        String errorCode = "";
        String errorDetail = "";

        SegmentWorker(SegmentPlan.Segment segment) {
            this.segment = segment;
        }

        @Override
        public void run() {
            int failures = 0;
            while (!paused && !canceled && !restartFromZero && !stalled) {
                if (segment.complete()) {
                    return;
                }
                long before = segment.done;
                try {
                    if (pull()) {
                        return;
                    }
                    // pull() returned because the server closed the stream early.
                    if (segment.complete()) {
                        return;
                    }
                } catch (HttpStatusException e) {
                    if (e.status == 200 && segment.start > 0) {
                        restartFromZero = true;
                        return;
                    }
                    if (e.status == 416) {
                        restartFromZero = true;
                        return;
                    }
                    if (e.status == 404 || e.status == 410) {
                        errorCode = DownloadError.SOURCE;
                        errorDetail = detailForStatus(e.status);
                        return;
                    }
                    if (e.status == 401 || e.status == 403) {
                        errorCode = DownloadError.FORBIDDEN;
                        errorDetail = detailForStatus(e.status);
                        return;
                    }
                    failures++;
                    if (!retryOrGiveUp(failures, DownloadError.HTTP, detailForStatus(e.status))) {
                        return;
                    }
                    continue;
                } catch (IOException e) {
                    if (paused || canceled || restartFromZero) {
                        return;
                    }
                    if (segment.done > before) {
                        failures = 0;
                    }
                    failures++;
                    if (!retryOrGiveUp(failures, codeForIo(e), describe(e))) {
                        return;
                    }
                    continue;
                }
                // The stream ended but the range is not finished: the server cut us off.
                if (segment.done > before) {
                    failures = 0;
                }
                failures++;
                if (!retryOrGiveUp(failures, DownloadError.NETWORK,
                        context.getString(R.string.download_error_cut_short))) {
                    return;
                }
            }
        }

        /** @return true when the segment is finished. */
        private boolean pull() throws IOException {
            HttpURLConnection conn = null;
            try {
                long from = segment.nextOffset();
                long to = segment.end;
                conn = open(from, to);
                int code = conn.getResponseCode();
            lastStatus = code;
                if (code == HttpURLConnection.HTTP_PARTIAL) {
                    String contentRange = conn.getHeaderField("Content-Range");
                    long start = HttpRange.startFromContentRange(contentRange);
                    if (start >= 0 && start != from) {
                        // The server answered a different range than we asked for.
                        restartFromZero = true;
                        return true;
                    }
                    if (task.totalBytes <= 0 && segment.start == 0) {
                        long total = HttpRange.totalFromContentRange(contentRange);
                        if (total > 0) {
                            // A 206 tells us the size even when the probe did not.
                            task.totalBytes = total;
                            if (segment.end < 0) {
                                segment.end = total - 1;
                            }
                        }
                    }
                } else if (code == HttpURLConnection.HTTP_OK) {
                    if (from > 0 || task.segments.size() > 1) {
                        // The server ignored the range and sent the whole file. Anything already
                        // written at another offset would be garbage, so start over in one stream.
                        restartFromZero = true;
                        return true;
                    }
                    segment.end = -1;
                } else {
                    throw new HttpStatusException(code);
                }

                InputStream in = conn.getInputStream();
                if ("gzip".equalsIgnoreCase(conn.getContentEncoding())) {
                    in = new GZIPInputStream(in);
                }
                long expected = segment.remaining();
                long readThisRound = 0;
                boolean streamEnded = false;
                byte[] buffer = new byte[CHUNK];
                while (!paused && !canceled && !restartFromZero && !stalled) {
                    int read = in.read(buffer);
                    if (read < 0) {
                        streamEnded = true;
                        break;
                    }
                    if (read == 0) {
                        continue;
                    }
                    writeAt(segment.nextOffset(), buffer, read);
                    segment.done += read;
                    done.addAndGet(read);
                    readThisRound += read;
                    if (!throttle(read)) {
                        break;
                    }
                    if (expected > 0 && readThisRound >= expected) {
                        break;
                    }
                }
                if (segment.end < 0 && !SegmentPlan.closeOpenEnded(segment, streamEnded)) {
                    // A pause or cancel interrupted an open-ended segment. Keep it open: the
                    // resume asks for bytes=(done)- and the file is not published as truncated.
                    return false;
                }
                return segment.complete();
            } finally {
                disconnect(conn);
            }
        }

        private boolean retryOrGiveUp(int failures, String code, String detail) {
            if (paused || canceled || restartFromZero || stalled) {
                return false;
            }
            if (failures > MAX_SEGMENT_RETRIES) {
                errorCode = code;
                errorDetail = detail;
                return false;
            }
            try {
                Thread.sleep(600L * failures);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                return false;
            }
            return !paused && !canceled && !restartFromZero;
        }
    }

    /**
     * Books the chunk against the shared speed limit and waits for its turn. @return false when a
     * pause or cancel arrived while waiting, so the reader can stop at once.
     */
    private boolean throttle(int bytes) {
        RateLimiter active = limiter;
        if (active == null || active.unlimited()) {
            return true;
        }
        long wait = active.reserve(bytes, System.currentTimeMillis());
        while (wait > 0) {
            if (paused || canceled || restartFromZero || stalled) {
                return false;
            }
            long slice = Math.min(wait, 100L);
            try {
                Thread.sleep(slice);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                return false;
            }
            wait -= slice;
        }
        return !paused && !canceled && !restartFromZero;
    }

    private Thread startTicker() {
        Thread thread = new Thread(() -> {
            long lastReport = 0L;
            long lastBytes = -1L;
            long lastProgressAt = System.currentTimeMillis();
            while (!Thread.currentThread().isInterrupted()) {
                long now = System.currentTimeMillis();
                long bytes = done.get();
                task.doneBytes = bytes;
                speed.sample(bytes, now);
                if (bytes > lastBytes) {
                    lastBytes = bytes;
                    lastProgressAt = now;
                } else if (now - lastProgressAt > STALL_TIMEOUT_MS
                        && task.state == DownloadTask.STATE_RUNNING) {
                    // Nothing has arrived for a while: stop pretending and say so.
                    stalled = true;
                    closeConnections();
                }
                if (now - lastReport >= REPORT_INTERVAL_MS) {
                    lastReport = now;
                    long perSecond = speed.bytesPerSecond(now);
                    task.bytesPerSecond = perSecond;
                    long left = task.remainingBytes();
                    long secondsLeft = left < 0 ? -1 : speed.secondsRemaining(left, now);
                    listener.onProgress(task, perSecond, secondsLeft);
                }
                try {
                    Thread.sleep(PROGRESS_TICK_MS);
                } catch (InterruptedException e) {
                    return;
                }
            }
        }, "snapmedia-progress");
        thread.setDaemon(true);
        thread.start();
        return thread;
    }

    // ---------------------------------------------------------------- publish

    private void publish() {
        if (task.temporary || task.deferPublish) {
            // A stream that is going to be joined with another one: keep the file where it is and
            // let the muxer decide what the user gets.
            task.savedPath = task.partPath;
            task.state = DownloadTask.STATE_DONE;
            task.errorCode = "";
            task.errorMessage = "";
            task.bytesPerSecond = 0;
            task.updatedAt = System.currentTimeMillis();
            listener.onState(task);
            return;
        }
        setState(DownloadTask.STATE_SAVING);
        // Read the size before the sink hands the file over, or a download with no Content-Length
        // reports 0 bytes after it lands.
        long written = 0;
        try {
            written = sink.length();
        } catch (IOException ignored) {
        }
        try {
            sink.finish(context, task, (copied, total) -> {
                task.doneBytes = copied;
                task.totalBytes = total > 0 ? total : task.totalBytes;
                listener.onProgress(task, 0L, -1L);
            });
            sink = null;
            if (task.totalBytes <= 0) {
                task.totalBytes = written;
            }
            task.doneBytes = task.totalBytes;
            task.state = DownloadTask.STATE_DONE;
            task.errorCode = "";
            task.errorMessage = "";
            task.bytesPerSecond = 0;
            task.updatedAt = System.currentTimeMillis();
            listener.onState(task);
        } catch (IOException e) {
            // Keep the part file: a retry only has to copy it into Downloads again.
            String code = codeForIo(e);
            if (DownloadError.NETWORK.equals(code)) {
                code = DownloadError.PUBLISH;
            }
            TransferLog.append(context, task, "failed - "
                    + TransferDiagnostic.describe(TransferDiagnostic.STAGE_SAVING, 0, 0, 0, "", e));
            failWithMessage(code, DownloadError.transfer(context, code,
                    TransferDiagnostic.where(TransferDiagnostic.STAGE_SAVING, 0, 0),
                    TransferDiagnostic.what(0, "", e)));
        }
    }

    private void finishCanceled() {
        closeFile();
        task.state = DownloadTask.STATE_CANCELED;
        task.bytesPerSecond = 0;
        task.updatedAt = System.currentTimeMillis();
        listener.onState(task);
    }

    private void finishPaused() {
        closeFile();
        task.doneBytes = done.get();
        task.state = DownloadTask.STATE_PAUSED;
        task.bytesPerSecond = 0;
        task.updatedAt = System.currentTimeMillis();
        listener.onState(task);
    }

    private void fail(String code, String detail) {
        closeFile();
        task.doneBytes = done.get();
        task.fail(code, DownloadError.message(context, code, detail));
        listener.onState(task);
    }

    /**
     * Fails the task with a message that is already the sentence to show. The transfer sentences
     * name the stage, the status and the host; running them through the code mapping again would
     * replace them with the generic line and lose exactly the facts they were built from.
     */
    private void failWithMessage(String code, String message) {
        closeFile();
        task.doneBytes = done.get();
        task.fail(code, message == null ? "" : message);
        listener.onState(task);
    }

    private void setState(int state) {
        task.state = state;
        task.updatedAt = System.currentTimeMillis();
        listener.onState(task);
    }

    // ---------------------------------------------------------------- plumbing

    private void openSink() throws IOException {
        sink = DownloadStorage.open(context, task);
        if (sink.length() == 0 && !task.segments.isEmpty()) {
            // Nothing on disk (cache cleared, or the user freed space): the saved range progress
            // is a lie now, so start every segment again.
            for (SegmentPlan.Segment segment : task.segments) {
                segment.done = 0;
            }
        }
        if (task.totalBytes > 0 && sink.length() > task.totalBytes) {
            try {
                // A previous run may have written past the size the server reports now.
                sink.truncate(task.totalBytes);
            } catch (IOException e) {
                Log.w(TAG, "could not trim the file to its size", e);
            }
        }
    }

    private boolean lengthMatches() {
        try {
            return sink != null && task.totalBytes > 0 && sink.length() == task.totalBytes;
        } catch (IOException e) {
            return false;
        }
    }

    private void writeAt(long position, byte[] buffer, int length) throws IOException {
        synchronized (writeLock) {
            if (sink == null) {
                throw new IOException("download closed");
            }
            sink.write(position, buffer, length);
        }
    }

    private void closeFile() {
        synchronized (writeLock) {
            if (sink != null) {
                try {
                    sink.sync();
                } catch (Exception ignored) {
                }
                try {
                    sink.close();
                } catch (Exception ignored) {
                }
                sink = null;
            }
        }
    }

    /** Closes the handle and throws the partial data away. */
    private void abortSink() {
        synchronized (writeLock) {
            if (sink != null) {
                try {
                    sink.abort(context, task);
                } catch (Exception ignored) {
                }
                sink = null;
            }
        }
    }

    private HttpURLConnection open(long from, long to) throws IOException {
        URL url;
        try {
            url = new URL(task.url);
        } catch (MalformedURLException e) {
            throw new IOException(context.getString(R.string.download_error_bad_url));
        }
        HttpURLConnection conn = (HttpURLConnection) url.openConnection();
        conn.setInstanceFollowRedirects(true);
        conn.setConnectTimeout(CONNECT_TIMEOUT_MS);
        conn.setReadTimeout(READ_TIMEOUT_MS);
        conn.setUseCaches(false);
        // Ranges are only meaningful on the raw bytes, never on a gzip-encoded body.
        conn.setRequestProperty("Accept-Encoding", "identity");
        for (java.util.Map.Entry<String, String> header : task.headers.entrySet()) {
            String key = header.getKey();
            if (TextUtils.isEmpty(key) || header.getValue() == null) {
                continue;
            }
            if ("range".equalsIgnoreCase(key) || "accept-encoding".equalsIgnoreCase(key)) {
                continue;
            }
            conn.setRequestProperty(key, header.getValue());
        }
        if (!hasHeader("Referer") && !TextUtils.isEmpty(task.pageUrl)) {
            conn.setRequestProperty("Referer", task.pageUrl);
        }
        if (!hasHeader("User-Agent")) {
            String agent = System.getProperty("http.agent");
            if (!TextUtils.isEmpty(agent)) {
                conn.setRequestProperty("User-Agent", agent);
            }
        }
        if (from >= 0 && !HttpRange.hasFixedRange(task.url)) {
            conn.setRequestProperty("Range", HttpRange.header(from, to));
        }
        if (!TextUtils.isEmpty(task.etag)) {
            conn.setRequestProperty("If-Range", task.etag);
        }
        synchronized (openConnections) {
            openConnections.add(conn);
        }
        return conn;
    }

    private boolean hasHeader(String name) {
        for (String key : task.headers.keySet()) {
            if (key != null && key.equalsIgnoreCase(name)) {
                return true;
            }
        }
        return false;
    }

    private void disconnect(HttpURLConnection conn) {
        if (conn == null) {
            return;
        }
        synchronized (openConnections) {
            openConnections.remove(conn);
        }
        try {
            conn.disconnect();
        } catch (Exception ignored) {
        }
    }

    private void closeConnections() {
        List<HttpURLConnection> copy;
        synchronized (openConnections) {
            copy = new ArrayList<>(openConnections);
            openConnections.clear();
        }
        for (HttpURLConnection conn : copy) {
            try {
                conn.disconnect();
            } catch (Exception ignored) {
            }
        }
    }

    private String codeForStatus(int status) {
        if (status == 404 || status == 410) {
            return DownloadError.SOURCE;
        }
        if (status == 401 || status == 403) {
            return DownloadError.FORBIDDEN;
        }
        if (status == 416) {
            return DownloadError.SOURCE;
        }
        if (status >= 500) {
            return DownloadError.NETWORK;
        }
        return DownloadError.HTTP;
    }

    private String detailForStatus(int status) {
        return context.getString(R.string.download_error_http, String.valueOf(status));
    }

    private String codeForIo(IOException e) {
        if (TransferDiagnostic.isCancellation(e.getMessage())) {
            return DownloadError.INTERRUPTED;
        }
        if (e instanceof UnknownHostException || e instanceof SocketTimeoutException
                || e instanceof java.net.ConnectException
                || e instanceof java.net.NoRouteToHostException
                || e instanceof javax.net.ssl.SSLException) {
            return DownloadError.NETWORK;
        }
        String message = e.getMessage() == null ? "" : e.getMessage().toLowerCase(Locale.US);
        if (message.contains("enospc") || message.contains("no space")) {
            return DownloadError.NO_SPACE;
        }
        if (e instanceof java.io.FileNotFoundException) {
            return DownloadError.DISK;
        }
        return DownloadError.NETWORK;
    }

    private String describe(Throwable t) {
        if (t == null) {
            return "";
        }
        String message = t.getMessage();
        if (message == null || message.length() == 0) {
            return t.getClass().getSimpleName();
        }
        return message;
    }
}
