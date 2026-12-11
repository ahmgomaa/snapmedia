package com.snapmedia.snapmedia.extractor.site;

import com.snapmedia.snapmedia.extractor.site.facebook.FacebookSite;
import com.snapmedia.snapmedia.extractor.site.instagram.InstagramSite;
import com.snapmedia.snapmedia.extractor.site.tiktok.TikTokSite;
import com.snapmedia.snapmedia.extractor.site.x.XSite;
import com.snapmedia.snapmedia.extractor.site.youtube.YouTubeSite;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/**
 * The sites this app can read, and the ones it knows about but cannot read yet.
 *
 * A site that is not rebuilt yet says so. It never falls back to an older extractor: an old engine
 * kept "just in case" is exactly what the rebuild exists to remove, and a link that quietly resolves
 * through code nobody maintains is worse than an honest "not yet".
 */
public final class Sites {

    /** Sites with an engine: the order is the order they are offered. */
    private static final Map<String, Site> BUILT = new LinkedHashMap<>();
    /** Sites the app recognises, with the engine still to come. */
    private static final Map<String, String[]> PENDING = new LinkedHashMap<>();

    static {
        register(new YouTubeSite());
        register(new TikTokSite());
        register(new FacebookSite());
        register(new InstagramSite());
        register(new XSite());
    }

    private Sites() {
    }

    /** Adds an engine. Called once per site, here, so the set of live sites is one list. */
    public static synchronized void register(Site site) {
        BUILT.put(site.id(), site);
        Router.register(site);
    }

    /** The engine that owns this link, or null. */
    public static Site find(String url) {
        return Router.find(url);
    }

    /** True when the app knows the site but has no engine for it yet. */
    public static boolean isPending(String url) {
        String host = hostOf(url);
        if (host.length() == 0) {
            return false;
        }
        for (String[] hosts : PENDING.values()) {
            for (String candidate : hosts) {
                if (host.equals(candidate) || host.endsWith("." + candidate)) {
                    return true;
                }
            }
        }
        return false;
    }

    /** What the app calls a site, e.g. "YouTube". Falls back to the id. */
    public static String displayName(String id) {
        if ("youtube".equals(id)) {
            return "YouTube";
        }
        if ("tiktok".equals(id)) {
            return "TikTok";
        }
        if ("x".equals(id)) {
            return "X";
        }
        if ("facebook".equals(id)) {
            return "Facebook";
        }
        if ("instagram".equals(id)) {
            return "Instagram";
        }
        return id == null ? "" : id;
    }

    /** The sites with an engine, by display name. */
    public static synchronized List<String> displayNames() {
        List<String> out = new ArrayList<>();
        for (String id : BUILT.keySet()) {
            out.add(displayName(id));
        }
        return out;
    }

    /** The sentence a person sees for a site whose engine is not written yet. */
    public static SiteFailure pendingFailure() {
        return new SiteFailure(SiteFailure.Cause.UNSUPPORTED_LINK,
                "SnapMedia cannot download from that site yet.", "site is known but not rebuilt");
    }

    /** The sentence for a link no site claims and that is not a site we know. */
    public static SiteFailure unknownLinkFailure() {
        return new SiteFailure(SiteFailure.Cause.UNSUPPORTED_LINK,
                "That link is not a video page SnapMedia can read.", "no site claims the link");
    }

    private static String hostOf(String url) {
        if (url == null) {
            return "";
        }
        String rest = url.trim();
        int scheme = rest.indexOf("://");
        if (scheme >= 0) {
            rest = rest.substring(scheme + 3);
        }
        int slash = rest.indexOf('/');
        if (slash >= 0) {
            rest = rest.substring(0, slash);
        }
        int at = rest.indexOf('@');
        if (at >= 0) {
            rest = rest.substring(at + 1);
        }
        int colon = rest.indexOf(':');
        if (colon >= 0) {
            rest = rest.substring(0, colon);
        }
        return rest.toLowerCase(Locale.US);
    }
}
