package com.snapmedia.snapmedia.extractor;

/**
 * One site. Every extractor is its own class behind this interface so a site can be added or
 * repaired without touching the app, the picker or the download service.
 */
public interface SiteExtractor {

    /** Stable short name used in the per-site log line, e.g. "tiktok". */
    String name();

    /** True when this extractor handles the link. */
    boolean matches(String url);

    /** Resolves the link. Throw to report a one-line, user-facing failure. */
    VideoResult extract(String url) throws Exception;
}
