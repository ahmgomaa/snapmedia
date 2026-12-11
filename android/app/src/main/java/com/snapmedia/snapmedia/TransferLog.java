package com.snapmedia.snapmedia;

import android.content.Context;
import android.util.Log;

import java.io.File;
import java.io.FileOutputStream;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

/**
 * Keeps the last stretch of transfer trouble on the device so a failure can be read back later.
 *
 * The card shows one line about the download that just failed; this file holds the run-up to it -
 * the retries, the statuses, the hosts - which is what tells a throttling host apart from a dead
 * link when the same thing happens twice.
 *
 * Only hosts are written, never full URLs: a signed media URL carries the user's authorization in
 * its query, and a log is not the place for it.
 */
public final class TransferLog {

    private static final String TAG = "SnapMediaTransfer";
    private static final long MAX_LOG_BYTES = 128 * 1024;

    private TransferLog() {
    }

    /** Records a line in the transfer log and in logcat. Never throws. */
    public static void append(Context context, DownloadTask task, String line) {
        if (line == null || line.isEmpty()) {
            return;
        }
        String id = task == null ? "" : task.id + " ";
        Log.w(TAG, id + line);
        if (context == null) {
            return;
        }
        try {
            File dir = new File(context.getFilesDir(), "diagnostics");
            if (!dir.exists() && !dir.mkdirs()) {
                return;
            }
            File file = new File(dir, "transfer.log");
            if (file.length() > MAX_LOG_BYTES && !file.delete()) {
                return;
            }
            String row = new SimpleDateFormat("MM-dd HH:mm:ss", Locale.US).format(new Date())
                    + "  " + id + line + "\n";
            FileOutputStream out = new FileOutputStream(file, true);
            try {
                out.write(row.getBytes("UTF-8"));
            } finally {
                out.close();
            }
        } catch (Throwable ignored) {
            // A full disk or a closed directory is not worth a second failure.
        }
    }
}
