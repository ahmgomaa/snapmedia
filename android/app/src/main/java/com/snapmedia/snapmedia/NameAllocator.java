package com.snapmedia.snapmedia;

import java.util.Collection;
import java.util.HashSet;
import java.util.Locale;
import java.util.Set;

/**
 * File names that survive a filesystem and a second download of the same video. Pure string work,
 * so it is unit tested on a plain JVM.
 */
public final class NameAllocator {

    private static final int MAX_BASE_LENGTH = 90;
    private static final String FALLBACK = "snapmedia-file";

    private NameAllocator() {
    }

    /** Replaces everything a FAT/exFAT card or a Downloads provider would refuse. */
    public static String sanitize(String name) {
        if (name == null) {
            return "";
        }
        String trimmed = name.trim();
        StringBuilder clean = new StringBuilder(trimmed.length());
        for (int i = 0; i < trimmed.length(); i++) {
            char c = trimmed.charAt(i);
            boolean control = c < 0x20 || c == 0x7f;
            boolean reserved = c == '/' || c == '\\' || c == ':' || c == '*' || c == '?'
                    || c == '"' || c == '<' || c == '>' || c == '|';
            if (control || reserved) {
                clean.append('_');
            } else {
                clean.append(c);
            }
        }
        String out = clean.toString();
        while (out.contains("__")) {
            out = out.replace("__", "_");
        }
        out = out.replaceAll("\\s+", " ").trim();
        // Windows and some providers refuse a name that ends in a dot or a space.
        while (out.endsWith(".") || out.endsWith(" ")) {
            out = out.substring(0, out.length() - 1);
        }
        return out;
    }

    public static String extensionOf(String name) {
        if (name == null) {
            return "";
        }
        int dot = name.lastIndexOf('.');
        if (dot <= 0 || dot == name.length() - 1) {
            return "";
        }
        String ext = name.substring(dot + 1).toLowerCase(Locale.US);
        if (ext.length() > 5) {
            return "";
        }
        for (int i = 0; i < ext.length(); i++) {
            if (!Character.isLetterOrDigit(ext.charAt(i))) {
                return "";
            }
        }
        return ext;
    }

    public static String stripExtension(String name) {
        if (name == null) {
            return "";
        }
        int dot = name.lastIndexOf('.');
        if (dot <= 0) {
            return name;
        }
        return name.substring(0, dot);
    }

    /**
     * Builds a display name from a title and an extension: sanitized, capped, and always carrying
     * the extension when one is known. The old code cut at 80 characters and could leave a file
     * called "Some very long video ti" with no extension at all.
     */
    public static String buildName(String title, String extension) {
        String ext = extension == null ? "" : extension.trim().toLowerCase(Locale.US);
        if (ext.startsWith(".")) {
            ext = ext.substring(1);
        }
        String base = sanitize(title);
        if (base.length() == 0) {
            base = FALLBACK;
        }
        String titleExt = extensionOf(base);
        if (titleExt.length() > 0 && titleExt.equals(ext)) {
            // The title already ends in the extension; keep it as it is.
            base = stripExtension(base);
        } else if (titleExt.length() > 0 && !ext.isEmpty() && looksLikeMediaExtension(titleExt)) {
            // "clip.webm" picked as mp4: drop the stale extension so the file is not clip.webm.mp4.
            base = stripExtension(base);
        }
        if (base.length() > MAX_BASE_LENGTH) {
            base = base.substring(0, MAX_BASE_LENGTH).trim();
            while (base.endsWith(".") || base.endsWith(" ")) {
                base = base.substring(0, base.length() - 1);
            }
        }
        if (base.length() == 0) {
            base = FALLBACK;
        }
        if (ext.isEmpty()) {
            return base;
        }
        return base + "." + ext;
    }

    /**
     * "Title.mp4" becomes "Title (1).mp4", then "Title (2).mp4". Case-insensitive, because the
     * Downloads provider on some devices is.
     */
    public static String unique(String desired, Collection<String> existing) {
        if (desired == null || desired.trim().length() == 0) {
            desired = FALLBACK;
        }
        Set<String> taken = new HashSet<>();
        if (existing != null) {
            for (String name : existing) {
                if (name != null) {
                    taken.add(name.toLowerCase(Locale.US));
                }
            }
        }
        if (!taken.contains(desired.toLowerCase(Locale.US))) {
            return desired;
        }
        String ext = extensionOf(desired);
        String base = stripExtension(desired);
        for (int i = 1; i < 1000; i++) {
            String candidate = base + " (" + i + ")" + (ext.isEmpty() ? "" : "." + ext);
            if (!taken.contains(candidate.toLowerCase(Locale.US))) {
                return candidate;
            }
        }
        String candidate = base + " (" + System.currentTimeMillis() + ")"
                + (ext.isEmpty() ? "" : "." + ext);
        return candidate;
    }

    private static boolean looksLikeMediaExtension(String ext) {
        switch (ext) {
            case "mp4":
            case "m4v":
            case "webm":
            case "mkv":
            case "mov":
            case "avi":
            case "3gp":
            case "flv":
            case "ts":
            case "mp3":
            case "m4a":
            case "aac":
            case "ogg":
            case "opus":
            case "wav":
            case "flac":
            case "jpg":
            case "jpeg":
            case "png":
            case "webp":
            case "gif":
                return true;
            default:
                return false;
        }
    }
}
