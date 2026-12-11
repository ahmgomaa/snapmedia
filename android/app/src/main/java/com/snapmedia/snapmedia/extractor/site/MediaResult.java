package com.snapmedia.snapmedia.extractor.site;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

/** Everything one site found for one link. The only thing an extractor returns. */
public final class MediaResult {

    public final String site;
    public final String title;
    public final String author;
    public final String thumbnailUrl;
    public final int durationSeconds;
    /** One line for the log under the title: "youtube: 8 HLS renditions via client VISIONOS". */
    public final String logLine;
    public final List<MediaFormat> formats;

    public MediaResult(String site, String title, String author, String thumbnailUrl,
                       int durationSeconds, String logLine, List<MediaFormat> formats) {
        this.site = site;
        this.title = title == null ? "" : title;
        this.author = author == null ? "" : author;
        this.thumbnailUrl = thumbnailUrl == null ? "" : thumbnailUrl;
        this.durationSeconds = durationSeconds;
        this.logLine = logLine == null ? "" : logLine;
        this.formats = Collections.unmodifiableList(new ArrayList<>(
                formats == null ? Collections.<MediaFormat>emptyList() : formats));
    }

    public boolean isEmpty() {
        return formats.isEmpty();
    }
}
