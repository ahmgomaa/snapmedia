package com.snapmedia.snapmedia.extractor.site.youtube;

/**
 * The public API keys the YouTube web and Android clients send with every InnerTube request.
 *
 * Not our credentials and not the user's: they ship inside YouTube's own clients and every
 * third-party client sends the same values. They identify which client a request pretends to be,
 * which is what decides the shape of the answer. Kept in one labelled file so a rotation is a
 * one-file change and a secret scanner has a single documented place to look.
 */
public final class ClientKeys {

    /** The youtube.com web client (WEB, MWEB, VISIONOS). */
    public static final String WEB = "AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8";

    /** The YouTube Android app (ANDROID, IOS, ANDROID_VR). */
    public static final String ANDROID = "AIzaSyA8eiZmM1FaDVjRy-df2KTyQ_vz_yYM39w";

    private ClientKeys() {
    }
}
