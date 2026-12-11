package com.snapmedia.snapmedia

import android.content.Intent
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val channelName = "com.snapmedia.app/audio_extractor"
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    /**
     * The link this activity was launched with, held until Flutter asks for it. A cold start puts
     * it here from the launch intent; a warm one replaces it when Flutter is not attached yet.
     */
    private var pendingLink: String? = null

    /** Null until the engine is up; [onNewIntent] falls back to [pendingLink] before that. */
    private var deepLinkChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val extractor = ExtractorBridge(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ExtractorBridge.CHANNEL)
            .setMethodCallHandler(extractor)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, ExtractorBridge.EVENTS)
            .setStreamHandler(extractor)
        deepLinkChannel =
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, IntentLinks.CHANNEL).apply {
                setMethodCallHandler { call, result ->
                    if (call.method == IntentLinks.METHOD_INITIAL) {
                        // Hand the launch link over once, then forget it: a later call must not
                        // replay a link the user already saw.
                        result.success(pendingLink)
                        pendingLink = null
                    } else {
                        result.notImplemented()
                    }
                }
            }
        pendingLink = IntentLinks.from(this, intent)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "extractAudio") {
                    val inputPath = call.argument<String>("inputPath")
                    val outputPath = call.argument<String>("outputPath")
                    if (inputPath.isNullOrBlank() || outputPath.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "inputPath and outputPath are required", null)
                        return@setMethodCallHandler
                    }
                    executor.execute {
                        extractAudioTrack(inputPath, outputPath, result)
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    /**
     * A link opened while the app is already running. `singleTop` in the manifest sends it here
     * instead of starting a second copy of the app.
     */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val link = IntentLinks.from(this, intent)
        if (link.isEmpty()) {
            return
        }
        val channel = deepLinkChannel
        if (channel == null) {
            pendingLink = link
        } else {
            channel.invokeMethod(IntentLinks.METHOD_ON_LINK, link)
        }
    }

    override fun onDestroy() {
        // Let a running extraction finish writing, then retire the worker.
        executor.shutdown()
        super.onDestroy()
    }

    private fun extractAudioTrack(
        inputPath: String,
        outputPath: String,
        result: MethodChannel.Result
    ) {
        val extractor = MediaExtractor()
        var muxer: MediaMuxer? = null
        var muxerStarted = false

        try {
            val inputFile = File(inputPath)
            if (!inputFile.exists()) {
                mainHandler.post {
                    result.error("FILE_NOT_FOUND", "Input media file not found", null)
                }
                return
            }

            File(outputPath).parentFile?.mkdirs()
            extractor.setDataSource(inputPath)

            var audioTrackIndex = -1
            var audioFormat: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(i)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("audio/")) {
                    audioTrackIndex = i
                    audioFormat = format
                    break
                }
            }

            if (audioTrackIndex < 0 || audioFormat == null) {
                mainHandler.post {
                    result.error("NO_AUDIO_TRACK", "No audio stream found in media file", null)
                }
                return
            }

            extractor.selectTrack(audioTrackIndex)
            muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            val dstTrackIndex = muxer.addTrack(audioFormat)
            muxer.start()
            muxerStarted = true

            val bufferCapacity = 1024 * 1024
            val buffer = ByteBuffer.allocate(bufferCapacity)
            val bufferInfo = MediaCodec.BufferInfo()

            while (true) {
                bufferInfo.offset = 0
                val sampleSize = extractor.readSampleData(buffer, 0)
                if (sampleSize < 0) {
                    break
                }
                bufferInfo.size = sampleSize
                bufferInfo.presentationTimeUs = extractor.sampleTime
                bufferInfo.flags =
                    if ((extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC) != 0) {
                        MediaCodec.BUFFER_FLAG_KEY_FRAME
                    } else {
                        0
                    }
                muxer.writeSampleData(dstTrackIndex, buffer, bufferInfo)
                extractor.advance()
            }

            muxer.stop()
            muxerStarted = false
            mainHandler.post {
                result.success(outputPath)
            }
        } catch (e: Exception) {
            File(outputPath).delete()
            mainHandler.post {
                result.error("EXTRACTION_FAILED", e.message ?: "Failed to extract audio", null)
            }
        } finally {
            try {
                if (muxerStarted) {
                    muxer?.stop()
                }
            } catch (_: Exception) {
            }
            try {
                muxer?.release()
            } catch (_: Exception) {
            }
            try {
                extractor.release()
            } catch (_: Exception) {
            }
        }
    }
}
