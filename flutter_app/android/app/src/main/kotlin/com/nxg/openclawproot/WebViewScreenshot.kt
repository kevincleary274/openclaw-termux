package com.nxg.openclawproot

import android.app.Activity
import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import android.view.PixelCopy
import android.view.View
import android.view.ViewGroup
import android.webkit.WebView
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/**
 * Captures a pixel screenshot of the visible WebView.
 *
 * webview_flutter exposes no screenshot API on any platform, so the Dart
 * side calls this channel instead. The WebView is owned by the
 * webview_flutter plugin, so this object finds it by walking the activity
 * view hierarchy and copies its pixels with PixelCopy (API 26+; minSdk
 * is 29). View.draw() is deliberately NOT used: a hardware-accelerated
 * WebView draws a blank bitmap that way.
 *
 * Channel: openclaw_pro/webview_screenshot
 * Method: captureScreenshot -> PNG bytes (Uint8List on the Dart side).
 * Errors: NO_WEBVIEW (nothing visible), WEBVIEW_NOT_LAID_OUT,
 * CAPTURE_FAILED (PixelCopy result code), ENCODE_FAILED.
 *
 * If several WebViews are visible at once (browser screen plus dashboard
 * screen), the first visible one found wins. That is a known limitation,
 * not a bug: the browser is the only screen that asks for screenshots.
 *
 * UNVERIFIED: this file has never been compiled or run (no Gradle build
 * is possible in the fork sandbox). Needs a device pass: open the
 * browser, run canvas.snapshot from the gateway, confirm a real PNG
 * comes back. Until then the Dart side still throws
 * BrowserScreenshotUnsupported when the channel is missing or fails, so
 * the agent falls back to a DOM snapshot and says so.
 */
object WebViewScreenshot {
    private const val CHANNEL = "openclaw_pro/webview_screenshot"

    fun register(messenger: BinaryMessenger, activity: Activity) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "captureScreenshot" -> capture(activity, result)
                else -> result.notImplemented()
            }
        }
    }

    private fun capture(activity: Activity, result: MethodChannel.Result) {
        val webView = findWebView(activity.window.decorView)
        if (webView == null) {
            result.error("NO_WEBVIEW", "No WebView is visible right now", null)
            return
        }
        if (webView.width <= 0 || webView.height <= 0) {
            result.error("WEBVIEW_NOT_LAID_OUT", "WebView has no size yet", null)
            return
        }
        val bitmap = Bitmap.createBitmap(
            webView.width,
            webView.height,
            Bitmap.Config.ARGB_8888,
        )
        PixelCopy.request(
            webView,
            bitmap,
            { copyResult ->
                if (copyResult == PixelCopy.SUCCESS) {
                    try {
                        val out = ByteArrayOutputStream()
                        bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
                        result.success(out.toByteArray())
                    } catch (e: Exception) {
                        result.error("ENCODE_FAILED", e.message, null)
                    }
                } else {
                    result.error(
                        "CAPTURE_FAILED",
                        "PixelCopy failed with code $copyResult",
                        null,
                    )
                }
                bitmap.recycle()
            },
            Handler(Looper.getMainLooper()),
        )
    }

    private fun findWebView(view: View): WebView? {
        if (view is WebView && view.visibility == View.VISIBLE) return view
        if (view is ViewGroup) {
            for (i in 0 until view.childCount) {
                val found = findWebView(view.getChildAt(i))
                if (found != null) return found
            }
        }
        return null
    }
}
