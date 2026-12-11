package com.snapmedia.snapmedia;

import android.Manifest;
import android.app.Activity;
import android.content.Context;
import android.content.pm.PackageManager;
import android.os.Build;
import android.widget.Toast;

/**
 * Asks for the storage grant the engine needs to put a finished file in the public Downloads
 * folder on Android 9 and older.
 *
 * From Android 10 the engine publishes through MediaStore and needs no grant. Below that it writes
 * a plain file into Download/SnapMedia, which does need WRITE_EXTERNAL_STORAGE: without it every
 * download is refused at the first write, which on a fresh install is every download.
 *
 * The engine still reports the refusal in words ({@link DownloadStorage#permissionProblem}) and the
 * app shows that message; this only asks first, so a fresh install is not refused for a grant
 * nobody requested.
 */
public final class StoragePermission {

    public static final int REQUEST_CODE = 4802;

    private StoragePermission() {
    }

    /** True on every release that publishes through MediaStore. */
    public static boolean granted(Context context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            return true;
        }
        return context.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE)
                == PackageManager.PERMISSION_GRANTED;
    }

    /** Asks once, when the engine is set up. The system remembers the answer. */
    public static void requestIfNeeded(Activity activity) {
        if (activity == null || granted(activity)) {
            return;
        }
        activity.requestPermissions(
                new String[]{Manifest.permission.WRITE_EXTERNAL_STORAGE}, REQUEST_CODE);
    }

    /**
     * Called with the result: a refusal is said out loud, because the next thing the user does is
     * tap Download and watch it fail with no idea why.
     */
    public static void explainIfDenied(Context context, int requestCode, int[] grantResults) {
        if (requestCode != REQUEST_CODE) {
            return;
        }
        boolean allowed = grantResults.length > 0
                && grantResults[0] == PackageManager.PERMISSION_GRANTED;
        if (!allowed) {
            Toast.makeText(context, R.string.download_error_permission, Toast.LENGTH_LONG).show();
        }
    }
}
