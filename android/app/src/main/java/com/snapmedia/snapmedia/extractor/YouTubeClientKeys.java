package com.snapmedia.snapmedia.extractor;

/**
 * The InnerTube API keys that the public YouTube web and Android clients send with every request.
 *
 * These are not our credentials and not the user's: they are shipped inside YouTube's own client
 * applications and every third-party client sends the same public values. They identify which
 * client the request pretends to be, which is what decides the response shape. They are kept in
 * this one file, labelled, so the code that uses them stays readable and so a secret scanner has
 * a single documented place to look instead of string literals buried in extractor logic.
 *
 * If YouTube rotates them, this is the only file to update.
 */
public final class YouTubeClientKeys {

    /** Sent by the youtube.com web client (clientName WEB / MWEB / TVHTML5_SIMPLY_EMBEDDED_PLAYER). */
    public static final String WEB = "AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8";

    /** Sent by the YouTube Android app (clientName ANDROID / IOS). */
    public static final String ANDROID = "AIzaSyA8eiZmM1FaDVjRy-df2KTyQ_vz_yYM39w";

    private YouTubeClientKeys() {
    }
}
