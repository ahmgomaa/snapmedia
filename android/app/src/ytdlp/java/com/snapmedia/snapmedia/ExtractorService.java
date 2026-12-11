package com.snapmedia.snapmedia;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.ContentValues;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.net.Uri;
import android.os.Build;
import android.os.Environment;
import android.os.IBinder;
import android.provider.MediaStore;
import android.text.TextUtils;

import androidx.annotation.Nullable;
import androidx.core.app.NotificationCompat;

import com.yausername.youtubedl_android.DownloadProgressCallback;
import com.yausername.youtubedl_android.YoutubeDL;
import com.yausername.youtubedl_android.YoutubeDLRequest;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.Locale;

/**
 * Runs a yt-dlp download in the background with a progress notification, then moves the
 * finished file into the public Download/SnapMedia folder and records it in history.
 */
public class ExtractorService extends Service {

    private static final String CHANNEL_ID = "snapmedia_downloads";
    /** The channel id this service used before the app was renamed to SnapMedia. */
    private static final String OLD_CHANNEL_ID = "clipvault_downloads";
    private static final int NOTIFICATION_ID = 4301;
    private static final int DONE_ID = 4302;

    private static final String EXTRA_URL = "extra_url";
    private static final String EXTRA_SELECTOR = "extra_selector";
    private static final String EXTRA_TITLE = "extra_title";
    private static final String EXTRA_MIME = "extra_mime";
    private static final String EXTRA_PAGE = "extra_page";

