package com.snapmedia.snapmedia;

import android.content.Context;

/** Native flavor: extractor formats are direct URLs, so the system download manager handles them. */
public final class ExtractorService {

    private ExtractorService() {
    }

    public static String start(Context context, MediaItem item) {
        return "";
    }
}
