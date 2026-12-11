package com.snapmedia.snapmedia

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import android.media.MediaMuxer
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer
import java.util.concurrent.Executors

/**
 * The app's activity. Open so the share target can extend it: ShareFlutterActivity
 * needs exactly the same channels (extractor, download queue, playback) that
 * this activity installs, and duplicating them would be the same drift the
 * share picker was.
 */
open class MainActivity : FlutterActivity() {
    private val channelName = "com.snapmedia.app/audio_extractor"
    private val playbackChannelName = "com.snapmedia.app/playback"
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    /**
     * The link this activity was launched with, held until Flutter asks for it. A cold start puts
     * it here from the launch intent; a warm one replaces it when Flutter is not attached yet.
     */
    private var pendingLink: String? = null

    /** Null until the engine is up; [onNewIntent] falls back to [pendingLink] before that. */
    private var deepLinkChannel: MethodChannel? = null

    private val notificationPermissionRequest = 4801
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // The share sheet asks for this before it queues; the in-app path
        // never did, so a download started from the app had no notification
        // and its foreground service was killed for it.
        DownloadNotifications.requestIfNeeded(this)
        // Below Android 10 the engine writes a plain file into Download/SnapMedia,
        // which needs WRITE_EXTERNAL_STORAGE. Nothing asked for it, so a fresh
        // install on those releases was refused at the first write.
        StoragePermission.requestIfNeeded(this)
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

        // The download engine's door: Flutter drives the queue through this,
        // it never runs a transfer of its own.
        val downloads = DownloadsBridge(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DownloadsBridge.CHANNEL)
            .setMethodCallHandler(downloads)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, DownloadsBridge.EVENTS)
            .setStreamHandler(downloads)
        setUpPlaybackChannel(flutterEngine)
        setUpFilesChannel(flutterEngine)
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

    /// The files the download engine published through MediaStore. From
    /// Android 10 the only handle on one is a content:// entry: the player takes
    /// that directly, but the photo preview needs bytes and the share sheet
    /// needs a real path, and neither exists on the Dart side.
    private fun setUpFilesChannel(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.snapmedia.app/files")
            .setMethodCallHandler { call, result ->
                val uri = call.argument<String>("uri")
                if (uri.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "uri is required", null)
                    return@setMethodCallHandler
                }
                when (call.method) {
                    "readBytes" -> executor.execute {
                        try {
                            val bytes = contentResolver.openInputStream(Uri.parse(uri))
                                ?.use { it.readBytes() }
                            mainHandler.post {
                                if (bytes == null) {
                                    result.error(
                                        "NOT_FOUND",
                                        "That file is not on the device any more",
                                        null
                                    )
                                } else {
                                    result.success(bytes)
                                }
                            }
                        } catch (e: Exception) {
                            mainHandler.post {
                                result.error("UNREADABLE", e.message ?: "Could not read that file", null)
                            }
                        }
                    }
                    "cachePath" -> executor.execute {
                        try {
                            val extension = call.argument<String>("extension")
                                ?.takeIf { it.isNotBlank() } ?: "bin"
                            val directory = File(cacheDir, "shared").apply { mkdirs() }
                            val target = File(
                                directory,
                                "snapmedia-${System.currentTimeMillis()}.$extension"
                            )
                            val stream = contentResolver.openInputStream(Uri.parse(uri))
                                ?: throw IllegalStateException("That file is not on the device any more")
                            stream.use { input ->
                                target.outputStream().use { output -> input.copyTo(output) }
                            }
                            mainHandler.post { result.success(target.absolutePath) }
                        } catch (e: Exception) {
                            mainHandler.post {
                                result.error("UNREADABLE", e.message ?: "Could not read that file", null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /// Media notification for background audio. Dart owns the player and asks
    /// for the notification; presses on it come back the other way.
    private fun setUpPlaybackChannel(flutterEngine: FlutterEngine) {
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            playbackChannelName
        )
        PlaybackService.commandSink = { method, arguments ->
            channel.invokeMethod(method, arguments)
        }
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "show" -> {
                    PlaybackService.show(
                        context = this,
                        title = call.argument<String>("title") ?: "",
                        subtitle = call.argument<String>("subtitle") ?: "",
                        isPlaying = call.argument<Boolean>("isPlaying") ?: false,
                        positionMs = (call.argument<Number>("positionMs") ?: 0).toLong(),
                        durationMs = (call.argument<Number>("durationMs") ?: 0).toLong(),
                        canSkipNext = call.argument<Boolean>("canSkipNext") ?: false,
                        canSkipPrevious = call.argument<Boolean>("canSkipPrevious") ?: false,
                    )
                    result.success(null)
                }
                "hide" -> {
                    PlaybackService.hide(this)
                    result.success(null)
                }
                "requestNotificationPermission" -> requestNotificationPermission(result)
                else -> result.notImplemented()
            }
        }
    }

    /// The media notification is a foreground service notification, which
    /// Android 13 and later also hide until POST_NOTIFICATIONS is granted.
    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(true)
            return
        }
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        if (pendingPermissionResult != null) {
            // A dialog is already up; the answer to that one covers both.
            result.success(false)
            return
        }
        pendingPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            notificationPermissionRequest
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        // Two branches added a permission callback and merging them left two
        // identical overrides, which does not compile. One callback now does
        // both jobs: explain a denial, and answer the in-app request that is
        // waiting on the result.
        DownloadNotifications.explainIfDenied(this, requestCode, grantResults)
        StoragePermission.explainIfDenied(this, requestCode, grantResults)
        if (requestCode != notificationPermissionRequest) return
        val pending = pendingPermissionResult ?: return
        pendingPermissionResult = null
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        pending.success(granted)
    }

    override fun onDestroy() {
        // The engine is going away, so nothing is left to press the notification
        // for. Drop the notification with it rather than leave it stranded.
        PlaybackService.commandSink = null
        if (isFinishing) {
            PlaybackService.hide(applicationContext)
        }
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
