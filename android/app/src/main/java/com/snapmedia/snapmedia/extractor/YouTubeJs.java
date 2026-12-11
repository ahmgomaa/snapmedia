package com.snapmedia.snapmedia.extractor;

import org.mozilla.javascript.Context;
import org.mozilla.javascript.Scriptable;
import org.mozilla.javascript.Undefined;

import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Runs YouTube's own player JavaScript to transform the signature ("sig") and the throttling
 * parameter ("n"). The script is evaluated in Rhino on the device; nothing is reimplemented.
 *
 * How well this works depends on the player build YouTube is serving. Older builds expose the two
 * helpers as plainly named functions that split the string, and the patterns below find them.
 * Newer web builds ship the player behind an obfuscated string table and a dispatched VM, where
 * neither helper is a recognisable named function; for those this class reports that it cannot
 * decipher and the extractor keeps the formats that arrived already signed.
 *
 * The Android and iOS clients (the ones that answer without a token) return media URLs with the
 * signature already applied and no "n" parameter, so on the path the app actually uses this class
 * is not needed. It stays for the web clients and for the day that changes.
 */
final class YouTubeJs {

    /** yt-dlp's signature-name pattern: the helper handed to set("signature", ...). */
    private static final Pattern SIG_CALL =
            Pattern.compile("\\bc\\s*&&\\s*d\\.set\\([^,]+,\\s*(?:encodeURIComponent\\()?\\s*\\(?([A-Za-z0-9_$]+)\\(");
    private static final Pattern SIG_PIPE = Pattern.compile("\\.sig\\|\\|([A-Za-z0-9_$]+)\\(");
    private static final Pattern SIG_FALLBACK = Pattern.compile(
            "([A-Za-z0-9_$]+)\\s*=\\s*function\\([A-Za-z0-9_$]+\\)\\{[\\s\\S]{50,4000}?a\\.split\\(\"\"\\)");

    /** The helper the player calls on the "n" parameter. */
    private static final Pattern N_CALL = Pattern.compile(
            "\\.get\\(\"n\"\\)\\)?&&\\([A-Za-z0-9_$]+=\\s*([A-Za-z0-9_$]+)(?:\\[[0-9]+\\])?\\(");
    private static final Pattern N_SET = Pattern.compile(
            "\\.set\\(\"n\",\\s*([A-Za-z0-9_$]+)\\(");
    private static final Pattern N_FALLBACK = Pattern.compile(
            "var\\s+([A-Za-z0-9_$]+)\\s*=\\s*function\\([A-Za-z0-9_$]+\\)\\{[\\s\\S]{0,3000}?\\.split\\(\"\"\\)");

    private final Scriptable scope;
    private final String sigFunction;
    private final String nFunction;

    YouTubeJs(String playerJs) {
        Scriptable created = null;
        Context context = Context.enter();
        try {
            context.setOptimizationLevel(-1);
            context.setLanguageVersion(Context.VERSION_ES6);
            created = context.initStandardObjects();
            context.evaluateString(created, playerJs, "player.js", 1, null);
        } catch (Throwable ignored) {
            // A partial evaluation still leaves the helper functions defined.
        } finally {
            Context.exit();
        }
        scope = created;
        sigFunction = firstHit(playerJs, SIG_CALL, SIG_PIPE, SIG_FALLBACK);
        nFunction = firstHit(playerJs, N_CALL, N_SET, N_FALLBACK);
    }

    /** True when at least one of the two transforms can be run. */
    boolean canDecipher() {
        return sigFunction != null || nFunction != null;
    }

    boolean canDecipherSignature() {
        return sigFunction != null;
    }

    String decipherSignature(String sig) {
        return call(sigFunction, sig);
    }

    String decipherN(String n) {
        return call(nFunction, n);
    }

    private String call(String functionName, String input) {
        if (functionName == null || input == null || input.length() == 0 || scope == null) {
            return null;
        }
        Context context = Context.enter();
        try {
            context.setOptimizationLevel(-1);
            context.setLanguageVersion(Context.VERSION_ES6);
            Object value = context.evaluateString(scope,
                    functionName + "(" + quote(input) + ")", "decipher", 1, null);
            if (value instanceof CharSequence) {
                String out = value.toString();
                return out.length() == 0 ? null : out;
            }
            if (value == null || value instanceof Undefined) {
                return null;
            }
            return value.toString();
        } catch (Throwable t) {
            return null;
        } finally {
            Context.exit();
        }
    }

    private static String firstHit(String js, Pattern... patterns) {
        for (Pattern pattern : patterns) {
            Matcher matcher = pattern.matcher(js);
            if (matcher.find()) {
                String name = matcher.group(1);
                if (name != null && name.length() > 0) {
                    return name;
                }
            }
        }
        return null;
    }

    private static String quote(String value) {
        return "\"" + value.replace("\\", "\\\\").replace("\"", "\\\"") + "\"";
    }
}
