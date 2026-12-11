package com.snapmedia.snapmedia;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.net.ConnectivityManager;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.os.Build;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.os.PowerManager;
import android.os.SystemClock;
import android.util.Log;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Keeps downloads alive when the app is not on screen: a foreground service with a real progress
 * notification, a wake lock while bytes are moving, and the queue as the single source of truth.
 *
 * The service runs as many files at once as the settings allow (one to four), pulls the next task
 * from the queue when one ends, and holds a Wi-Fi-only task until the network is unmetered. Android
 * can still kill the process; START_STICKY plus the persisted queue means the next start resumes
 * from the part file instead of starting over.
 */
public class DownloadService extends Service implements DownloadEngine.Listener {

    public static final String ACTION_START = "com.snapmedia.snapmedia.download.START";
    public static final String ACTION_PAUSE = "com.snapmedia.snapmedia.download.PAUSE";
    public static final String ACTION_RESUME = "com.snapmedia.snapmedia.download.RESUME";
    public static final String ACTION_CANCEL = "com.snapmedia.snapmedia.download.CANCEL";
    public static final String ACTION_RETRY = "com.snapmedia.snapmedia.download.RETRY";
    public static final String EXTRA_ID = "task_id";

    private static final String TAG = "SnapMediaService";
    private static final String CHANNEL_ID = "snapmedia_downloads";
    private static final int NOTIFICATION_ID = 4101;
    private static final long NOTIFICATION_INTERVAL_MS = 1500L;
    /** Safety net only: the queue is written on state changes, not on every progress tick. */
    private static final long QUEUE_SAVE_INTERVAL_MS = 30000L;
    private static final long HISTORY_INTERVAL_MS = 2000L;
    /** A wake lock that never expires keeps the CPU up through a stalled transfer. */
    private static final long WAKE_LOCK_TIMEOUT_MS = 10L * 60L * 1000L;
    private static final long WAKE_LOCK_REFRESH_MS = 5L * 60L * 1000L;

    private final ExecutorService control =
            Executors.newSingleThreadExecutor(runnable -> {
                Thread thread = new Thread(runnable, "snapmedia-control");
                thread.setDaemon(true);
                return thread;
            });
    private final Handler main = new Handler(Looper.getMainLooper());

    /** Every transfer that is running right now, by task id. */
    private final Map<String, Download> engines = new LinkedHashMap<>();
    /** The task the notification talks about, and the one its buttons act on. */
    private volatile DownloadTask primary;
    private volatile boolean foreground;
    /** Set once onDestroy ran, so a late callback cannot post work to a dead executor. */
    private volatile boolean destroyed;
    private PowerManager.WakeLock wakeLock;
    private long wakeLockTakenAt;
    private ConnectivityManager.NetworkCallback networkCallback;

    /** Built once per task instead of once per notification tick. */
    private String intentsTaskId;
    private PendingIntent pauseIntent;
    private PendingIntent resumeIntent;
    private PendingIntent cancelIntent;
    private PendingIntent openIntent;

    /** Queued-but-not-started count, kept here so the notification never reads the queue file on
     *  the main thread. */
    private volatile int pendingCount;
    private long lastNotificationAt;
    private long lastQueueSaveAt;
    private long lastHistoryAt;

    public static void start(Context context, String id) {
        Downloads.startService(context, Downloads.serviceIntent(context, ACTION_START, id));
    }

    /**
     * Sends a pause/resume/cancel/retry. These come from the notification or from the app while it
     * is on screen, so a plain startService is allowed; if the service is gone there is nothing to
     * control and the call is harmless.
     */
    public static void command(Context context, String action, String id) {
        Intent intent = Downloads.serviceIntent(context, action, id);
        try {
            context.startService(intent);
        } catch (IllegalStateException e) {
            Log.w(TAG, "could not reach the download service for " + action, e);
        }
    }

