package com.pimuse.pi_muse_flutter.browser

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** 将已校验的浏览器操控页交给 Android 的网页处理程序。 */
internal class BrowserChannel(activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "pi_muse/browser")

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "openViewer") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val uri = (call.arguments as? String)?.let(Uri::parse)
            if (uri == null || uri.scheme !in setOf("http", "https") || uri.host.isNullOrEmpty()) {
                result.success(false)
                return@setMethodCallHandler
            }
            try {
                activity.startActivity(Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE))
                result.success(true)
            } catch (_: ActivityNotFoundException) {
                result.success(false)
            } catch (_: SecurityException) {
                result.success(false)
            }
        }
    }

    fun close() = channel.setMethodCallHandler(null)
}
