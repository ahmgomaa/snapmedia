package com.snapmedia.snapmedia.extractor.site;

/**
 * The one way a site reports that it could not resolve a link.
 *
 * The cause is for the app, the sentence is for the person holding the phone, and the detail is for
 * the log and the tests. Only {@link #sentence} may ever be rendered: a developer string on screen
 * is a bug, not a message.
 */
public final class SiteFailure extends Exception {

    private static final long serialVersionUID = 1L;

    /** Why a link did not resolve. The first six are the user's business; the last two are ours. */
    public enum Cause {
        /** The link is not something this site can read at all. */
        UNSUPPORTED_LINK,
        /** The post is gone, or the site says it does not exist. */
        NOT_FOUND,
        /** The post exists but is private. */
        PRIVATE,
        /** The site wants an account before it will show this post. */
        SIGN_IN_REQUIRED,
        /** The site will not serve this region. */
        REGION,
        /** The post has no video, audio or image to download. */
        NO_MEDIA,
        /** The site answered in a shape this extractor does not recognise: it changed under us. */
        SITE_CHANGED,
        /** The request itself failed. */
        NETWORK
    }

    public final Cause cause;
    public final String sentence;
    public final String detail;

    public SiteFailure(Cause cause, String sentence) {
        this(cause, sentence, "");
    }

    public SiteFailure(Cause cause, String sentence, String detail) {
        this(cause, sentence, detail, null);
    }

    public SiteFailure(Cause cause, String sentence, String detail, Throwable cause_) {
        super(sentence, cause_);
        this.cause = cause;
        this.sentence = sentence == null ? "" : sentence;
        this.detail = detail == null ? "" : detail;
    }

    /** True for the causes a person can act on, as opposed to our own breakage. */
    public boolean isUsersBusiness() {
        return cause != Cause.SITE_CHANGED && cause != Cause.NETWORK;
    }
}
