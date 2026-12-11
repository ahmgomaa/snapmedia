package com.snapmedia.snapmedia.extractor.site;

import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * The audio track a video-only format has to be joined with, and what its request needs.
 *
 * One shape for "this video needs its audio": the engine copies samples with MediaMuxer, so it can
 * only join what it is given, and the picker hides a video row that carries neither its own sound
 * nor a pair. The headers travel with the pair because a media host can refuse a request that does
 * not look like the one that minted the URL.
 */
public final class AudioPair {

    public final String url;
    public final String mime;
    public final String container;
    public final Map<String, String> headers;

    public AudioPair(String url, String mime, String container, Map<String, String> headers) {
        this.url = url == null ? "" : url;
        this.mime = mime == null ? "" : mime;
        this.container = container == null ? "" : container;
        this.headers = headers == null
                ? Collections.<String, String>emptyMap()
                : Collections.unmodifiableMap(new LinkedHashMap<>(headers));
    }

    public boolean isEmpty() {
        return url.length() == 0;
    }
}
