package com.snapmedia.snapmedia;

import android.content.ContentResolver;
import android.content.ContentValues;
import android.content.Context;
import android.content.pm.PackageManager;
import android.media.MediaScannerConnection;
import android.net.Uri;
import android.os.Build;
import android.os.Environment;
import android.os.StatFs;
import android.provider.MediaStore;
import android.text.TextUtils;
import android.util.Log;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.List;

/**
 * Where a download lives while it is happening and where it ends up.
 *
 * Bytes are written to a part file in app storage, which needs no permission on any API level and
 * lets the engine seek around for parallel ranges. When the file is complete it is published into
 * the public Downloads/SnapMedia folder: through MediaStore on Android 10+, which needs no
 * permission, and as a plain file on older releases, which does need WRITE_EXTERNAL_STORAGE.
 */
public final class DownloadStorage {

    private static final String TAG = "SnapMediaStorage";
    /** Room left over beyond the file itself, so a nearly full disk fails before the write does. */
    private static final long SPACE_MARGIN = 32L * 1024L * 1024L;

    public interface Progress {
        void onPublishedBytes(long copied, long total);
    }

    private DownloadStorage() {
    }

    public static File partsDir(Context context) {
        File external = context.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS);
        File root = external != null ? external : context.getFilesDir();
        File dir = new File(new File(root, Downloader.FOLDER), ".parts");
        if (!dir.exists()) {
            //noinspection ResultOfMethodCallIgnored
            dir.mkdirs();
        }
        return dir;
    }

    public static String partPath(Context context, String fileName, String id) {
        String safe = NameAllocator.sanitize(fileName);
        if (safe.length() == 0) {
            safe = "download";
        }
        String suffix = id == null || id.length() < 4 ? String.valueOf(System.nanoTime())
                : id.substring(Math.max(0, id.length() - 6));
        return new File(partsDir(context), safe + "." + suffix + ".part").getAbsolutePath();
    }

    public static long freeBytes(File dir) {
        try {
            StatFs stats = new StatFs(dir.getAbsolutePath());
            return stats.getAvailableBytes();
        } catch (Exception e) {
            return -1L;
        }
    }

    /**
     * A readable reason the download cannot start, or "" when there is room. The message names
     * the numbers, because "download failed" tells nobody what to delete.
     */
    public static String spaceProblem(Context context, long neededBytes, File dir) {
        if (neededBytes <= 0) {
            return "";
        }
        long free = freeBytes(dir);
        if (free < 0) {
            return "";
        }
        long required = neededBytes + Math.max(SPACE_MARGIN, neededBytes / 20);
        if (free >= required) {
            return "";
        }
        return context.getString(R.string.download_error_space,
                Formats.bytes(required), Formats.bytes(free));
    }

    /** True when the finished file can be placed in the public Downloads folder. */
    public static boolean canPublish(Context context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            return true;
        }
        return context.checkSelfPermission(android.Manifest.permission.WRITE_EXTERNAL_STORAGE)
                == PackageManager.PERMISSION_GRANTED;
    }

    public static String permissionProblem(Context context) {
        if (canPublish(context)) {
            return "";
        }
        return context.getString(R.string.download_error_permission);
    }

    /** Display names already in Downloads/SnapMedia, so a repeat download does not overwrite. */
    public static List<String> existingNames(Context context) {
        List<String> names = new ArrayList<>();
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ContentResolver resolver = context.getContentResolver();
            Uri collection = MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY);
            String[] projection = {MediaStore.MediaColumns.DISPLAY_NAME};
            String selection = MediaStore.MediaColumns.RELATIVE_PATH + " LIKE ?";
            String[] args = {Environment.DIRECTORY_DOWNLOADS + "/" + Downloader.FOLDER + "%"};
            try (android.database.Cursor cursor = resolver.query(
                    collection, projection, selection, args, null)) {
                if (cursor != null) {
                    while (cursor.moveToNext()) {
                        String name = cursor.getString(0);
                        if (!TextUtils.isEmpty(name)) {
                            names.add(name);
                        }
                    }
                }
            } catch (Exception e) {
                Log.w(TAG, "could not list Downloads names", e);
            }
            return names;
        }
        File[] files = publicDir().listFiles();
        if (files != null) {
            for (File file : files) {
                names.add(file.getName());
            }
        }
        return names;
    }

    private static File publicDir() {
        return new File(Environment.getExternalStoragePublicDirectory(
                Environment.DIRECTORY_DOWNLOADS), Downloader.FOLDER);
    }

    /**
     * Moves the finished part file into the public folder and returns what the app should remember
     * about it: a content URI on Android 10+, an absolute path before that.
     */
    public static void publish(Context context, DownloadTask task, File part, Progress progress)
            throws IOException {
        String name = task.fileName == null ? "" : task.fileName.trim();
        if (name.length() == 0) {
            name = NameAllocator.buildName(task.title, task.extension);
        }
        // The queue reserves names, but the folder may already hold a file from an earlier session
        // whose queue entry was pruned. Ask the folder itself before the copy.
        name = NameAllocator.unique(name, existingNames(context));
        task.fileName = name;
        String mime = TextUtils.isEmpty(task.mime)
                ? MediaDetector.mimeFor(task.extension) : task.mime;
        long total = part.length();

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ContentResolver resolver = context.getContentResolver();
            Uri collection = MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY);
            ContentValues values = new ContentValues();
            values.put(MediaStore.MediaColumns.DISPLAY_NAME, name);
            values.put(MediaStore.MediaColumns.RELATIVE_PATH,
                    Environment.DIRECTORY_DOWNLOADS + "/" + Downloader.FOLDER);
            if (!TextUtils.isEmpty(mime)) {
                values.put(MediaStore.MediaColumns.MIME_TYPE, mime);
            }
            values.put(MediaStore.MediaColumns.IS_PENDING, 1);
            Uri uri = resolver.insert(collection, values);
            if (uri == null) {
                throw new IOException(context.getString(R.string.download_error_publish_no_entry));
            }
            boolean moved = false;
            try {
                try (OutputStream out = resolver.openOutputStream(uri)) {
                    if (out == null) {
                        throw new IOException(
                                context.getString(R.string.download_error_publish_no_entry));
                    }
                    copy(part, out, total, progress);
                }
                ContentValues done = new ContentValues();
                done.put(MediaStore.MediaColumns.IS_PENDING, 0);
                resolver.update(uri, done, null, null);
                task.savedUri = uri.toString();
                task.savedPath = name;
                moved = true;
            } finally {
                if (!moved) {
                    try {
                        resolver.delete(uri, null, null);
                    } catch (Exception ignored) {
                    }
                }
            }
        } else {
            File dir = publicDir();
            if (!dir.exists() && !dir.mkdirs()) {
                throw new IOException(context.getString(R.string.download_error_publish_no_folder));
            }
            File target = new File(dir, name);
            if (!part.renameTo(target)) {
                try (OutputStream out = new FileOutputStream(target)) {
                    copy(part, out, total, progress);
                }
                if (!part.delete()) {
                    Log.w(TAG, "could not remove the part file after copying");
                }
            }
            MediaScannerConnection.scanFile(context, new String[]{target.getAbsolutePath()},
                    mime == null ? null : new String[]{mime}, null);
            task.savedPath = target.getAbsolutePath();
            task.savedUri = "";
        }
    }

    private static void copy(File source, OutputStream out, long total, Progress progress)
            throws IOException {
        byte[] buffer = new byte[256 * 1024];
        long copied = 0;
        try (InputStream in = new FileInputStream(source)) {
            int read;
            while ((read = in.read(buffer)) > 0) {
                out.write(buffer, 0, read);
                copied += read;
                if (progress != null) {
                    progress.onPublishedBytes(copied, total);
                }
            }
            out.flush();
        }
    }

    public static void deletePart(DownloadTask task) {
        if (task == null || TextUtils.isEmpty(task.partPath)) {
            return;
        }
        File part = new File(task.partPath);
        if (part.exists() && !part.delete()) {
            Log.w(TAG, "could not delete " + part.getName());
        }
    }

    /** Removes a finished download from the public folder, for a cancel after it landed. */
    public static void deletePublished(Context context, DownloadTask task) {
        if (task == null) {
            return;
        }
        try {
            if (!TextUtils.isEmpty(task.savedUri) && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                context.getContentResolver().delete(Uri.parse(task.savedUri), null, null);
                return;
            }
            if (!TextUtils.isEmpty(task.savedPath)) {
                File file = new File(task.savedPath);
                if (file.exists()) {
                    //noinspection ResultOfMethodCallIgnored
                    file.delete();
                }
            }
        } catch (Exception e) {
            Log.w(TAG, "could not delete the published file", e);
        }
    }
}
