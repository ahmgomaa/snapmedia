package com.snapmedia.snapmedia;

/**
 * One unit of work the service can run: a plain transfer, or a transfer that has to fetch two
 * streams and join them. The service only ever sees this interface.
 */
public interface Download {

    void start();

    void pause();

    void cancel();

    DownloadTask task();
}
