package com.snapmedia.snapmedia;

import android.Manifest;
import android.app.Activity;
import android.content.Context;
import android.content.pm.PackageManager;
import android.os.Build;
import android.widget.Toast;

/**
 * Asks for the notification permission at the moment a download first needs it.
 *
 * On Android 13+ a download still runs without it, but the progress, the pause/cancel buttons and
 * the finished-or-failed notification are all invisible, which is why the app has to ask rather
 * than silently posting notifications nobody sees.
 */
public final class DownloadNotifications {

    public static final int REQUEST_CODE = 4301;

    private DownloadNotifications() {
    }

    public static boolean granted(Context context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return true;
        }
        return context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)
                == PackageManager.PERMISSION_GRANTED;
    }

    /** Asks once, if this device needs the permission and it is not granted yet. */
    public static void requestIfNeeded(Activity activity) {
        if (activity == null || granted(activity)) {
            return;
        }
        activity.requestPermissions(
                new String[]{Manifest.permission.POST_NOTIFICATIONS}, REQUEST_CODE);
    }

    /**
     * Called with the result: when the user said no, say what that means for downloads instead of
     * letting the progress quietly disappear.
     */
    public static void explainIfDenied(Context context, int requestCode, int[] grantResults) {
        if (requestCode != REQUEST_CODE) {
            return;
        }
        boolean allowed = grantResults.length > 0
                && grantResults[0] == PackageManager.PERMISSION_GRANTED;
        if (!allowed) {
            Toast.makeText(context, R.string.download_notifications_denied,
                    Toast.LENGTH_LONG).show();
        }
    }
}
