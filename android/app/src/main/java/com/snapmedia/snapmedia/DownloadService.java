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

import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Keeps downloads alive when the app is not on screen: a foreground service with a real progress
 * notification, a wake lock while bytes are moving, and the queue as the single source of truth.
 *
 * The service runs one transfer at a time and pulls the next task from the queue when one ends.
 * Android can still kill the process; START_STICKY plus the persisted queue means the next start
 * resumes from the part file instead of starting over.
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
    private static final long NOTIFICATION_INTERVAL_MS = 900L;
    private static final long QUEUE_SAVE_INTERVAL_MS = 3000L;
    private static final long HISTORY_INTERVAL_MS = 2000L;

    private final ExecutorService control =
            Executors.newSingleThreadExecutor(runnable -> {
                Thread thread = new Thread(runnable, "snapmedia-control");
                thread.setDaemon(true);
                return thread;
            });
    private final Handler main = new Handler(Looper.getMainLooper());

    private volatile DownloadEngine engine;
    private volatile DownloadTask current;
    private volatile boolean foreground;
    private PowerManager.WakeLock wakeLock;
    private ConnectivityManager.NetworkCallback networkCallback;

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
        control.execute(() -> handle(action, id));
        return START_STICKY;
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    @Override
    public void onDestroy() {
        control.execute(() -> {
            DownloadEngine running = engine;
            if (running != null) {
                running.pause();
            }
            DownloadQueue.get(this).saveNow();
        });
        releaseWakeLock();
        unregisterNetworkCallback();
        control.shutdown();
        super.onDestroy();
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
        DownloadEngine running = engine;
        if (running != null && (id == null || matches(id))) {
            running.pause();
            return;
        }
        DownloadQueue queue = DownloadQueue.get(this);
        DownloadTask task = id == null ? null : queue.find(id);
        if (task != null && task.state == DownloadTask.STATE_QUEUED) {
            task.state = DownloadTask.STATE_PAUSED;
            task.updatedAt = System.currentTimeMillis();
            queue.save();
            ExtractorHistory.progress(this, task.id, task.doneBytes, task.totalBytes, "paused", 0);
        }
    }

    private void cancelTask(String id) {
        // counts are refreshed by pump() and finishTask()

        DownloadEngine running = engine;
        if (running != null && (id == null || matches(id))) {
            running.cancel();
            return;
        }
        DownloadQueue queue = DownloadQueue.get(this);
        DownloadTask task = id == null ? null : queue.find(id);
        if (task != null) {
            DownloadStorage.deletePart(task);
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
        DownloadTask task = id == null ? null : queue.find(id);
        if (task == null) {
            // No id means "resume everything that can be resumed".
            for (DownloadTask candidate : queue.snapshot()) {
                if (candidate.isResumable()) {
                    candidate.requeue();
                }
            }
            queue.save();
            return;
        }
        if (task.state == DownloadTask.STATE_RUNNING || task.state == DownloadTask.STATE_SAVING) {
            return;
        }
        if (task.state == DownloadTask.STATE_DONE) {
            return;
        }
        task.requeue();
        queue.save();
    }

    private boolean matches(String id) {
        DownloadTask task = current;
        return task != null && id != null && id.equals(task.id);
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
        if (engine != null) {
            refreshPendingCount();
            updateNotification();
            return;
        }
        DownloadQueue queue = DownloadQueue.get(this);
        refreshPendingCount();
        DownloadTask next = queue.nextQueued();
        if (next == null) {
            goIdle();
            return;
        }
        if (!hasNetwork()) {
            next.state = DownloadTask.STATE_PAUSED;
            next.errorCode = DownloadError.NETWORK;
            next.errorMessage = getString(R.string.download_error_network);
            next.updatedAt = System.currentTimeMillis();
            queue.save();
            ExtractorHistory.progress(this, next.id, next.doneBytes, next.totalBytes, "paused", 0);
            updateNotification();
            goIdleIfNothingRunning();
            return;
        }
        startTask(next);
    }

    private void startTask(DownloadTask task) {
        task.state = DownloadTask.STATE_RUNNING;
        task.errorCode = "";
        task.errorMessage = "";
        task.updatedAt = System.currentTimeMillis();
        current = task;
        acquireWakeLock();
        updateNotification();
        DownloadQueue.get(this).save();
        final DownloadEngine created = new DownloadEngine(this, task, this);
        engine = created;
        Thread thread = new Thread(created::start, "snapmedia-transfer");
        thread.setDaemon(true);
        thread.start();
    }

    private void goIdle() {
        current = null;
        engine = null;
        releaseWakeLock();
        updateNotification();
        stopForegroundCompat();
        stopSelf();
    }

    private void goIdleIfNothingRunning() {
        DownloadQueue queue = DownloadQueue.get(this);
        if (queue.activeCount() == 0 && !queue.hasQueued()) {
            goIdle();
        }
    }

    // ---------------------------------------------------------------- engine callbacks

    @Override
    public void onProgress(DownloadTask task, long bytesPerSecond, long secondsLeft) {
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
        control.execute(() -> finishTask(task));
    }

    private void finishTask(DownloadTask task) {
        engine = null;
        current = null;
        refreshPendingCount();
        releaseWakeLock();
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
        if (manager.getNotificationChannel(CHANNEL_ID) != null) {
            return;
        }
        NotificationChannel channel = new NotificationChannel(CHANNEL_ID,
                getString(R.string.dl_notif_channel), NotificationManager.IMPORTANCE_LOW);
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
        DownloadTask task = current;
        Notification.Builder builder = builder()
                .setSmallIcon(android.R.drawable.stat_sys_download)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setContentIntent(openAppIntent());

        int queued = pendingCount;

        if (task == null) {
            builder.setContentTitle(getString(R.string.app_name))
                    .setContentText(getString(R.string.download_state_queued))
                    .setProgress(0, 0, true);
            return builder.build();
        }

        String title = getString(R.string.dl_notif_title_one, shorten(task.displayName()));
        builder.setContentTitle(title);

        StringBuilder text = new StringBuilder();
        if (task.state == DownloadTask.STATE_SAVING) {
            text.append(getString(R.string.download_state_saving));
        } else if (task.state == DownloadTask.STATE_PAUSED) {
            text.append(getString(R.string.download_state_paused));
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
        if (queued > 0) {
            text.append(" - ").append(getString(R.string.dl_notif_queued_count, queued));
        }
        builder.setContentText(text.toString());

        if (task.totalBytes > 0) {
            builder.setProgress(100, task.percent(), false);
        } else {
            builder.setProgress(0, 0, true);
        }

        if (task.state == DownloadTask.STATE_PAUSED) {
            builder.addAction(new Notification.Action.Builder(
                    android.R.drawable.ic_media_play,
                    getString(R.string.dl_notif_action_resume),
                    serviceIntent(ACTION_RESUME, task.id, 2)).build());
        } else {
            builder.addAction(new Notification.Action.Builder(
                    android.R.drawable.ic_media_pause,
                    getString(R.string.dl_notif_action_pause),
                    serviceIntent(ACTION_PAUSE, task.id, 1)).build());
        }
        builder.addAction(new Notification.Action.Builder(
                android.R.drawable.ic_menu_close_clear_cancel,
                getString(R.string.dl_notif_action_cancel),
                serviceIntent(ACTION_CANCEL, task.id, 3)).build());
        return builder.build();
    }

    private String shorten(String name) {
        if (name == null) {
            return "";
        }
        return name.length() <= 48 ? name : name.substring(0, 45) + "...";
    }

    private PendingIntent openAppIntent() {
        Intent intent = getPackageManager().getLaunchIntentForPackage(getPackageName());
        if (intent == null) {
            intent = new Intent();
        }
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        int flags = PendingIntent.FLAG_UPDATE_CURRENT;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags |= PendingIntent.FLAG_IMMUTABLE;
        }
        return PendingIntent.getActivity(this, 0, intent, flags);
    }

    private PendingIntent serviceIntent(String action, String id, int requestCode) {
        Intent intent = Downloads.serviceIntent(this, action, id);
        int flags = PendingIntent.FLAG_UPDATE_CURRENT;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags |= PendingIntent.FLAG_IMMUTABLE;
        }
        return PendingIntent.getService(this, requestCode, intent, flags);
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
            wakeLock.acquire();
        } catch (Exception e) {
            Log.w(TAG, "could not take a wake lock", e);
        }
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

    private void registerNetworkCallback() {
        ConnectivityManager manager =
                (ConnectivityManager) getSystemService(Context.CONNECTIVITY_SERVICE);
        if (manager == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.N) {
            return;
        }
        networkCallback = new ConnectivityManager.NetworkCallback() {
            @Override
            public void onAvailable(Network network) {
                control.execute(DownloadService.this::resumeAfterNetwork);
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

    /** A network came back: restart what was parked because the connection dropped. */
    private void resumeAfterNetwork() {
        DownloadQueue queue = DownloadQueue.get(this);
        boolean changed = false;
        for (DownloadTask task : queue.snapshot()) {
            if (task.state == DownloadTask.STATE_PAUSED
                    && DownloadError.NETWORK.equals(task.errorCode)) {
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
