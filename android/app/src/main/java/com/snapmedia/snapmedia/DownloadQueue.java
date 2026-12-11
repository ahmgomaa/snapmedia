package com.snapmedia.snapmedia;

import android.content.Context;
import android.util.Log;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.charset.Charset;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * The queue that outlives the app: every task is written to a JSON file in app storage, so a
 * download that was halfway through when Android killed the process comes back paused and
 * resumable instead of vanishing.
 *
 * All disk work happens off the caller's thread. Reading and writing on the main thread was the
 * old ExtractorHistory's worst habit, and this queue is bigger.
 */
public final class DownloadQueue {

    private static final String TAG = "SnapMediaQueue";
    private static final String FILE_NAME = "download_queue.json";
    private static final Charset UTF8 = Charset.forName("UTF-8");
    private static final int MAX_TASKS = 120;

    private static volatile DownloadQueue instance;

    private final File file;
    private final List<DownloadTask> tasks = new ArrayList<>();
    private final ExecutorService writer =
            Executors.newSingleThreadExecutor(runnable -> {
                Thread thread = new Thread(runnable, "snapmedia-queue-writer");
                thread.setDaemon(true);
                return thread;
            });
    private boolean loaded = false;
    private boolean writePending = false;

    private DownloadQueue(File file) {
        this.file = file;
    }

    public static DownloadQueue get(Context context) {
        DownloadQueue local = instance;
        if (local == null) {
            synchronized (DownloadQueue.class) {
                local = instance;
                if (local == null) {
                    local = new DownloadQueue(
                            new File(context.getApplicationContext().getFilesDir(), FILE_NAME));
                    instance = local;
                }
            }
        }
        return local;
    }

    private synchronized void ensureLoaded() {
        if (loaded) {
            return;
        }
        loaded = true;
        if (!file.exists()) {
            return;
        }
        String raw;
        try {
            raw = readFile(file);
        } catch (IOException e) {
            Log.w(TAG, "could not read the queue file", e);
            return;
        }
        if (raw == null || raw.trim().length() == 0) {
            return;
        }
        try {
            JSONArray array = new JSONArray(raw);
            for (int i = 0; i < array.length(); i++) {
                JSONObject entry = array.optJSONObject(i);
                if (entry == null) {
                    continue;
                }
                DownloadTask task = DownloadTask.fromJson(entry);
                if (task.id == null || task.id.length() == 0) {
                    continue;
                }
                // A task the process died in the middle of is not running any more. It goes back
                // to the queue and picks up from its part file when the service starts again.
                if (task.state == DownloadTask.STATE_RUNNING || task.state == DownloadTask.STATE_SAVING) {
                    task.state = DownloadTask.STATE_QUEUED;
                }
                tasks.add(task);
            }
        } catch (JSONException e) {
            Log.w(TAG, "queue file was not valid JSON; starting empty", e);
        }
    }

    public synchronized List<DownloadTask> snapshot() {
        ensureLoaded();
        return new ArrayList<>(tasks);
    }

    public synchronized DownloadTask find(String id) {
        ensureLoaded();
        if (id == null) {
            return null;
        }
        for (DownloadTask task : tasks) {
            if (id.equals(task.id)) {
                return task;
            }
        }
        return null;
    }

    public synchronized void add(DownloadTask task) {
        ensureLoaded();
        tasks.add(0, task);
        prune();
        saveLocked();
    }

    public synchronized void remove(String id) {
        ensureLoaded();
        for (int i = 0; i < tasks.size(); i++) {
            if (tasks.get(i).id.equals(id)) {
                tasks.remove(i);
                saveLocked();
                return;
            }
        }
    }

    public synchronized DownloadTask nextQueued() {
        ensureLoaded();
        for (DownloadTask task : tasks) {
            if (task.state == DownloadTask.STATE_QUEUED) {
                return task;
            }
        }
        return null;
    }

