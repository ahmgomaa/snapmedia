package com.snapmedia.snapmedia.extractor.site;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

/**
 * The one place that decides which site a URL belongs to.
 *
 * Registration order is match order, so a site with a more specific host (a short-link domain, say)
 * is registered before the general one that would also claim it.
 */
public final class Router {

    private static final List<Site> SITES = new ArrayList<>();

    private Router() {
    }

    /** Adds a site. Called once per site at start-up; the tests add their own. */
    public static synchronized void register(Site site) {
        if (site != null && !SITES.contains(site)) {
            SITES.add(site);
        }
    }

    public static synchronized List<Site> sites() {
        return Collections.unmodifiableList(new ArrayList<>(SITES));
    }

    /** The site that owns this link, or null when none does. */
    public static synchronized Site find(String url) {
        if (url == null || url.length() == 0) {
            return null;
        }
        for (Site site : SITES) {
            if (site.matches(url)) {
                return site;
            }
        }
        return null;
    }

    /** Only for tests: empties the table so a test can register its own sites. */
    public static synchronized void reset() {
        SITES.clear();
    }
}
