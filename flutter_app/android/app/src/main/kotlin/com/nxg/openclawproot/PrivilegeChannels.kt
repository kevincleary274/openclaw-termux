package com.nxg.openclawproot

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import rikka.shizuku.Shizuku

// Registers every privilege platform channel in one place so the
// integrator only adds ONE line to MainActivity.configureFlutterEngine:
//
//     PrivilegeChannels.register(flutterEngine, this)
//
// Channels:
//   openclaw_pro/shizuku          (MethodChannel)
//   openclaw_pro/adb              (MethodChannel)
//   openclaw_pro/app_control      (MethodChannel)
//   openclaw_pro/accessibility    (MethodChannel)
//   openclaw_pro/notifications    (MethodChannel)
//   openclaw_pro/notification_events (EventChannel)
//   openclaw_pro/share            (MethodChannel)
//   openclaw_pro/share_events     (EventChannel)
//
// MethodChannel results for async work are posted back to the main
// thread; answering from a binder or worker thread is not safe.
//
// UNVERIFIED: Kotlin cannot be compiled in this sandbox (no Gradle
// build possible here). Confirm on a device/CI build.
object PrivilegeChannels {

    private val mainHandler = Handler(Looper.getMainLooper())

    private var notificationSink: EventChannel.EventSink? = null
    private var shareSink: EventChannel.EventSink? = null

    fun register(engine: FlutterEngine, activity: Activity) {
        val messenger = engine.dartExecutor.binaryMessenger
        val context: Context = activity.applicationContext

        registerShizuku(messenger, context)
        registerAdb(messenger, activity)
        registerAppControl(messenger, context)
        registerAccessibility(messenger, activity)
        registerNotifications(messenger, activity)
        registerShare(messenger)
    }

    // ---- Shizuku ----

