package com.snapmedia.snapmedia.extractor.youtube;

/**
 * The two public constants the BotGuard token service wants.
 *
 * Neither is a credential of ours or of the user's. Both are shipped inside Google's own web
 * clients and are sent by every third-party client that mints a token: the request key names the
 * BotGuard program, and the API key is the public web-services key the token endpoints accept.
 * They live in this one labelled file for the same reason the InnerTube keys live in
 * {@code extractor/YouTubeClientKeys.java}: so a secret scanner has one documented place to look
 * instead of string literals buried in logic, and so a rotation is a one-file change.
 *
 * The token endpoints reject the InnerTube keys (verified: 403 with both, 200 with this one), so
 * these values cannot simply be borrowed from YouTubeClientKeys.
 */
public final class YouTubeBotGuardKeys {

    /** Names the BotGuard program; sent as the first element of every Create/GenerateIT body. */
    public static final String REQUEST = "O43z0dpjhgX20SCx4KAo";

    /** The public web-services key the jnn token endpoints accept. */
    public static final String API = "AIzaSyDyT5W0Jh49F30Pqqtyfdf7pDLFKLJoAnw";

    private YouTubeBotGuardKeys() {
    }
}
