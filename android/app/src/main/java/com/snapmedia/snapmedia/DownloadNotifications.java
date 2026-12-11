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
    private static final String PREFS = "snapmedia_notifications";
    private static final String KEY_DENIED = "denied";

    private DownloadNotifications() {
    }

    /** True once the user has said no, so the app does not ask again on every share. */
    public static boolean deniedBefore(Context context) {
        return context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .getBoolean(KEY_DENIED, false);
    }

    private static void rememberDenial(Context context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit().putBoolean(KEY_DENIED, true).apply();
    }

    public static boolean granted(Context context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return true;
        }
        return context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)
                == PackageManager.PERMISSION_GRANTED;
    }

    /**
     * Asks once, when a download is actually about to start. A denial is remembered: asking on
     * every share would be nagging, and the user already answered.
     */
    public static void requestIfNeeded(Activity activity) {
        if (activity == null || granted(activity) || deniedBefore(activity)) {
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
            rememberDenial(context);
            Toast.makeText(context, R.string.download_notifications_denied,
                    Toast.LENGTH_LONG).show();
        }
    }
}