    private fun registerShizuku(
        messenger: io.flutter.plugin.common.BinaryMessenger,
        context: Context
    ) {
        MethodChannel(messenger, "openclaw_pro/shizuku")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isAvailable" -> {
                        result.success(ShizukuBridge.isAvailable())
                    }
                    "getServerVersion" -> {
                        result.success(ShizukuBridge.getServerVersion())
                    }
                    "isShizukuAppInstalled" -> {
                        result.success(
                            ShizukuBridge.isShizukuAppInstalled(context)
                        )
                    }
                    "isPermissionGranted" -> {
                        result.success(ShizukuBridge.isPermissionGranted())
                    }
                    "requestPermission" -> {
                        if (!ShizukuBridge.isAvailable()) {
                            result.error(
                                "SHIZUKU_UNAVAILABLE",
                                "Shizuku server is not running.",
                                null
                            )
                            return@setMethodCallHandler
                        }
                        var pendingResult: MethodChannel.Result? = result
                        val listener =
                            object : Shizuku.OnRequestPermissionResultListener {
                                override fun onRequestPermissionResult(
                                    requestCode: Int,
                                    grantResult: Int
                                ) {
                                    if (requestCode !=
                                        ShizukuBridge.REQUEST_CODE_PERMISSION
                                    ) {
                                        return
                                    }
                                    ShizukuBridge.removePermissionResultListener(this)
                                    val granted = grantResult ==
                                        PackageManager.PERMISSION_GRANTED
                                    mainHandler.post {
                                        pendingResult?.success(granted)
                                        pendingResult = null
                                    }
                                }
                            }
                        ShizukuBridge.addPermissionResultListener(listener)
                        try {
                            ShizukuBridge.requestPermission()
                        } catch (e: Exception) {
                            ShizukuBridge.removePermissionResultListener(listener)
                            result.error(
                                "SHIZUKU_ERROR",
                                e.message,
                                null
                            )
                        }
                    }
                    "openShizukuApp" -> {
                        result.success(ShizukuBridge.openShizukuApp(context))
                    }
                    "executeCommand" -> {
                        val command = call.argument<String>("command")
                        if (command == null) {
                            result.error(
                                "INVALID_ARGS",
                                "command required",
                                null
                            )
                            return@setMethodCallHandler
                        }
                        ShizukuBridge.executeCommand(context, command) { json ->
                            mainHandler.post {
                                if (json == null) {
                                    result.error(
                                        "SHIZUKU_ERROR",
                                        "Command failed or Shizuku is unavailable.",
                                        null
                                    )
                                    return@post
                                }
                                try {
                                    val parsed = JSONObject(json)
                                    result.success(
                                        mapOf(
                                            "stdout" to parsed.optString("stdout", ""),
                                            "stderr" to parsed.optString("stderr", ""),
                                            "exitCode" to parsed.optInt("exitCode", -1)
                                        )
                                    )
                                } catch (e: Exception) {
                                    result.error(
                                        "SHIZUKU_ERROR",
                                        "Could not parse command result: ${e.message}",
                                        null
                                    )
                                }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // ---- ADB status ----

    private fun registerAdb(
        messenger: io.flutter.plugin.common.BinaryMessenger,
        activity: Activity
    ) {
        MethodChannel(messenger, "openclaw_pro/adb")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getStatus" -> {
                        // String keys: adb_wifi_enabled is not a public
                        // constant on every API level.
                        val resolver = activity.contentResolver
                        val usb = Settings.Global.getInt(
                            resolver, "adb_enabled", 0
                        ) == 1
                        val wifi = Settings.Global.getInt(
                            resolver, "adb_wifi_enabled", 0
                        ) == 1
                        result.success(
                            mapOf(
                                "usbDebuggingEnabled" to usb,
                                "wirelessDebuggingEnabled" to wifi
                            )
                        )
                    }
                    "openDeveloperSettings" -> {
                        try {
                            val intent = Intent(
                                Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            activity.startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("ADB_ERROR", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // ---- App control ----

    private fun registerAppControl(
        messenger: io.flutter.plugin.common.BinaryMessenger,
        context: Context
    ) {
        MethodChannel(messenger, "openclaw_pro/app_control")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "listInstalledApps" -> {
                        val includeSystem =
                            call.argument<Boolean>("includeSystem") ?: false
                        try {
                            result.success(
                                listInstalledApps(context, includeSystem)
                            )
                        } catch (e: Exception) {
                            result.error("APP_CONTROL_ERROR", e.message, null)
                        }
                    }
                    "launchApp" -> {
                        val pkg = call.argument<String>("packageName")
                        if (pkg == null) {
                            result.error(
                                "INVALID_ARGS",
                                "packageName required",
                                null
                            )
                        } else {
                            result.success(launchPackage(context, pkg))
                        }
                    }
                    "openAppSettings" -> {
                        val pkg = call.argument<String>("packageName")
                        if (pkg == null) {
                            result.error(
                                "INVALID_ARGS",
                                "packageName required",
                                null
                            )
                        } else {
                            result.success(openAppSettings(context, pkg))
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun listInstalledApps(
        context: Context,
        includeSystem: Boolean
    ): List<Map<String, Any?>> {
        val pm = context.packageManager
        val packages = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getInstalledPackages(
                PackageManager.PackageInfoFlags.of(0)
            )
        } else {
            @Suppress("DEPRECATION")
            pm.getInstalledPackages(0)
        }
        val out = mutableListOf<Map<String, Any?>>()
        for (info in packages) {
            val appInfo = info.applicationInfo ?: continue
            val isSystem =
                (appInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0
            if (isSystem && !includeSystem) continue
            out.add(
                mapOf(
                    "packageName" to info.packageName,
                    "label" to appInfo.loadLabel(pm)?.toString()
                        ?: info.packageName,
                    "versionName" to (info.versionName ?: ""),
                    "isSystemApp" to isSystem
                )
            )
        }
        return out.sortedBy { (it["label"] as String).lowercase() }
    }

    private fun launchPackage(context: Context, pkg: String): Boolean {
        return try {
            val intent = context.packageManager
                .getLaunchIntentForPackage(pkg) ?: return false
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun openAppSettings(context: Context, pkg: String): Boolean {
        return try {
            val intent = Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.parse("package:$pkg")
            ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
            context.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    // ---- Accessibility ----

    private fun registerAccessibility(
        messenger: io.flutter.plugin.common.BinaryMessenger,
        activity: Activity
    ) {
        MethodChannel(messenger, "openclaw_pro/accessibility")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isEnabled" -> {
                        result.success(
                            AccessibilityAutomationService.isEnabled(activity)
                        )
                    }
                    "openAccessibilitySettings" -> {
                        try {
                            val intent = Intent(
                                Settings.ACTION_ACCESSIBILITY_SETTINGS
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            activity.startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error(
                                "ACCESSIBILITY_ERROR",
                                e.message,
                                null
                            )
                        }
                    }
                    "tap" -> {
                        val service =
                            AccessibilityAutomationService.instance
                        if (service == null) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val x = call.argument<Double>("x")?.toFloat()
                        val y = call.argument<Double>("y")?.toFloat()
                        if (x == null || y == null) {
                            result.error(
                                "INVALID_ARGS",
                                "x and y required",
                                null
                            )
                            return@setMethodCallHandler
                        }
                        service.tap(x, y) { ok ->
                            mainHandler.post { result.success(ok) }
                        }
                    }
                    "swipe" -> {
                        val service =
                            AccessibilityAutomationService.instance
                        if (service == null) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val x1 = call.argument<Double>("x1")?.toFloat()
                        val y1 = call.argument<Double>("y1")?.toFloat()
                        val x2 = call.argument<Double>("x2")?.toFloat()
                        val y2 = call.argument<Double>("y2")?.toFloat()
                        val duration =
                            call.argument<Int>("durationMs") ?: 300
                        if (x1 == null || y1 == null || x2 == null || y2 == null) {
                            result.error(
                                "INVALID_ARGS",
                                "x1, y1, x2 and y2 required",
                                null
                            )
                            return@setMethodCallHandler
                        }
                        service.swipe(x1, y1, x2, y2, duration) { ok ->
                            mainHandler.post { result.success(ok) }
                        }
                    }
                    "typeText" -> {
                        val service =
                            AccessibilityAutomationService.instance
                        val text = call.argument<String>("text")
                        if (text == null) {
                            result.error(
                                "INVALID_ARGS",
                                "text required",
                                null
                            )
                            return@setMethodCallHandler
                        }
                        result.success(service?.typeText(text) ?: false)
                    }
                    "pressBack" -> {
                        val service =
                            AccessibilityAutomationService.instance
                        result.success(service?.pressBack() ?: false)
                    }
                    "pressHome" -> {
                        val service =
                            AccessibilityAutomationService.instance
                        result.success(service?.pressHome() ?: false)
                    }
                    "openApp" -> {
                        val pkg = call.argument<String>("packageName")
                        if (pkg == null) {
                            result.error(
                                "INVALID_ARGS",
                                "packageName required",
                                null
                            )
                        } else {
                            result.success(
                                launchPackage(activity.applicationContext, pkg)
                            )
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // ---- Notifications ----

    private fun registerNotifications(
        messenger: io.flutter.plugin.common.BinaryMessenger,
        activity: Activity
    ) {
        MethodChannel(messenger, "openclaw_pro/notifications")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isEnabled" -> {
                        result.success(
                            NotificationCaptureService.isEnabled(activity)
                        )
                    }
                    "openListenerSettings" -> {
                        try {
                            val intent = Intent(
                                Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            activity.startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error(
                                "NOTIFICATION_ERROR",
                                e.message,
                                null
                            )
                        }
                    }
                    "getRecent" -> {
                        val limit = call.argument<Int>("limit") ?: 50
                        result.success(
                            NotificationCaptureService.getRecent(limit)
                        )
                    }
                    "clearCaptured" -> {
                        NotificationCaptureService.clearCaptured()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(messenger, "openclaw_pro/notification_events")
            .setStreamHandler(
                object : EventChannel.StreamHandler {
                    override fun onListen(
                        arguments: Any?,
                        events: EventChannel.EventSink?
                    ) {
                        notificationSink = events
                        NotificationCaptureService.eventSink = { item ->
                            notificationSink?.success(item)
                        }
                    }

                    override fun onCancel(arguments: Any?) {
                        notificationSink = null
                        NotificationCaptureService.eventSink = null
                    }
                }
            )
    }

    // ---- Share ----

    private fun registerShare(
        messenger: io.flutter.plugin.common.BinaryMessenger
    ) {
        MethodChannel(messenger, "openclaw_pro/share")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getPendingSharedItems" -> {
                        result.success(ShareIntentHandler.drainPending())
                    }
                    "clearPending" -> {
                        ShareIntentHandler.clear()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(messenger, "openclaw_pro/share_events")
            .setStreamHandler(
                object : EventChannel.StreamHandler {
                    override fun onListen(
                        arguments: Any?,
                        events: EventChannel.EventSink?
                    ) {
                        shareSink = events
                        ShareIntentHandler.onNewItem = { item ->
                            shareSink?.success(item)
                        }
                    }

                    override fun onCancel(arguments: Any?) {
                        shareSink = null
                        ShareIntentHandler.onNewItem = null
                    }
                }
            )
    }
}
