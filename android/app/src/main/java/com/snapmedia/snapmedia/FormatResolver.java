package com.snapmedia.snapmedia;

import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import android.text.TextUtils;

import com.snapmedia.snapmedia.extractor.site.HttpFetcher;
import com.snapmedia.snapmedia.extractor.site.Kind;
import com.snapmedia.snapmedia.extractor.site.MediaFormat;
import com.snapmedia.snapmedia.extractor.site.MediaResult;
import com.snapmedia.snapmedia.extractor.site.Site;
import com.snapmedia.snapmedia.extractor.site.SiteFailure;
import com.snapmedia.snapmedia.extractor.site.Sites;

import java.util.ArrayList;
import java.util.List;

/**
 * Works out what a link offers.
 *
 * A link a site engine claims is answered by that engine and nothing else: if the engine fails, the
 * person reads why, and no older code quietly tries instead. Only an ordinary page - one no engine
 * claims - goes on to the direct-media and page-scan paths.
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

                Site site = Sites.find(link);
                boolean pending = false;
                if (site != null) {
                    try {
                        MediaResult found = site.resolve(link, new HttpFetcher());
                        if (!TextUtils.isEmpty(found.title)) {
                            title = found.title;
                        }
                        for (MediaFormat format : found.formats) {
                            items.add(itemOf(format, link, title, Sites.displayName(found.site)));
                        }
                    } catch (SiteFailure failure) {
                        error = failure.sentence;
                    } catch (Throwable t) {
                        error = "Something went wrong reading that link. Try again in a moment.";
                    }
                } else if (Sites.isPending(link)) {
                    // The site is known and its engine is not written yet. Say so rather than
                    // letting another reader guess at the page.
                    pending = true;
                    error = Sites.pendingFailure().sentence;
                } else if (YtDlpEngine.isAvailable() && YtDlpEngine.awaitReady(3000)) {
                    try {
                        List<MediaItem> extracted = YtDlpEngine.formats(link);
                        if (extracted != null && !extracted.isEmpty()) {
                            items.addAll(extracted);
                            if (!TextUtils.isEmpty(extracted.get(0).title)) {
                                title = extracted.get(0).title;
                            }
                            error = "";
                        }
                    } catch (Throwable t) {
                        error = YtDlpEngine.friendlyError(context, t);
                    }
                }

                if (items.isEmpty() && !pending) {
                    MediaItem direct = MediaDetector.detect(link, link, null, null, "shared");
                    boolean hls = direct != null
                            && (MediaDetector.isHlsUrl(link) || MediaDetector.isDashUrl(link));
                    if (direct != null && (!direct.isStream() || hls)) {
                        items.add(direct);
                        error = "";
                    } else if (site == null) {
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

    /** One contract row as the picker's item. */
    private static MediaItem itemOf(MediaFormat format, String link, String title, String siteName) {
        MediaItem item = new MediaItem(format.url, link, title, format.mime, format.container,
                format.kind == Kind.AUDIO ? MediaItem.KIND_AUDIO : MediaItem.KIND_VIDEO,
                format.width, format.height, format.sizeBytes, siteName);
        item.sizeApproximate = format.sizeApproximate;
        item.headers.putAll(format.headers);
        // The audio stream the site paired with this video-only row travels with it, so the picker
        // can offer the joined file and the engine has what it needs to fetch both halves.
        if (format.pair != null && !format.pair.isEmpty()) {
            item.audioUrl = format.pair.url;
            item.audioMime = format.pair.mime;
            item.audioExtension = format.pair.container;
            item.audioHeaders.putAll(format.pair.headers);
        }
        return item;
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
