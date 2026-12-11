package com.snapmedia.snapmedia;

import android.content.Context;
import android.content.SharedPreferences;
import android.text.TextUtils;

import com.yausername.ffmpeg.FFmpeg;
import com.yausername.youtubedl_android.YoutubeDL;
import com.yausername.youtubedl_android.YoutubeDLRequest;
import com.yausername.youtubedl_android.mapper.VideoFormat;
import com.yausername.youtubedl_android.mapper.VideoInfo;

import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;

/** Wraps yt-dlp: start-up, format listing, and the selectors used for downloads. */
public final class YtDlpEngine {

    public static final String SELECTOR_BEST = "bv*+ba/b";

    private static final String PREFS = "snapmedia";
    private static final String KEY_UPDATED = "ytdlp_updated";

    private static volatile boolean ready;
    private static volatile boolean updating;
    private static volatile String initError = "";

    private YtDlpEngine() {
    }

    public static void initAsync(final Context context) {
        final Context app = context.getApplicationContext();
        new Thread(new Runnable() {
            @Override
            public void run() {
                try {
                    YoutubeDL.getInstance().init(app);
                    try {
                        FFmpeg.getInstance().init(app);
                    } catch (Throwable ignored) {
                        // Downloads still work; only merging and audio extraction need ffmpeg.
                    }
                    ready = true;
                } catch (Throwable t) {
                    initError = t.getMessage() == null ? "extractor failed to start" : t.getMessage();
                    return;
                }
                SharedPreferences prefs = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
                if (!prefs.getBoolean(KEY_UPDATED, false)) {
                    updating = true;
                    try {
                        YoutubeDL.getInstance().updateYoutubeDL(app);
                        prefs.edit().putBoolean(KEY_UPDATED, true).apply();
                    } catch (Throwable ignored) {
                        // An update failure is not fatal: the bundled yt-dlp still runs.
                    } finally {
                        updating = false;
                    }
                }
            }
        }, "ytdlp-init").start();
    }

    public static boolean isAvailable() {
        return true;
    }

    public static boolean isReady() {
        return ready;
    }

    public static boolean isUpdating() {
        return updating;
    }

    public static String initError() {
        return initError;
    }

    /** Waits a few seconds for start-up, so the picker can show a loading state instead of failing. */
    public static boolean awaitReady(long timeoutMillis) {
        long deadline = System.currentTimeMillis() + timeoutMillis;
        while (!ready && System.currentTimeMillis() < deadline) {
            if (initError.length() > 0) {
                return false;
            }
            try {
                Thread.sleep(120);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                return ready;
            }
        }
        return ready;
    }

    /** Every format the site reports, best first, plus a best-video-plus-best-audio entry. */
    public static List<MediaItem> formats(String url) throws Exception {
        if (!ready) {
            throw new IllegalStateException(initError.length() > 0 ? initError : "extractor not ready");
        }
        YoutubeDLRequest request = new YoutubeDLRequest(url);
        request.addOption("--no-playlist");
        request.addOption("--no-warnings");
        VideoInfo info = YoutubeDL.getInstance().getInfo(request);
        if (info == null) {
            throw new IllegalStateException("no information for that link");
        }
        String title = info.getTitle();
        if (TextUtils.isEmpty(title)) {
            title = info.getFulltitle();
        }
        if (TextUtils.isEmpty(title)) {
            title = FormatResolver.hostOf(url);
        }
        title = MediaDetector.cleanTitle(title);

        List<MediaItem> out = new ArrayList<>();
        out.add(new MediaItem(url, url, title, "video/mp4", "mp4", MediaItem.KIND_VIDEO,
                0, 0, 0L, "ytdlp", SELECTOR_BEST, true));

        List<VideoFormat> formats = info.getFormats();
        if (formats == null) {
            return out;
        }
        Set<String> seen = new HashSet<>();
        for (int i = 0; i < formats.size(); i++) {
            VideoFormat format = formats.get(i);
            if (format == null || TextUtils.isEmpty(format.getFormatId())) {
                continue;
            }
            String vcodec = format.getVcodec() == null ? "" : format.getVcodec();
            String acodec = format.getAcodec() == null ? "" : format.getAcodec();
            boolean hasVideo = vcodec.length() > 0 && !"none".equals(vcodec);
            boolean hasAudio = acodec.length() > 0 && !"none".equals(acodec);
            String ext = format.getExt() == null ? "" : format.getExt();
            int height = format.getHeight();
            long size = format.getFilesize() > 0 ? format.getFilesize() : format.getFileSizeApproximate();
            String mime = MediaDetector.mimeFor(ext);

            if (!hasVideo && !hasAudio) {
                continue;
            }
            if (!hasVideo) {
                String key = "audio:" + ext + ":" + format.getAbr();
                if (!seen.add(key)) {
                    continue;
                }
                out.add(new MediaItem(url, url, title, TextUtils.isEmpty(mime) ? "audio/*" : mime,
                        ext, MediaItem.KIND_AUDIO, 0, 0, size, "ytdlp", format.getFormatId(), true));
            } else {
                String key = "video:" + height + ":" + ext;
                if (!seen.add(key)) {
                    continue;
                }
                String selector = hasAudio
                        ? format.getFormatId()
                        : format.getFormatId() + "+bestaudio/" + format.getFormatId();
                out.add(new MediaItem(url, url, title, TextUtils.isEmpty(mime) ? "video/*" : mime,
                        ext, MediaItem.KIND_VIDEO, format.getWidth(), height, size, "ytdlp",
                        selector, true));
            }
            if (out.size() > 30) {
                break;
            }
        }
        Collections.sort(out, new Comparator<MediaItem>() {
            @Override
            public int compare(MediaItem a, MediaItem b) {
                boolean bestA = SELECTOR_BEST.equals(a.formatSelector);
                boolean bestB = SELECTOR_BEST.equals(b.formatSelector);
                if (bestA != bestB) {
                    return bestA ? -1 : 1;
                }
                if (a.kind != b.kind) {
                    return a.kind == MediaItem.KIND_VIDEO ? -1 : 1;
                }
                return Integer.compare(b.height, a.height);
            }
        });
        return out;
    }

    /** Turns a yt-dlp failure into one short line for the picker. */
    public static String friendlyError(Context context, Throwable error) {
        String message = error == null || error.getMessage() == null
                ? "" : error.getMessage().toLowerCase(Locale.US);
        if (message.contains("sign in") || message.contains("log in") || message.contains("login")
                || message.contains("private") || message.contains("members-only")
                || message.contains("cookies") || message.contains("age")) {
            return context.getString(R.string.error_sign_in);
        }
        if (message.contains("unsupported url") || message.contains("no suitable extractor")) {
            return context.getString(R.string.error_unsupported);
        }
        if (message.contains("unavailable") || message.contains("not available")
                || message.contains("removed") || message.contains("blocked")) {
            return context.getString(R.string.error_unavailable);
        }
        return context.getString(R.string.error_generic);
    }
}
