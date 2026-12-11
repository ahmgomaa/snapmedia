package com.snapmedia.snapmedia

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.IBinder

/**
 * Keeps audio playing after the app leaves the screen and puts the file on the
 * system media notification.
 *
 * The notification is a foreground service, which is what stops Android from
 * killing the process (and with it the decoder) while the app is in the
 * background. Transport buttons are forwarded to the Dart side, which owns the
 * player and pushes the new state back through [show].
 */
class PlaybackService : Service() {

    companion object {
        private const val CHANNEL_ID = "snapmedia_playback"
        private const val NOTIFICATION_ID = 0x5A17

        private const val ACTION_SHOW = "com.snapmedia.app.playback.SHOW"
        private const val ACTION_HIDE = "com.snapmedia.app.playback.HIDE"
        private const val ACTION_TOGGLE = "com.snapmedia.app.playback.TOGGLE"
        private const val ACTION_NEXT = "com.snapmedia.app.playback.NEXT"
        private const val ACTION_PREVIOUS = "com.snapmedia.app.playback.PREVIOUS"
        private const val ACTION_STOP = "com.snapmedia.app.playback.STOP"

        /**
         * Set by MainActivity. It forwards a notification press to the player;
         * it is null once the Flutter engine is gone, in which case there is no
         * player left to talk to either.
         */
        var commandSink: ((String, Any?) -> Unit)? = null

        fun show(
            context: Context,
            title: String,
            subtitle: String,
            isPlaying: Boolean,
            positionMs: Long,
            durationMs: Long,
            canSkipNext: Boolean,
            canSkipPrevious: Boolean,
        ) {
            val intent = Intent(context, PlaybackService::class.java).apply {
                action = ACTION_SHOW
                putExtra("title", title)
                putExtra("subtitle", subtitle)
                putExtra("isPlaying", isPlaying)
                putExtra("positionMs", positionMs)
                putExtra("durationMs", durationMs)
                putExtra("canSkipNext", canSkipNext)
                putExtra("canSkipPrevious", canSkipPrevious)
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: Exception) {
                // Playback carries on without a notification.
            }
        }

        fun hide(context: Context) {
            try {
                context.stopService(Intent(context, PlaybackService::class.java))
            } catch (_: Exception) {
            }
        }
    }

    private var session: MediaSession? = null

    private var title: String = ""
    private var subtitle: String = ""
    private var isPlaying: Boolean = false
    private var positionMs: Long = 0L
    private var durationMs: Long = 0L
    private var canSkipNext: Boolean = false
    private var canSkipPrevious: Boolean = false

