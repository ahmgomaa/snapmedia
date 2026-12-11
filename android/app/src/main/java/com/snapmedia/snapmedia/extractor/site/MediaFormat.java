package com.snapmedia.snapmedia.extractor.site;

import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * One thing a site offers to download, in the only shape the rest of the app knows.
 *
 * Nothing site-specific lives here. A site that has an idea the shape cannot hold has to say so in
 * the contract first, rather than smuggling it through a field nobody else reads.
 */
public final class MediaFormat {

    public final String url;
    public final String mime;
    public final String container;
    public final Kind kind;
    public final int width;
    public final int height;
    public final long sizeBytes;
    /** True when the size was worked out from the ladder rather than read from the site. */
    public final boolean sizeApproximate;
    public final int bitrateKbps;
    /** What the picker shows: "1080p", "audio 128 kbps", "image 1080x1920". */
    public final String qualityLabel;
    public final Map<String, String> headers;
    /** False only for a video stream with no sound of its own. */
    public final boolean hasAudio;
    /** The audio this video-only format is joined with, or null when it cannot be. */
    public final AudioPair pair;

    private MediaFormat(Builder builder) {
        this.url = builder.url == null ? "" : builder.url;
        this.mime = builder.mime == null ? "" : builder.mime;
        this.container = builder.container == null ? "" : builder.container;
        this.kind = builder.kind;
        this.width = builder.width;
        this.height = builder.height;
        this.sizeBytes = builder.sizeBytes;
        this.sizeApproximate = builder.sizeApproximate;
        this.bitrateKbps = builder.bitrateKbps;
        this.qualityLabel = builder.qualityLabel == null ? "" : builder.qualityLabel;
        this.headers = Collections.unmodifiableMap(new LinkedHashMap<>(builder.headers));
        this.hasAudio = builder.hasAudio;
        this.pair = builder.pair;
    }

    /** A row the picker can offer: it has its own sound, or an audio track to join. */
    public boolean playable() {
        return kind != Kind.VIDEO || hasAudio || (pair != null && !pair.isEmpty());
    }

    public static Builder video(String url, String mime, String container) {
        return new Builder(Kind.VIDEO, url, mime, container);
    }

    public static Builder audio(String url, String mime, String container) {
        return new Builder(Kind.AUDIO, url, mime, container);
    }

    public static Builder image(String url, String mime, String container) {
        return new Builder(Kind.IMAGE, url, mime, container);
    }

    /** Mutable while a site is building one row, immutable once built. */
    public static final class Builder {
        private final Kind kind;
        private final String url;
        private String mime;
        private String container;
        private int width;
        private int height;
        private long sizeBytes;
        private boolean sizeApproximate;
        private int bitrateKbps;
        private String qualityLabel = "";
        private final Map<String, String> headers = new LinkedHashMap<>();
        private boolean hasAudio = true;
        private AudioPair pair;

        private Builder(Kind kind, String url, String mime, String container) {
            this.kind = kind;
            this.url = url;
            this.mime = mime;
            this.container = container;
        }

        public Builder size(int width, int height) {
            this.width = width;
            this.height = height;
            return this;
        }

        public Builder bytes(long sizeBytes) {
            this.sizeBytes = sizeBytes;
            return this;
        }

        /** A size the site did not state: worked out from the stream's own numbers. */
        public Builder approximateBytes(long sizeBytes) {
            this.sizeBytes = sizeBytes;
            this.sizeApproximate = sizeBytes > 0;
            return this;
        }

        public Builder bitrate(int bitrateKbps) {
            this.bitrateKbps = bitrateKbps;
            return this;
        }

        public Builder label(String qualityLabel) {
            this.qualityLabel = qualityLabel;
            return this;
        }

        public Builder header(String name, String value) {
            if (name != null && value != null && value.length() > 0) {
                headers.put(name, value);
            }
            return this;
        }

        public Builder headers(Map<String, String> values) {
            if (values != null) {
                for (Map.Entry<String, String> entry : values.entrySet()) {
                    header(entry.getKey(), entry.getValue());
                }
            }
            return this;
        }

        /** A video-only stream: it carries no sound unless a pair is attached. */
        public Builder videoOnly() {
            this.hasAudio = false;
            return this;
        }

        public Builder pair(AudioPair audioPair) {
            this.pair = audioPair;
            return this;
        }

        public MediaFormat build() {
            return new MediaFormat(this);
        }
    }
}
