package com.snapmedia.snapmedia.extractor.site;

/**
 * One site. This is the whole contract: a stable id, a host test that never touches the network,
 * and a resolve that either returns the media it found or throws a {@link SiteFailure}.
 */
public interface Site {

    /** Stable short name: "youtube". Used in the log line, the tests and the picker's source. */
    String id();

    /** True when this site owns the link. Hosts and paths only: no request, no guessing. */
    boolean matches(String url);

    /** Resolves the link through the given Fetcher. Never throws anything but a SiteFailure. */
    MediaResult resolve(String url, Fetcher fetcher) throws SiteFailure;
}
