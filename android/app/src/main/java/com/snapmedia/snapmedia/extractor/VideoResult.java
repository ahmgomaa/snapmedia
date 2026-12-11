package com.snapmedia.snapmedia.extractor;

import java.util.ArrayList;
import java.util.List;

/** What a site extractor found for one link. */
public class VideoResult {
    public String title = "";
    public String author = "";
    public String thumbnailUrl = "";
    public int durationSeconds;
    public String site = "";
    public String logLine = "";
    public final List<SiteFormat> formats = new ArrayList<>();

    public boolean isEmpty() {
        return formats.isEmpty();
    }
}
