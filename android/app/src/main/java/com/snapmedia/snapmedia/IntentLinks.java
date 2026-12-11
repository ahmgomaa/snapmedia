package com.snapmedia.snapmedia;

import android.content.ClipData;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.text.TextUtils;

/**
 * Finds the link a sending app put in an intent.
 *
 * Share sheets, browsers and other apps are not consistent about where the URL goes: it can be the
 * intent data, EXTRA_TEXT, the subject, a clip item, or a custom extra such as "url". Both entry
 * points into the app - the share target and the deep-link filter - go through this one method so
 * they agree on what the link is.
 */
public final class IntentLinks {

    /** Flutter channel the app asks for its launch link on, and hears about later ones. */
    public static final String CHANNEL = "com.snapmedia.app/deep_link";

    /** Flutter asks once for the link the app was launched with. */
    public static final String METHOD_INITIAL = "getInitialLink";

    /** The native side tells Flutter about a link that arrived while it was running. */
    public static final String METHOD_ON_LINK = "onLink";

    private IntentLinks() {
    }

    /** The http(s) link in {@code intent}, or "" when it carries none. */
    public static String from(Context context, Intent intent) {
        return from(context, intent, null);
    }

    /**
     * The http(s) link in {@code intent}, or "" when it carries none. {@code extraLink} names an
     * extra to look at first, for the app's own callers that pass a link explicitly.
     */
    public static String from(Context context, Intent intent, String extraLink) {
        if (intent == null) {
            return "";
        }
        if (!TextUtils.isEmpty(extraLink)) {
            String direct = intent.getStringExtra(extraLink);
            if (isHttp(direct)) {
                return direct;
            }
        }
        // A VIEW intent - the browser or another app opening a link with SnapMedia - carries the
        // link as its data, and that is the whole intent.
        if (Intent.ACTION_VIEW.equals(intent.getAction())) {
            Uri data = intent.getData();
            if (data != null && isHttp(data.toString())) {
                return data.toString();
            }
        }
        String found = PageMediaFinder.firstUrlIn(charSequence(intent, Intent.EXTRA_TEXT));
        if (!found.isEmpty()) {
            return found;
        }
        found = PageMediaFinder.firstUrlIn(charSequence(intent, Intent.EXTRA_SUBJECT));
        if (!found.isEmpty()) {
            return found;
        }
        Uri data = intent.getData();
        if (data != null && isHttp(data.toString())) {
            return data.toString();
        }
        String dataString = intent.getDataString();
        if (dataString != null && isHttp(dataString)) {
            return dataString;
        }
        ClipData clip = intent.getClipData();
        if (clip != null) {
            for (int i = 0; i < clip.getItemCount(); i++) {
                ClipData.Item item = clip.getItemAt(i);
                if (item.getUri() != null && isHttp(item.getUri().toString())) {
                    return item.getUri().toString();
                }
                CharSequence text = item.coerceToText(context);
                found = PageMediaFinder.firstUrlIn(text == null ? "" : text.toString());
                if (!found.isEmpty()) {
                    return found;
                }
            }
        }
        Bundle extras = intent.getExtras();
        if (extras != null) {
            for (String key : extras.keySet()) {
                Object value = extras.get(key);
                if (value instanceof CharSequence) {
                    found = PageMediaFinder.firstUrlIn(value.toString());
                    if (!found.isEmpty()) {
                        return found;
                    }
                }
            }
        }
        return "";
    }

    public static boolean isHttp(String value) {
        return value != null && (value.startsWith("http://") || value.startsWith("https://"));
    }

    private static String charSequence(Intent intent, String key) {
        CharSequence value = intent.getCharSequenceExtra(key);
        return value == null ? "" : value.toString();
    }
}
