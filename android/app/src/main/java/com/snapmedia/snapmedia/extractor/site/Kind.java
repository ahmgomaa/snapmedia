package com.snapmedia.snapmedia.extractor.site;

/** What a format is: the picker groups by this and the engine downloads by it. */
public enum Kind {
    /** A video stream. {@link MediaFormat#hasAudio} says whether it carries sound itself. */
    VIDEO,
    /** An audio-only stream. */
    AUDIO,
    /** A still image, from a photo post. */
    IMAGE
}