    @Override
    public void onCreate() {
        super.onCreate();
        ensureChannel();
        registerNetworkCallback();
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        // A startForegroundService call must be answered within seconds, before any disk work.
        showForeground(buildNotification());
        final String action = intent == null || intent.getAction() == null
                ? ACTION_START : intent.getAction();
        final String id = intent == null ? null : intent.getStringExtra(EXTRA_ID);
        onControl(() -> handle(action, id));
        return START_STICKY;
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    @Override
    public void onDestroy() {
        onControl(() -> {
            for (Download running : engines.values()) {
                running.pause();
            }
            DownloadQueue.get(this).saveNow();
        });
        destroyed = true;
        releaseWakeLock();
        unregisterNetworkCallback();
        // shutdown() lets the save above finish; nothing new is accepted after this.
        control.shutdown();
        super.onDestroy();
    }

    /**
     * Runs work on the control thread. A transfer thread can report its last state after the
     * service was destroyed, and {@code execute} on a shut-down executor throws
     * RejectedExecutionException on that thread.
     */
    private void onControl(Runnable work) {
        if (destroyed) {
            return;
        }
        try {
            control.execute(work);
        } catch (java.util.concurrent.RejectedExecutionException e) {
            Log.w(TAG, "service is shutting down; dropping " + work);
        }
    }

    // ---------------------------------------------------------------- commands

    private void handle(String action, String id) {
        try {
            switch (action) {
                case ACTION_PAUSE:
                    pauseTask(id);
                    break;
                case ACTION_CANCEL:
                    cancelTask(id);
                    break;
                case ACTION_RESUME:
                case ACTION_RETRY:
                    requeueTask(id);
                    break;
                case ACTION_START:
                default:
                    break;
            }
            pump();
        } catch (Throwable t) {
            Log.e(TAG, "command " + action + " failed", t);
            updateNotification();
        }
    }

    private void pauseTask(String id) {
        if (id == null) {
            for (Download running : engines.values()) {
                running.pause();
            }
            return;
        }
        Download running = engines.get(id);
        if (running != null) {
            running.pause();
            return;
        }
        DownloadQueue queue = DownloadQueue.get(this);
        DownloadTask task = queue.find(id);
        if (task != null && task.state == DownloadTask.STATE_QUEUED) {
            task.state = DownloadTask.STATE_PAUSED;
            task.updatedAt = System.currentTimeMillis();
            queue.save();
            ExtractorHistory.progress(this, task.id, task.doneBytes, task.totalBytes, "paused", 0);
        }
    }

    private void cancelTask(String id) {
        if (id == null) {
            for (Download running : engines.values()) {
                running.cancel();
            }
            return;
        }
        Download running = engines.get(id);
        if (running != null) {
            running.cancel();
            return;
        }
        DownloadQueue queue = DownloadQueue.get(this);
        DownloadTask task = queue.find(id);
        if (task != null) {
            DownloadStorage.deletePart(task);
            DownloadStorage.deletePendingEntry(this, task);
            if (task.state == DownloadTask.STATE_DONE) {
                DownloadStorage.deletePublished(this, task);
            }
            task.state = DownloadTask.STATE_CANCELED;
            queue.remove(task.id);
            queue.save();
            ExtractorHistory.progress(this, task.id, task.doneBytes, task.totalBytes, "canceled", 0);
        }
    }

    private void requeueTask(String id) {
        DownloadQueue queue = DownloadQueue.get(this);
        if (id == null) {
            // No id means "resume everything that can be resumed".
            for (DownloadTask candidate : queue.snapshot()) {
                if (candidate.isResumable()) {
                    candidate.requeue();
                }
            }
            queue.save();
            return;
        }
        DownloadTask task = queue.find(id);
        if (task == null) {
            return;
        }
        if (task.state == DownloadTask.STATE_RUNNING || task.state == DownloadTask.STATE_SAVING
                || task.state == DownloadTask.STATE_DONE) {
            return;
        }
        task.requeue();
        queue.save();
    }

    // ---------------------------------------------------------------- the queue

    private void refreshPendingCount() {
        int count = 0;
        for (DownloadTask task : DownloadQueue.get(this).snapshot()) {
            if (task.state == DownloadTask.STATE_QUEUED) {
                count++;
            }
        }
        pendingCount = count;
    }

    private void pump() {
        refreshPendingCount();
        DownloadQueue queue = DownloadQueue.get(this);
        int limit = DownloadSettings.maxConcurrent(this);
        while (engines.size() < limit) {
            DownloadTask next = queue.nextQueued();
            if (next == null) {
                break;
            }
            String hold = holdReason();
            if (!hold.isEmpty()) {
                park(next, hold);
                break;
            }
            startTask(next);
        }
        refreshPendingCount();
        if (engines.isEmpty() && !queue.hasQueued()) {
            DownloadTask parked = firstParked();
            if (parked != null) {
                // Keep the service, the notification and the network callback alive: this task is
                // waiting for a connection or for an unmetered network, and nothing else will wake
                // it if the callback is gone.
                primary = parked;
                updateNotification();
                return;
            }
            goIdle();
            return;
        }
        updateNotification();
    }

    /**
     * Why a queued task must not start right now, or "" when it can. This is where Wi-Fi only is
     * enforced, so the toggle on the settings screen holds for native downloads too.
     */
    private String holdReason() {
        if (!hasNetwork()) {
            return DownloadError.NETWORK;
        }
        if (DownloadSettings.wifiOnly(this) && !isUnmetered()) {
            return DownloadError.WAITING_WIFI;
        }
        return "";
    }

    /** The first task held for the network, or null. */
    private DownloadTask firstParked() {
        for (DownloadTask task : DownloadQueue.get(this).snapshot()) {
            if (task.state == DownloadTask.STATE_PAUSED
                    && (DownloadError.NETWORK.equals(task.errorCode)
                    || DownloadError.WAITING_WIFI.equals(task.errorCode))) {
                return task;
            }
        }
        return null;
    }

    private void park(DownloadTask task, String code) {
        task.state = DownloadTask.STATE_PAUSED;
        task.errorCode = code;
        task.errorMessage = DownloadError.message(this, code, "");
        task.bytesPerSecond = 0;
        task.updatedAt = System.currentTimeMillis();
        DownloadQueue.get(this).save();
        ExtractorHistory.progress(this, task.id, task.doneBytes, task.totalBytes, "paused", 0);
    }

    private void startTask(DownloadTask task) {
        task.state = DownloadTask.STATE_RUNNING;
        task.errorCode = "";
        task.errorMessage = "";
        task.updatedAt = System.currentTimeMillis();
        primary = task;
        acquireWakeLock();
        DownloadQueue.get(this).save();
        Download engine;
        if (task.audio != null) {
            engine = new MuxDownload(this, task, this);
        } else if (!android.text.TextUtils.isEmpty(task.manifestUrl)
                || !task.segmentUrls.isEmpty()) {
            engine = new SegmentDownload(this, task, this);
        } else {
            engine = new DownloadEngine(this, task, this);
        }
        engines.put(task.id, engine);
        Thread thread = new Thread(engine::start, "snapmedia-transfer-" + engines.size());
        thread.setDaemon(true);
        thread.start();
    }

    private void goIdle() {
        primary = null;
        releaseWakeLock();
        updateNotification();
        stopForegroundCompat();
        stopSelf();
    }

    // ---------------------------------------------------------------- engine callbacks

    @Override
    public void onProgress(DownloadTask task, long bytesPerSecond, long secondsLeft) {
        refreshWakeLock();
        long now = SystemClock.elapsedRealtime();
        if (now - lastNotificationAt >= NOTIFICATION_INTERVAL_MS) {
            lastNotificationAt = now;
            main.post(this::updateNotification);
        }
        if (now - lastQueueSaveAt >= QUEUE_SAVE_INTERVAL_MS) {
            lastQueueSaveAt = now;
            DownloadQueue.get(this).save();
        }
        if (now - lastHistoryAt >= HISTORY_INTERVAL_MS) {
            lastHistoryAt = now;
            ExtractorHistory.progress(this, task.id, task.doneBytes, task.totalBytes,
                    "downloading", bytesPerSecond);
        }
    }

    @Override
    public void onState(DownloadTask task) {
        if (task.state == DownloadTask.STATE_RUNNING || task.state == DownloadTask.STATE_SAVING) {
            main.post(this::updateNotification);
            return;
        }
        onControl(() -> finishTask(task));
    }

    private void finishTask(DownloadTask task) {
        engines.remove(task.id);
        if (primary != null && primary.id.equals(task.id)) {
            primary = null;
            for (Download running : engines.values()) {
                primary = running.task();
                break;
            }
        }
        releaseWakeLockIfIdle();
        DownloadQueue queue = DownloadQueue.get(this);
        queue.save();
        switch (task.state) {
            case DownloadTask.STATE_DONE:
                ExtractorHistory.finish(this, task.id, Downloads.savedLocation(task),
                        task.totalBytes > 0 ? task.totalBytes : task.doneBytes, "done");
                break;
            case DownloadTask.STATE_CANCELED:
                ExtractorHistory.progress(this, task.id, task.doneBytes, task.totalBytes,
                        "canceled", 0);
                break;
            case DownloadTask.STATE_FAILED:
                ExtractorHistory.progress(this, task.id, task.doneBytes, task.totalBytes,
                        "failed", 0);
                break;
            case DownloadTask.STATE_PAUSED:
                ExtractorHistory.progress(this, task.id, task.doneBytes, task.totalBytes,
                        "paused", 0);
                break;
            default:
                break;
        }
        updateNotification();
        pump();
    }

    // ---------------------------------------------------------------- notification

    private void ensureChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return;
        }
        NotificationManager manager =
                (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
        if (manager == null) {
            return;
        }
        // Called on every service start, not only on the first one: creating a channel again
        // under the same id is how Android renames it, and only the name and description are
        // taken from this call. The importance is read back first, so a user who turned
        // download notifications off stays off instead of being switched back on by a rename.
        NotificationChannel existing = manager.getNotificationChannel(CHANNEL_ID);
        int importance = existing != null
                ? existing.getImportance() : NotificationManager.IMPORTANCE_LOW;
        NotificationChannel channel = new NotificationChannel(CHANNEL_ID,
                getString(R.string.dl_notif_channel), importance);
        channel.setDescription(getString(R.string.dl_notif_channel_desc));
        channel.setShowBadge(false);
        manager.createNotificationChannel(channel);
    }