    public static void start(Context context, MediaItem item) {
        if (item == null || TextUtils.isEmpty(item.url)) {
            return;
        }
        Intent intent = new Intent(context, ExtractorService.class);
        intent.putExtra(EXTRA_URL, item.url);
        intent.putExtra(EXTRA_SELECTOR, item.formatSelector);
        intent.putExtra(EXTRA_TITLE, item.title);
        intent.putExtra(EXTRA_MIME, item.mime);
        intent.putExtra(EXTRA_PAGE, item.pageUrl);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.startForegroundService(intent);
        } else {
            context.startService(intent);
        }
    }

    @Nullable
    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent == null) {
            stopSelf();
            return START_NOT_STICKY;
        }
        final String url = intent.getStringExtra(EXTRA_URL);
        final String selector = intent.getStringExtra(EXTRA_SELECTOR);
        final String title = intent.getStringExtra(EXTRA_TITLE);
        final String mime = intent.getStringExtra(EXTRA_MIME);
        final String page = intent.getStringExtra(EXTRA_PAGE);
        if (TextUtils.isEmpty(url)) {
            stopSelf();
            return START_NOT_STICKY;
        }

        createChannel(this);
        String label = TextUtils.isEmpty(title) ? getString(R.string.app_name) : title;
        startInForeground(label);

        final String downloadId = "ex_" + System.currentTimeMillis();
        ExtractorHistory.add(this, downloadId, title, page, url, mime, "downloading");
        final String base = baseName(title);

        new Thread(new Runnable() {
            @Override
            public void run() {
                File workDir = workDir(ExtractorService.this);
                String published = "";
                String failure = "";
                try {
                    YoutubeDLRequest request = new YoutubeDLRequest(url);
                    if (!TextUtils.isEmpty(selector)) {
                        request.addOption("-f", selector);
                    }
                    request.addOption("-o", new File(workDir, base + ".%(ext)s").getAbsolutePath());
                    request.addOption("--no-mtime");
                    request.addOption("--no-playlist");
                    request.addOption("--no-warnings");
                    request.addOption("--merge-output-format", "mp4");
                    request.addOption("--no-part");
                    YoutubeDL.getInstance().execute(request, new DownloadProgressCallback() {
                        @Override
                        public void onProgressUpdate(float progress, long etaInSeconds, String line) {
                            int percent = (int) Math.max(0, Math.min(100, progress));
                            updateProgress(percent, label);
                        }
                    });
                } catch (Throwable t) {
                    failure = YtDlpEngine.friendlyError(ExtractorService.this, t);
                }

                File produced = newestFile(workDir, base);
                if (produced != null) {
                    String targetMime = TextUtils.isEmpty(mime) ? MediaDetector.mimeFor(
                            MediaDetector.extensionOf(produced.getName())) : mime;
                    published = publish(produced, produced.getName(), targetMime);
                }
                if (published.length() == 0 && failure.length() == 0) {
                    failure = getString(R.string.error_generic);
                }

                if (failure.length() == 0) {
                    ExtractorHistory.finish(ExtractorService.this, downloadId, published, 0L, "done");
                    notifyDone(label);
                } else {
                    ExtractorHistory.finish(ExtractorService.this, downloadId, "", 0L, "failed");
                    notifyFailed(label, failure);
                }
                stopSelf();
            }
        }, "ytdlp-download").start();

        return START_NOT_STICKY;
    }

    private void startInForeground(String label) {
        Notification notification = buildProgress(label, 0);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC);
        } else {
            startForeground(NOTIFICATION_ID, notification);
        }
    }

    private Notification buildProgress(String label, int percent) {
        Intent open = new Intent(this, MainActivity.class);
        open.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        PendingIntent pending = PendingIntent.getActivity(this, 0, open,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        return new NotificationCompat.Builder(this, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_download)
                .setContentTitle(label)
                .setContentText(getString(R.string.notification_downloading))
                .setContentIntent(pending)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setProgress(100, percent, percent <= 0)
                .build();
    }

    private void updateProgress(int percent, String label) {
        NotificationManager manager =
                (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
        if (manager != null) {
            manager.notify(NOTIFICATION_ID, buildProgress(label, percent));
        }
    }

    private void notifyDone(String label) {
        NotificationManager manager =
                (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
        if (manager == null) {
            return;
        }
        Intent open = new Intent(this, MainActivity.class);
        open.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        PendingIntent pending = PendingIntent.getActivity(this, 0, open,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        Notification notification = new NotificationCompat.Builder(this, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_download)
                .setContentTitle(label)
                .setContentText(getString(R.string.notification_done))
                .setContentIntent(pending)
                .setAutoCancel(true)
                .build();
        manager.notify(DONE_ID, notification);
        stopForegroundCompat();
    }

    private void notifyFailed(String label, String reason) {
        NotificationManager manager =
                (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
        if (manager != null) {
            Notification notification = new NotificationCompat.Builder(this, CHANNEL_ID)
                    .setSmallIcon(R.drawable.ic_download)
                    .setContentTitle(label)
                    .setContentText(reason)
                    .setStyle(new NotificationCompat.BigTextStyle().bigText(reason))
                    .setAutoCancel(true)
                    .build();
            manager.notify(DONE_ID, notification);
        }
        stopForegroundCompat();
    }

    private void stopForegroundCompat() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE);
        } else {
            stopForeground(true);
        }
    }

    public static void createChannel(Context context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return;
        }
        NotificationManager manager =
                (NotificationManager) context.getSystemService(Context.NOTIFICATION_SERVICE);
        if (manager == null) {
            return;
        }
        // Drop the channel the app used under its old name, but keep the user's choice: if they
        // had turned download notifications off, the replacement must stay off.
        int importance = NotificationManager.IMPORTANCE_LOW;
        NotificationChannel previous = manager.getNotificationChannel(OLD_CHANNEL_ID);
        if (previous != null) {
            if (previous.getImportance() == NotificationManager.IMPORTANCE_NONE) {
                importance = NotificationManager.IMPORTANCE_NONE;
            }
            manager.deleteNotificationChannel(OLD_CHANNEL_ID);
        }
        // Same rename as DownloadService: creating the channel again under the same id updates
        // its name and description and leaves everything else about it alone, including a
        // user's own choice about importance.
        NotificationChannel existing = manager.getNotificationChannel(CHANNEL_ID);
        if (existing != null) {
            importance = existing.getImportance();
        }
        NotificationChannel channel = new NotificationChannel(CHANNEL_ID,
                context.getString(R.string.notification_channel), importance);
        channel.setDescription(context.getString(R.string.notification_channel_desc));
        manager.createNotificationChannel(channel);
    }

    private static File workDir(Context context) {
        File dir = context.getExternalFilesDir("downloads");
        if (dir == null) {
            dir = new File(context.getFilesDir(), "downloads");
        }
        if (!dir.exists()) {
            dir.mkdirs();
        }
        return dir;
    }

    private static String baseName(String title) {
        String name = MediaDetector.cleanTitle(title);
        if (TextUtils.isEmpty(name)) {
            name = "snapmedia-" + System.currentTimeMillis();
        }
        StringBuilder clean = new StringBuilder();
        for (int i = 0; i < name.length(); i++) {
            char c = name.charAt(i);
            boolean ok = Character.isLetterOrDigit(c) || c == '.' || c == '_' || c == '-' || c == ' ';
            clean.append(ok ? c : '_');
        }
        String out = clean.toString().trim();
        if (out.length() == 0) {
            out = "snapmedia-" + System.currentTimeMillis();
        }
        return out.length() > 70 ? out.substring(0, 70) : out;
    }

    private static File newestFile(File dir, String base) {
        File[] files = dir.listFiles();
        if (files == null) {
            return null;
        }
        File newest = null;
        for (File file : files) {
            if (!file.isFile()) {
                continue;
            }
            String name = file.getName();
            if (!name.startsWith(base)) {
                continue;
            }
            if (name.endsWith(".part") || name.endsWith(".ytdl") || name.endsWith(".temp")) {
                continue;
            }
            if (newest == null || file.lastModified() > newest.lastModified()) {
                newest = file;
            }
        }
        return newest;
    }

    /** Copies the finished file into the public Downloads folder and returns its URI or path. */
    private String publish(File source, String displayName, String mime) {
        String safeMime = TextUtils.isEmpty(mime) ? "application/octet-stream" : mime;
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                ContentValues values = new ContentValues();
                values.put(MediaStore.MediaColumns.DISPLAY_NAME, displayName);
                values.put(MediaStore.MediaColumns.MIME_TYPE, safeMime);
                values.put(MediaStore.MediaColumns.RELATIVE_PATH,
                        Environment.DIRECTORY_DOWNLOADS + "/" + Downloader.FOLDER);
                Uri target = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values);
                if (target == null) {
                    return "";
                }
                OutputStream out = getContentResolver().openOutputStream(target);
                if (out == null) {
                    return "";
                }
                copy(source, out);
                source.delete();
                return target.toString();
            }
            File dir = new File(Environment.getExternalStoragePublicDirectory(
                    Environment.DIRECTORY_DOWNLOADS), Downloader.FOLDER);
            if (!dir.exists()) {
                dir.mkdirs();
            }
            File target = new File(dir, displayName);
            FileOutputStream out = new FileOutputStream(target);
            copy(source, out);
            source.delete();
            return target.getAbsolutePath();
        } catch (Throwable t) {
            return "";
        }
    }

    private void copy(File source, OutputStream out) throws Exception {
        InputStream in = new FileInputStream(source);
        try {
            byte[] buffer = new byte[64 * 1024];
            int read;
            while ((read = in.read(buffer)) > 0) {
                out.write(buffer, 0, read);
            }
            out.flush();
        } finally {
            in.close();
            out.close();
        }
    }
}
