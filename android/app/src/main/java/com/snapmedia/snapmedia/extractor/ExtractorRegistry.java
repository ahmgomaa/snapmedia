package com.snapmedia.snapmedia.extractor;

import java.util.ArrayList;
import java.util.List;

/** Picks the right site extractor for a link and keeps the per-site log line. */
public final class ExtractorRegistry {

    private static final List<SiteExtractor> EXTRACTORS = new ArrayList<>();

    static {
        EXTRACTORS.add(new TwitterExtractor());
        EXTRACTORS.add(new TikTokExtractor());
        EXTRACTORS.add(new FacebookExtractor());
        EXTRACTORS.add(new YouTubeExtractor());
    }

    private ExtractorRegistry() {
    }

    public static SiteExtractor find(String url) {
        if (url == null) {
            return null;
        }
        for (SiteExtractor extractor : EXTRACTORS) {
            if (extractor.matches(url)) {
                return extractor;
            }
        }
        return null;
    }

    public static List<String> names() {
        List<String> out = new ArrayList<>();
        for (SiteExtractor extractor : EXTRACTORS) {
            out.add(extractor.name());
        }
        return out;
    }
}
