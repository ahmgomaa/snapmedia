package com.snapmedia.snapmedia;

import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import android.text.TextUtils;

import com.snapmedia.snapmedia.extractor.ExtractorRegistry;
import com.snapmedia.snapmedia.extractor.SiteExtractor;
import com.snapmedia.snapmedia.extractor.SiteFormat;
import com.snapmedia.snapmedia.extractor.VideoResult;

import java.util.ArrayList;
import java.util.List;

/**
 * Works out what a link offers. yt-dlp answers first for every link; a direct media URL and a
 * page whose HTML shows the file are the fallbacks when the extractor cannot read it.
 */
public final class FormatResolver {

    public interface Callback {
        void onResult(String title, List<MediaItem> items, String error);
    }

    private FormatResolver() {
    }

    public static void resolve(final Context context, final String link, final Callback callback) {
        final Handler ui = new Handler(Looper.getMainLooper());
        new Thread(new Runnable() {
            @Override
            public void run() {
                String title = hostOf(link);
                List<MediaItem> items = new ArrayList<>();
                String error = "";

                SiteExtractor site = ExtractorRegistry.find(link);
                if (site != null) {
                    try {
                        VideoResult found = site.extract(link);
                        if (found != null && !found.isEmpty()) {
                            if (!TextUtils.isEmpty(found.title)) {
                                title = found.title;
                            }
                            for (SiteFormat format : found.formats) {
                                MediaItem item = new MediaItem(format.url, link, title,
                                        format.mime, format.extension,
                                        format.kind == SiteFormat.AUDIO
                                                ? MediaItem.KIND_AUDIO : MediaItem.KIND_VIDEO,
                                        format.width, format.height, format.sizeBytes, site.name());
                                item.headers.putAll(format.headers);
                                items.add(item);
                            }
                        }
                    } catch (Throwable t) {
                        error = t.getMessage() == null ? "" : t.getMessage();
                    }
                }

                if (items.isEmpty()) {
                    MediaItem direct = MediaDetector.detect(link, link, null, null, "shared");
                    if (direct != null && !direct.isStream()) {
                        items.add(direct);
                        error = "";
                    } else {
                        String html = PageMediaFinder.fetch(link);
                        if (!TextUtils.isEmpty(html)) {
                            List<MediaItem> fromPage = PageMediaFinder.find(html, link, title);
                            if (!fromPage.isEmpty()) {
                                items.addAll(fromPage);
                                error = "";
                            }
                        }
                    }
                }

                if (items.isEmpty() && TextUtils.isEmpty(error)) {
                    error = context.getString(R.string.share_nothing_found);
                }

                final String foundTitle = title;
                final List<MediaItem> foundItems = items;
                final String foundError = error;
                ui.post(new Runnable() {
                    @Override
                    public void run() {
                        callback.onResult(foundTitle, foundItems, foundError);
                    }
                });
            }
        }, "format-resolver").start();
    }

    public static String hostOf(String link) {
        try {
            String host = android.net.Uri.parse(link).getHost();
            return host == null ? link : host;
        } catch (Exception e) {
            return link;
        }
    }
}