    public synchronized boolean hasQueued() {
        ensureLoaded();
        for (DownloadTask task : tasks) {
            if (task.state == DownloadTask.STATE_QUEUED) {
                return true;
            }
        }
        return false;
    }

    public synchronized int activeCount() {
        ensureLoaded();
        int count = 0;
        for (DownloadTask task : tasks) {
            if (task.isActive()) {
                count++;
            }
        }
        return count;
    }

    public synchronized List<DownloadTask> unfinished() {
        ensureLoaded();
        List<DownloadTask> out = new ArrayList<>();
        for (DownloadTask task : tasks) {
            if (!task.isFinished()) {
                out.add(task);
            }
        }
        return out;
    }

    /** Names already spoken for by queued or running tasks, so two shares never collide. */
    public synchronized List<String> reservedNames(String exceptId) {
        ensureLoaded();
        List<String> names = new ArrayList<>();
        for (DownloadTask task : tasks) {
            if (exceptId != null && exceptId.equals(task.id)) {
                continue;
            }
            if (task.isFinished() || task.fileName == null || task.fileName.length() == 0) {
                continue;
            }
            names.add(task.fileName);
        }
        return names;
    }

    /** Writes the queue on a background thread. Safe to call on every progress tick. */
    public void save() {
        synchronized (this) {
            ensureLoaded();
            if (writePending) {
                return;
            }
            writePending = true;
        }
        writer.execute(() -> {
            synchronized (DownloadQueue.this) {
                writePending = false;
            }
            writeNow();
        });
    }

    /** Writes on the calling thread. Only for shutdown, where a background write would be lost. */
    public synchronized void saveNow() {
        ensureLoaded();
        writeLocked();
    }

    private void saveLocked() {
        save();
    }

    private void writeNow() {
        synchronized (this) {
            writeLocked();
        }
    }

    private void writeLocked() {
        JSONArray array = new JSONArray();
        for (DownloadTask task : tasks) {
            try {
                array.put(task.toJson());
            } catch (JSONException e) {
                Log.w(TAG, "skipping a task that would not serialise", e);
            }
        }
        String body = array.toString();
        File temp = new File(file.getParentFile(), FILE_NAME + ".tmp");
        try {
            writeFile(temp, body);
            if (!temp.renameTo(file)) {
                // Some filesystems refuse a rename over an existing file.
                if (file.exists() && !file.delete()) {
                    Log.w(TAG, "could not replace the queue file");
                }
                if (!temp.renameTo(file)) {
                    writeFile(file, body);
                    temp.delete();
                }
            }
        } catch (IOException e) {
            Log.w(TAG, "could not write the queue file", e);
        }
    }

    private void prune() {
        if (tasks.size() <= MAX_TASKS) {
            return;
        }
        for (int i = tasks.size() - 1; i >= 0 && tasks.size() > MAX_TASKS; i--) {
            if (tasks.get(i).isFinished()) {
                tasks.remove(i);
            }
        }
    }

    private static String readFile(File file) throws IOException {
        if (file.length() > 64L * 1024L * 1024L) {
            // Refusing to read a large queue silently threw away every pending download; the file
            // only gets this big if something else went wrong.
            Log.w(TAG, "queue file is " + file.length() + " bytes; loading it anyway");
        }
        try (FileInputStream in = new FileInputStream(file)) {
            byte[] buffer = new byte[(int) Math.max(16, file.length())];
            int read = 0;
            while (read < buffer.length) {
                int count = in.read(buffer, read, buffer.length - read);
                if (count < 0) {
                    break;
                }
                read += count;
            }
            return new String(buffer, 0, read, UTF8);
        }
    }

    private static void writeFile(File target, String body) throws IOException {
        File parent = target.getParentFile();
        if (parent != null && !parent.exists() && !parent.mkdirs()) {
            throw new IOException("no folder for " + target.getName());
        }
        try (FileOutputStream out = new FileOutputStream(target)) {
            out.write(body.getBytes(UTF8));
            out.flush();
            out.getFD().sync();
        }
    }
}