    private Notification.Builder builder() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            return new Notification.Builder(this, CHANNEL_ID);
        }
        //noinspection deprecation
        return new Notification.Builder(this);
    }

    private Notification buildNotification() {
        DownloadTask task = primary;
        Notification.Builder builder = builder()
                .setSmallIcon(android.R.drawable.stat_sys_download)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setContentIntent(openAppIntent());

        if (task == null) {
            builder.setContentTitle(getString(R.string.app_name))
                    .setContentText(getString(R.string.download_state_queued))
                    .setProgress(0, 0, true);
            return builder.build();
        }

        if (engines.size() > 1) {
            builder.setContentTitle(getString(R.string.dl_notif_title_many, engines.size()));
        } else {
            builder.setContentTitle(
                    getString(R.string.dl_notif_title_one, shorten(task.displayName())));
        }

        StringBuilder text = new StringBuilder();
        if (task.state == DownloadTask.STATE_SAVING) {
            text.append(getString(R.string.download_state_saving));
        } else if (task.state == DownloadTask.STATE_PAUSED) {
            if (DownloadError.WAITING_WIFI.equals(task.errorCode)) {
                text.append(getString(R.string.download_state_waiting_wifi));
            } else if (DownloadError.NETWORK.equals(task.errorCode)) {
                text.append(getString(R.string.download_state_waiting_network));
            } else {
                text.append(getString(R.string.download_state_paused));
            }
        } else {
            text.append(Formats.transfer(task.doneBytes, task.totalBytes));
            String speed = Formats.speed(task.bytesPerSecond);
            if (speed.length() > 0) {
                text.append(" - ").append(speed);
            }
            if (task.totalBytes > 0) {
                text.append(" - ").append(Formats.percent(task.doneBytes, task.totalBytes));
            }
        }
        if (pendingCount > 0) {
            text.append(" - ").append(getString(R.string.dl_notif_queued_count, pendingCount));
        }
        builder.setContentText(text.toString());

        if (task.totalBytes > 0) {
            builder.setProgress(100, task.percent(), false);
        } else {
            builder.setProgress(0, 0, true);
        }

        ensureActionIntents(task.id);
        if (task.state == DownloadTask.STATE_PAUSED) {
            builder.addAction(new Notification.Action.Builder(
                    android.R.drawable.ic_media_play,
                    getString(R.string.dl_notif_action_resume),
                    resumeIntent).build());
        } else {
            builder.addAction(new Notification.Action.Builder(
                    android.R.drawable.ic_media_pause,
                    getString(R.string.dl_notif_action_pause),
                    pauseIntent).build());
        }
        builder.addAction(new Notification.Action.Builder(
                android.R.drawable.ic_menu_close_clear_cancel,
                getString(R.string.dl_notif_action_cancel),
                cancelIntent).build());
        return builder.build();
    }

    private String shorten(String name) {
        if (name == null) {
            return "";
        }
        return name.length() <= 48 ? name : name.substring(0, 45) + "...";
    }

    private PendingIntent openAppIntent() {
        if (openIntent != null) {
            return openIntent;
        }
        Intent intent = getPackageManager().getLaunchIntentForPackage(getPackageName());
        if (intent == null) {
            intent = new Intent();
        }
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        openIntent = PendingIntent.getActivity(this, 0, intent, pendingFlags());
        return openIntent;
    }

    /** Builds the action intents for a task once and reuses them for every notification update. */
    private void ensureActionIntents(String taskId) {
        if (taskId == null || taskId.equals(intentsTaskId)) {
            return;
        }
        intentsTaskId = taskId;
        pauseIntent = serviceIntent(ACTION_PAUSE, taskId, 1);
        resumeIntent = serviceIntent(ACTION_RESUME, taskId, 2);
        cancelIntent = serviceIntent(ACTION_CANCEL, taskId, 3);
    }

    private PendingIntent serviceIntent(String action, String id, int requestCode) {
        Intent intent = Downloads.serviceIntent(this, action, id);
        return PendingIntent.getService(this, requestCode, intent, pendingFlags());
    }

    private int pendingFlags() {
        int flags = PendingIntent.FLAG_UPDATE_CURRENT;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags |= PendingIntent.FLAG_IMMUTABLE;
        }
        return flags;
    }

    private void updateNotification() {
        if (!foreground) {
            return;
        }
        NotificationManager manager =
                (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
        if (manager == null) {
            return;
        }
        try {
            manager.notify(NOTIFICATION_ID, buildNotification());
        } catch (Exception e) {
            Log.w(TAG, "could not update the notification", e);
        }
    }

    private void showForeground(Notification notification) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(NOTIFICATION_ID, notification,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC);
            } else {
                startForeground(NOTIFICATION_ID, notification);
            }
            foreground = true;
        } catch (Exception e) {
            Log.w(TAG, "could not go foreground", e);
        }
    }

    private void stopForegroundCompat() {
        foreground = false;
        try {
            stopForeground(true);
        } catch (Exception ignored) {
        }
    }

    // ---------------------------------------------------------------- power and network

    private void acquireWakeLock() {
        if (wakeLock != null && wakeLock.isHeld()) {
            return;
        }
        PowerManager manager = (PowerManager) getSystemService(Context.POWER_SERVICE);
        if (manager == null) {
            return;
        }
        wakeLock = manager.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "snapmedia:download");
        wakeLock.setReferenceCounted(false);
        try {
            wakeLock.acquire(WAKE_LOCK_TIMEOUT_MS);
            wakeLockTakenAt = SystemClock.elapsedRealtime();
        } catch (Exception e) {
            Log.w(TAG, "could not take a wake lock", e);
        }
    }

    /**
     * Takes the lock again while bytes are moving, so a download that runs longer than the timeout
     * stays awake and one that stalls lets the device sleep.
     */
    private void refreshWakeLock() {
        if (wakeLock == null) {
            return;
        }
        long now = SystemClock.elapsedRealtime();
        if (now - wakeLockTakenAt < WAKE_LOCK_REFRESH_MS) {
            return;
        }
        try {
            if (wakeLock.isHeld()) {
                wakeLock.release();
            }
            wakeLock.acquire(WAKE_LOCK_TIMEOUT_MS);
            wakeLockTakenAt = now;
        } catch (Exception e) {
            Log.w(TAG, "could not refresh the wake lock", e);
        }
    }

    private void releaseWakeLockIfIdle() {
        if (!engines.isEmpty()) {
            return;
        }
        releaseWakeLock();
    }

    private void releaseWakeLock() {
        if (wakeLock == null) {
            return;
        }
        try {
            if (wakeLock.isHeld()) {
                wakeLock.release();
            }
        } catch (Exception ignored) {
        }
        wakeLock = null;
    }

    private boolean hasNetwork() {
        ConnectivityManager manager =
                (ConnectivityManager) getSystemService(Context.CONNECTIVITY_SERVICE);
        if (manager == null) {
            return true;
        }
        try {
            Network network = manager.getActiveNetwork();
            if (network == null) {
                return false;
            }
            NetworkCapabilities capabilities = manager.getNetworkCapabilities(network);
            return capabilities != null
                    && capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET);
        } catch (Exception e) {
            return true;
        }
    }

    /** True when the active network is not metered, which is what Wi-Fi only actually means. */
    private boolean isUnmetered() {
        ConnectivityManager manager =
                (ConnectivityManager) getSystemService(Context.CONNECTIVITY_SERVICE);
        if (manager == null) {
            return true;
        }
        try {
            Network network = manager.getActiveNetwork();
            if (network == null) {
                return false;
            }
            NetworkCapabilities capabilities = manager.getNetworkCapabilities(network);
            return capabilities != null
                    && capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED);
        } catch (Exception e) {
            return true;
        }
    }

    private void registerNetworkCallback() {
        ConnectivityManager manager =
                (ConnectivityManager) getSystemService(Context.CONNECTIVITY_SERVICE);
        if (manager == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.N) {
            return;
        }
        networkCallback = new ConnectivityManager.NetworkCallback() {
            @Override
            public void onAvailable(Network network) {
                onControl(DownloadService.this::resumeAfterNetwork);
            }

            @Override
            public void onCapabilitiesChanged(Network network, NetworkCapabilities capabilities) {
                // Moving from mobile data to Wi-Fi is a capability change, not a new network.
                if (capabilities != null
                        && capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)) {
                    onControl(DownloadService.this::resumeAfterNetwork);
                }
            }
        };
        try {
            manager.registerDefaultNetworkCallback(networkCallback);
        } catch (Exception e) {
            Log.w(TAG, "could not watch the network", e);
            networkCallback = null;
        }
    }

    private void unregisterNetworkCallback() {
        if (networkCallback == null) {
            return;
        }
        ConnectivityManager manager =
                (ConnectivityManager) getSystemService(Context.CONNECTIVITY_SERVICE);
        if (manager != null) {
            try {
                manager.unregisterNetworkCallback(networkCallback);
            } catch (Exception ignored) {
            }
        }
        networkCallback = null;
    }

    /**
     * A network came back, or turned into an unmetered one: restart whatever was parked for the
     * network or for Wi-Fi only.
     */
    private void resumeAfterNetwork() {
        DownloadQueue queue = DownloadQueue.get(this);
        boolean changed = false;
        for (DownloadTask task : queue.snapshot()) {
            if (task.state != DownloadTask.STATE_PAUSED) {
                continue;
            }
            boolean parked = DownloadError.NETWORK.equals(task.errorCode)
                    || DownloadError.WAITING_WIFI.equals(task.errorCode);
            if (parked && holdReason().isEmpty()) {
                task.requeue();
                changed = true;
            }
        }
        if (changed) {
            queue.save();
            if (!foreground) {
                showForeground(buildNotification());
            }
        }
        pump();
    }

    // Kept for the sibling classes that only want the queue's view.
    static List<DownloadTask> unfinished(Context context) {
        return DownloadQueue.get(context.getApplicationContext()).unfinished();
    }
}