    override fun onCreate() {
        super.onCreate()
        createChannel()
        val mediaSession = MediaSession(this, "SnapMedia")
        mediaSession.setFlags(
            MediaSession.FLAG_HANDLES_MEDIA_BUTTONS or
                MediaSession.FLAG_HANDLES_TRANSPORT_CONTROLS
        )
        mediaSession.setCallback(object : MediaSession.Callback() {
            override fun onPlay() {
                commandSink?.invoke("onPlay", null)
            }

            override fun onPause() {
                commandSink?.invoke("onPause", null)
            }

            override fun onSkipToNext() {
                commandSink?.invoke("onNext", null)
            }

            override fun onSkipToPrevious() {
                commandSink?.invoke("onPrevious", null)
            }

            override fun onStop() {
                commandSink?.invoke("onStop", null)
            }

            override fun onSeekTo(pos: Long) {
                commandSink?.invoke("onSeek", pos)
            }
        })
        mediaSession.isActive = true
        session = mediaSession
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_SHOW -> {
                title = intent.getStringExtra("title") ?: ""
                subtitle = intent.getStringExtra("subtitle") ?: ""
                isPlaying = intent.getBooleanExtra("isPlaying", false)
                positionMs = intent.getLongExtra("positionMs", 0L)
                durationMs = intent.getLongExtra("durationMs", 0L)
                canSkipNext = intent.getBooleanExtra("canSkipNext", false)
                canSkipPrevious = intent.getBooleanExtra("canSkipPrevious", false)
                publish()
            }

            ACTION_TOGGLE -> {
                commandSink?.invoke(if (isPlaying) "onPause" else "onPlay", null)
            }

            ACTION_NEXT -> {
                commandSink?.invoke("onNext", null)
            }

            ACTION_PREVIOUS -> {
                commandSink?.invoke("onPrevious", null)
            }

            ACTION_STOP -> {
                commandSink?.invoke("onStop", null)
                stopPlayback()
            }

            ACTION_HIDE -> {
                stopPlayback()
            }
        }
        return START_NOT_STICKY
    }

    private fun publish() {
        try {
            val mediaSession = session ?: return
            mediaSession.setMetadata(
                MediaMetadata.Builder()
                    .putString(MediaMetadata.METADATA_KEY_TITLE, title)
                    .putString(MediaMetadata.METADATA_KEY_ARTIST, subtitle)
                    .putLong(MediaMetadata.METADATA_KEY_DURATION, durationMs)
                    .build()
            )
            mediaSession.setPlaybackState(
                PlaybackState.Builder()
                    .setActions(
                        PlaybackState.ACTION_PLAY or
                            PlaybackState.ACTION_PAUSE or
                            PlaybackState.ACTION_PLAY_PAUSE or
                            PlaybackState.ACTION_SEEK_TO or
                            PlaybackState.ACTION_SKIP_TO_NEXT or
                            PlaybackState.ACTION_SKIP_TO_PREVIOUS or
                            PlaybackState.ACTION_STOP
                    )
                    .setState(
                        if (isPlaying) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED,
                        positionMs,
                        if (isPlaying) 1.0f else 0f
                    )
                    .build()
            )

            val notification = buildNotification(mediaSession)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (_: Exception) {
            // A notification that cannot be posted must not stop the audio.
        }
    }

    @Suppress("DEPRECATION")
    private fun buildNotification(mediaSession: MediaSession): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            Notification.Builder(this)
        }

        val contentIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
            },
            pendingIntentFlags()
        )

        builder
            .setContentTitle(title)
            .setContentText(subtitle)
            .setSmallIcon(R.drawable.ic_download)
            .setContentIntent(contentIntent)
            .setOngoing(isPlaying)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setVisibility(Notification.VISIBILITY_PUBLIC)

        val actions = ArrayList<Notification.Action>()
        if (canSkipPrevious) {
            actions.add(
                action(
                    android.R.drawable.ic_media_previous,
                    "Previous",
                    ACTION_PREVIOUS
                )
            )
        }
        if (isPlaying) {
            actions.add(
                action(android.R.drawable.ic_media_pause, "Pause", ACTION_TOGGLE)
            )
        } else {
            actions.add(
                action(android.R.drawable.ic_media_play, "Play", ACTION_TOGGLE)
            )
        }
        if (canSkipNext) {
            actions.add(
                action(android.R.drawable.ic_media_next, "Next", ACTION_NEXT)
            )
        }
        actions.add(
            action(
                android.R.drawable.ic_menu_close_clear_cancel,
                "Stop",
                ACTION_STOP
            )
        )
        for (entry in actions) {
            builder.addAction(entry)
        }

        val compact = ArrayList<Int>()
        for (index in 0 until minOf(3, actions.size)) {
            compact.add(index)
        }
        val style = Notification.MediaStyle()
            .setMediaSession(mediaSession.sessionToken)
        if (compact.isNotEmpty()) {
            style.setShowActionsInCompactView(*compact.toIntArray())
        }
        builder.setStyle(style)

        return builder.build()
    }

    private fun action(iconRes: Int, label: String, actionName: String): Notification.Action {
        val intent = Intent(this, PlaybackService::class.java).setAction(actionName)
        val pending = PendingIntent.getService(
            this,
            actionName.hashCode(),
            intent,
            pendingIntentFlags()
        )
        return Notification.Action.Builder(
            Icon.createWithResource(this, iconRes),
            label,
            pending
        ).build()
    }

    private fun pendingIntentFlags(): Int {
        val flags = PendingIntent.FLAG_UPDATE_CURRENT
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags or PendingIntent.FLAG_IMMUTABLE
        } else {
            flags
        }
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        try {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (manager.getNotificationChannel(CHANNEL_ID) != null) return
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Playback",
                NotificationManager.IMPORTANCE_LOW
            )
            channel.description = "Controls for what is playing in SnapMedia"
            channel.setShowBadge(false)
            channel.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            manager.createNotificationChannel(channel)
        } catch (_: Exception) {
        }
    }

    @Suppress("DEPRECATION")
    private fun stopPlayback() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                stopForeground(true)
            }
        } catch (_: Exception) {
        }
        stopSelf()
    }

    override fun onDestroy() {
        try {
            session?.isActive = false
            session?.release()
        } catch (_: Exception) {
        }
        session = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
