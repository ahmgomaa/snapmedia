package com.snapmedia.snapmedia;

import android.media.MediaCodec;
import android.media.MediaExtractor;
import android.media.MediaFormat;
import android.media.MediaMuxer;
import android.util.Log;

import java.io.File;
import java.io.IOException;
import java.nio.ByteBuffer;

/**
 * Joins a video-only file and an audio-only file into one MP4 without re-encoding: MediaExtractor
 * reads each track's samples, MediaMuxer writes them into a new container.
 *
 * Only what MediaMuxer can copy is accepted here (see {@link MuxPolicy}); the caller checks first,
 * so this class never produces a file with a missing track.
 */
public final class Mp4Muxer {

    private static final String TAG = "SnapMediaMuxer";
    private static final int BUFFER_SIZE = 1024 * 1024;

    public interface Progress {
        void onMuxProgress(int percent);
    }

    private Mp4Muxer() {
    }

    /**
     * Writes {@code video} and {@code audio} into {@code out}. Throws when either file has no
     * usable track, which the caller turns into a readable failure.
     */
    public static void mux(File video, File audio, File out, Progress progress)
            throws IOException {
        MediaExtractor videoExtractor = new MediaExtractor();
        MediaExtractor audioExtractor = new MediaExtractor();
        MediaMuxer muxer = null;
        boolean started = false;
        try {
            videoExtractor.setDataSource(video.getAbsolutePath());
            audioExtractor.setDataSource(audio.getAbsolutePath());

            int videoTrack = firstTrack(videoExtractor, "video/");
            int audioTrack = firstTrack(audioExtractor, "audio/");
            if (videoTrack < 0 || audioTrack < 0) {
                throw new IOException("missing track");
            }

            MediaFormat videoFormat = videoExtractor.getTrackFormat(videoTrack);
            MediaFormat audioFormat = audioExtractor.getTrackFormat(audioTrack);

            muxer = new MediaMuxer(out.getAbsolutePath(),
                    MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4);
            int outVideo = muxer.addTrack(videoFormat);
            int outAudio = muxer.addTrack(audioFormat);
            muxer.start();
            started = true;

            long totalBytes = Math.max(1L, video.length() + audio.length());
            long copied = 0;
            copied += copyTrack(videoExtractor, videoTrack, muxer, outVideo, totalBytes, copied,
                    progress);
            copied += copyTrack(audioExtractor, audioTrack, muxer, outAudio, totalBytes, copied,
                    progress);

            muxer.stop();
            started = false;
        } catch (IOException e) {
            throw e;
        } catch (Exception e) {
            throw new IOException(e.getMessage() == null ? "mux failed" : e.getMessage(), e);
        } finally {
            if (muxer != null) {
                if (started) {
                    try {
                        muxer.stop();
                    } catch (Exception ignored) {
                    }
                }
                try {
                    muxer.release();
                } catch (Exception ignored) {
                }
            }
            try {
                videoExtractor.release();
            } catch (Exception ignored) {
            }
            try {
                audioExtractor.release();
            } catch (Exception ignored) {
            }
        }
    }

    private static int firstTrack(MediaExtractor extractor, String prefix) {
        for (int i = 0; i < extractor.getTrackCount(); i++) {
            MediaFormat format = extractor.getTrackFormat(i);
            String mime = format.getString(MediaFormat.KEY_MIME);
            if (mime != null && mime.startsWith(prefix)) {
                return i;
            }
        }
        return -1;
    }

    private static long copyTrack(MediaExtractor extractor, int track, MediaMuxer muxer,
                                  int outTrack, long totalBytes, long copiedSoFar,
                                  Progress progress) throws IOException {
        extractor.selectTrack(track);
        ByteBuffer buffer = ByteBuffer.allocateDirect(BUFFER_SIZE);
        MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
        long copied = 0;
        while (true) {
            int size = extractor.readSampleData(buffer, 0);
            if (size < 0) {
                break;
            }
            info.offset = 0;
            info.size = size;
            info.presentationTimeUs = extractor.getSampleTime();
            info.flags = extractor.getSampleFlags();
            muxer.writeSampleData(outTrack, buffer, info);
            copied += size;
            extractor.advance();
            if (progress != null) {
                int percent = (int) Math.min(100,
                        ((copiedSoFar + copied) * 100L) / totalBytes);
                progress.onMuxProgress(percent);
            }
        }
        extractor.unselectTrack(track);
        return copied;
    }

    /** True when the file has at least one track of each kind, used to verify a finished mux. */
    public static boolean hasBothTracks(File file) {
        MediaExtractor extractor = new MediaExtractor();
        try {
            extractor.setDataSource(file.getAbsolutePath());
            boolean video = false;
            boolean audio = false;
            for (int i = 0; i < extractor.getTrackCount(); i++) {
                String mime = extractor.getTrackFormat(i).getString(MediaFormat.KEY_MIME);
                if (mime == null) {
                    continue;
                }
                if (mime.startsWith("video/")) {
                    video = true;
                } else if (mime.startsWith("audio/")) {
                    audio = true;
                }
            }
            return video && audio;
        } catch (Exception e) {
            Log.w(TAG, "could not read back the muxed file", e);
            return false;
        } finally {
            try {
                extractor.release();
            } catch (Exception ignored) {
            }
        }
    }
}
