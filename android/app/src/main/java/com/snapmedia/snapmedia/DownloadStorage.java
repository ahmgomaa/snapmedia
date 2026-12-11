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

import android.os.ParcelFileDescriptor;

import java.io.File;
import java.io.FileDescriptor;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.io.RandomAccessFile;
import java.nio.ByteBuffer;
import java.nio.channels.FileChannel;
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

    /**
     * Where a running download writes its bytes. On Android 10+ that is the pending MediaStore
     * entry itself, so a finished file is made visible with one flag instead of being copied a
     * second time; below 10 it is a part file that gets renamed (or copied) at the end.
     */
    public interface Sink {
        long length() throws IOException;

        /** Writes bytes at an absolute offset. Segments call this from different threads. */
        void write(long position, byte[] buffer, int length) throws IOException;

        void truncate(long size) throws IOException;

        void sync() throws IOException;

        /** Closes the handle and keeps whatever was written, for a pause or a failure. */
        void close() throws IOException;

        /** Makes the finished file visible in Downloads. */
        void finish(Context context, DownloadTask task, Progress progress) throws IOException;

        /** Throws the partial file away. */
        void abort(Context context, DownloadTask task);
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

    /** Opens the sink for a task, reusing the pending entry or part file a previous run left. */
    public static Sink open(Context context, DownloadTask task) throws IOException {
        if (task.temporary || task.deferPublish) {
            // An intermediate stream never becomes a Downloads entry.
            return openPartFile(context, task);
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                return openMediaStore(context, task);
            } catch (IOException e) {
                // A provider that refuses a writable pending entry still has the part-file route.
                Log.w(TAG, "writing straight into Downloads failed, using a part file", e);
                task.pendingUri = "";
            }
        }
        return openPartFile(context, task);
    }

    private static Sink openMediaStore(Context context, DownloadTask task) throws IOException {
        ContentResolver resolver = context.getContentResolver();
        Uri uri = null;
        ParcelFileDescriptor descriptor = null;
        if (!TextUtils.isEmpty(task.pendingUri)) {
            try {
                uri = Uri.parse(task.pendingUri);
                descriptor = resolver.openFileDescriptor(uri, "rw");
            } catch (Exception e) {
                descriptor = null;
                uri = null;
            }
        }
        if (descriptor == null) {
            String name = NameAllocator.unique(task.fileName, existingNames(context));
            task.fileName = name;
            ContentValues values = new ContentValues();
            values.put(MediaStore.MediaColumns.DISPLAY_NAME, name);
            values.put(MediaStore.MediaColumns.RELATIVE_PATH,
                    Environment.DIRECTORY_DOWNLOADS + "/" + Downloader.FOLDER);
            String mime = TextUtils.isEmpty(task.mime)
                    ? MediaDetector.mimeFor(task.extension) : task.mime;
            if (!TextUtils.isEmpty(mime)) {
                values.put(MediaStore.MediaColumns.MIME_TYPE, mime);
            }
            values.put(MediaStore.MediaColumns.IS_PENDING, 1);
            uri = resolver.insert(MediaStore.Downloads.getContentUri(
                    MediaStore.VOLUME_EXTERNAL_PRIMARY), values);
            if (uri == null) {
                throw new IOException(context.getString(R.string.download_error_publish_no_entry));
            }
            descriptor = resolver.openFileDescriptor(uri, "rw");
            if (descriptor == null) {
                resolver.delete(uri, null, null);
                throw new IOException(context.getString(R.string.download_error_publish_no_entry));
            }
            task.pendingUri = uri.toString();
        }
        Sink sink = new MediaStoreSink(resolver, task, uri, descriptor);
        try {
            // Prove the descriptor is usable before the transfer starts: a provider that hands back
            // something unseekable, or that accepts the handle but takes no bytes, would otherwise
            // stall the download at 0%. Writing one byte at offset 0 and truncating is the smallest
            // honest test, and open() falls back to the part file when it fails.
            sink.length();
            sink.write(0L, new byte[]{0}, 1);
            sink.truncate(0L);
        } catch (IOException e) {
            sink.abort(context, task);
            throw e;
        }
        return sink;
    }

    private static Sink openPartFile(Context context, DownloadTask task) throws IOException {
        if (TextUtils.isEmpty(task.partPath)) {
            task.partPath = partPath(context, task.displayName(), task.id);
        }
        File part = new File(task.partPath);
        File parent = part.getParentFile();
        if (parent != null && !parent.exists() && !parent.mkdirs()) {
            throw new IOException(context.getString(R.string.download_error_no_folder));
        }
        return new PartFileSink(context, task, part);
    }

    /** Writes straight into a pending Downloads entry: no second copy at the end. */
    private static final class MediaStoreSink implements Sink {
        private final ContentResolver resolver;
        private final DownloadTask task;
        private final Uri uri;
        private ParcelFileDescriptor descriptor;
        private FileOutputStream output;
        private FileChannel channel;

        MediaStoreSink(ContentResolver resolver, DownloadTask task, Uri uri,
                       ParcelFileDescriptor descriptor) throws IOException {
            this.resolver = resolver;
            this.task = task;
            this.uri = uri;
            this.descriptor = descriptor;
            FileDescriptor fd = descriptor.getFileDescriptor();
            this.output = new FileOutputStream(fd);
            this.channel = output.getChannel();
        }

        @Override
        public long length() throws IOException {
            return channel == null ? 0L : channel.size();
        }

        @Override
        public void write(long position, byte[] buffer, int length) throws IOException {
            if (channel == null) {
                throw new IOException("download closed");
            }
            ByteBuffer bytes = ByteBuffer.wrap(buffer, 0, length);
            long at = position;
            int idleRounds = 0;
            while (bytes.hasRemaining()) {
                int written = channel.write(bytes, at);
                if (written <= 0) {
                    // A provider that accepts the descriptor but never takes the bytes would spin
                    // here forever, which is exactly how a download sits at 0% with no error.
                    if (++idleRounds > 3) {
                        throw new IOException("the provider did not accept a write");
                    }
                    continue;
                }
                idleRounds = 0;
                at += written;
            }
        }

        @Override
        public void truncate(long size) throws IOException {
            if (channel != null && channel.size() > size) {
                channel.truncate(size);
            }
        }

        @Override
        public void sync() throws IOException {
            if (channel != null) {
                channel.force(false);
            }
        }

        @Override
        public void close() throws IOException {
            closeQuietly();
        }

        @Override
        public void finish(Context context, DownloadTask task, Progress progress)
                throws IOException {
            closeQuietly();
            ContentValues done = new ContentValues();
            done.put(MediaStore.MediaColumns.IS_PENDING, 0);
            resolver.update(uri, done, null, null);
            task.savedUri = uri.toString();
            task.savedPath = task.fileName;
            task.pendingUri = "";
        }

        @Override
        public void abort(Context context, DownloadTask task) {
            closeQuietly();
            try {
                resolver.delete(uri, null, null);
            } catch (Exception e) {
                Log.w(TAG, "could not delete the pending entry", e);
            }
            task.pendingUri = "";
        }

        private void closeQuietly() {
            if (channel != null) {
                try {
                    channel.close();
                } catch (Exception ignored) {
                }
                channel = null;
            }
            if (output != null) {
                try {
                    output.close();
                } catch (Exception ignored) {
                }
                output = null;
            }
            if (descriptor != null) {
                try {
                    descriptor.close();
                } catch (Exception ignored) {
                }
                descriptor = null;
            }
        }
    }

    /** Writes into an app-storage part file, then moves it into Downloads at the end. */
    private static final class PartFileSink implements Sink {
        private final Context context;
        private final DownloadTask task;
        private final File part;
        private RandomAccessFile file;

        PartFileSink(Context context, DownloadTask task, File part) throws IOException {
            this.context = context;
            this.task = task;
            this.part = part;
            this.file = new RandomAccessFile(part, "rw");
        }

        @Override
        public long length() throws IOException {
            return file == null ? (part.exists() ? part.length() : 0L) : file.length();
        }

        @Override
        public void write(long position, byte[] buffer, int length) throws IOException {
            if (file == null) {
                throw new IOException("download closed");
            }
            file.seek(position);
            file.write(buffer, 0, length);
        }

        @Override
        public void truncate(long size) throws IOException {
            if (file != null && file.length() > size) {
                file.setLength(size);
            }
        }

        @Override
        public void sync() throws IOException {
            if (file != null) {
                file.getFD().sync();
            }
        }

        @Override
        public void close() throws IOException {
            if (file != null) {
                file.close();
                file = null;
            }
        }

        @Override
        public void finish(Context context, DownloadTask task, Progress progress)
                throws IOException {
            close();
            publish(context, task, part, progress);
            if (part.exists() && !part.delete()) {
                Log.w(TAG, "could not remove the part file after publishing");
            }
        }

        @Override
        public void abort(Context context, DownloadTask task) {
            try {
                close();
            } catch (Exception ignored) {
            }
            deletePart(task);
        }
    }

    public static void deletePart(DownloadTask task) {
        if (task == null) {
            return;
        }
        if (!TextUtils.isEmpty(task.partPath)) {
            deletePartFile(task);
        }
    }

    /** Removes the pending MediaStore entry of a task that was cancelled mid-download. */
    public static void deletePendingEntry(Context context, DownloadTask task) {
        if (task == null || TextUtils.isEmpty(task.pendingUri)) {
            return;
        }
        try {
            context.getContentResolver().delete(Uri.parse(task.pendingUri), null, null);
        } catch (Exception e) {
            Log.w(TAG, "could not delete the pending entry", e);
        }
        task.pendingUri = "";
    }

    private static void deletePartFile(DownloadTask task) {
        if (TextUtils.isEmpty(task.partPath)) {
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
