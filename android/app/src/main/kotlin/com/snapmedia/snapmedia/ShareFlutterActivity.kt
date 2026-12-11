package com.snapmedia.snapmedia

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.text.TextUtils
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * The share target.
 *
 * A link shared from another app opens the app's own quality sheet over that
 * app, so the choice looks and behaves the same whether it was made here or in
 * the app. Link intake stays native: this activity digs the link out of the
 * intent and hands it to Flutter, which resolves it and shows the sheet. The
 * download itself still goes through the native queue.
 */
class ShareFlutterActivity : MainActivity() {

    private var link: String = ""

    override fun onCreate(savedInstanceState: Bundle?) {
        link = linkFrom(intent)
        try {
            super.onCreate(savedInstanceState)
        } catch (error: Throwable) {
            // The sheet could not start. A share must never die silently: open
            // the app instead so the link can still be pasted and used.
            val fallback = Intent(this, MainActivity::class.java)
            fallback.putExtra(EXTRA_LINK, link)
            fallback.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(fallback)
            finish()
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "initialLink" -> result.success(link)
                    "close" -> {
                        result.success(null)
                        finish()
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Digs a link out of whatever the sending app put in the intent. Clients
     * that hand a link to an external downloader are not consistent: the URL
     * can be the text, the subject, the data URI, a clip item, or a custom
     * extra such as "url".
     */
    private fun linkFrom(intent: Intent?): String {
        if (intent == null) {
            return ""
        }
        val direct = intent.getStringExtra(EXTRA_LINK)
        if (direct != null && isHttp(direct)) {
            return direct
        }
        val text = PageMediaFinder.firstUrlIn(intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString() ?: "")
        if (!text.isEmpty()) {
            return text
        }
        val subject = PageMediaFinder.firstUrlIn(intent.getCharSequenceExtra(Intent.EXTRA_SUBJECT)?.toString() ?: "")
        if (!subject.isEmpty()) {
            return subject
        }
        val data = intent.data
        if (data != null && isHttp(data.toString())) {
            return data.toString()
        }
        val clip = intent.clipData
        if (clip != null) {
            for (index in 0 until clip.itemCount) {
                val found = PageMediaFinder.firstUrlIn(clip.getItemAt(index).text?.toString() ?: "")
                if (!found.isEmpty()) {
                    return found
                }
            }
        }
        return ""
    }

    private fun isHttp(value: String): Boolean {
        val trimmed = value.trim()
        if (TextUtils.isEmpty(trimmed)) {
            return false
        }
        val uri = Uri.parse(trimmed)
        val scheme = uri.scheme ?: return false
        return scheme.equals("http", ignoreCase = true) ||
            scheme.equals("https", ignoreCase = true)
    }

    companion object {
        const val CHANNEL = "com.snapmedia.app/share"
        const val EXTRA_LINK = "extra_link"
    }
}
