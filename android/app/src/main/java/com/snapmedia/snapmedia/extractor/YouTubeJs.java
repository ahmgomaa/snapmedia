package com.snapmedia.snapmedia.extractor;

import org.mozilla.javascript.Context;
import org.mozilla.javascript.Scriptable;
import org.mozilla.javascript.Undefined;

import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Runs YouTube's own player JavaScript to transform the signature ("sig") and the throttling
 * parameter ("n"). The JS is evaluated in Rhino on the device, exactly the technique the teardown
 * describes, our own implementation.
 */
final class YouTubeJs {

    private static final Pattern SIG_FUNCTION = Pattern.compile(
            "(?:function\\(\\w+\\)\\{|(\\w+)=function\\(\\w+\\)\\{)([\\s\\S]{50,4000}?a\\.split\\(\"\"\\))");
    private static final Pattern N_FUNCTION = Pattern.compile(
            "var\\s+(\\w+)\\s*=\\s*function\\(\\w+\\)\\{[\\s\\S]{0,3000}?\\.split\\(\"\"\\)");

    private final Scriptable scope;
    private final String sigFunction;
    private final String nFunction;

    YouTubeJs(String playerJs) {
        Scriptable created = null;
        Context context = Context.enter();
        try {
            context.setOptimizationLevel(-1);
            created = context.initStandardObjects();
            context.evaluateString(created, playerJs, "player.js", 1, null);
        } catch (Throwable ignored) {
            // A partial evaluation is still enough for most helper functions.
        } finally {
            Context.exit();
        }
        scope = created;
        sigFunction = findFunctionName(playerJs, "sig");
        nFunction = findFunctionName(playerJs, "n");
    }

    boolean canDecipher() {
        return sigFunction != null || nFunction != null;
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

    /** Finds the helper's name by matching the shape of the function that splits the string. */
    private static String findFunctionName(String js, String which) {
        if ("sig".equals(which)) {
            Matcher matcher = SIG_FUNCTION.matcher(js);
            if (matcher.find()) {
                String explicit = matcher.group(1);
                if (explicit != null && explicit.length() > 0) {
                    return explicit;
                }
            }
            return null;
        }
        Matcher matcher = N_FUNCTION.matcher(js);
        if (matcher.find()) {
            return matcher.group(1);
        }
        return null;
    }

    private static String quote(String value) {
        return "\"" + value.replace("\\", "\\\\").replace("\"", "\\\"") + "\"";
    }
}
