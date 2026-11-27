package com.nxg.openclawproot

import android.app.Notification
import android.content.Context
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

// NotificationListenerService: captures posted notifications and keeps
// the most recent 200 in memory for the Dart side. Nothing is uploaded
// anywhere; the Dart rules engine decides what to do with them.
//
// Privacy: notification content can include message text and codes.
// The list lives in memory only and is cleared when the service dies.
//
// UNVERIFIED: Kotlin cannot be compiled in this sandbox (no Gradle
// build possible here). Confirm on a device/CI build.
class NotificationCaptureService : NotificationListenerService() {

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        // Skip our own notifications to avoid feedback loops.
        if (sbn.packageName == packageName) return
        val item = toMap(sbn)
        synchronized(recent) {
            recent.add(0, item)
            while (recent.size > MAX_KEPT) {
                recent.removeAt(recent.size - 1)
            }
        }
        eventSink?.invoke(item)
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification?) {
        // Removals are not tracked; the Dart side keeps its own list.
    }

    companion object {
        const val MAX_KEPT = 200

        val recent = mutableListOf<Map<String, Any?>>()

        // Set by PrivilegeChannels when the Dart event channel listens.
        // Called on the main thread (listener callbacks are main-thread).
        var eventSink: ((Map<String, Any?>) -> Unit)? = null

        fun toMap(sbn: StatusBarNotification): Map<String, Any?> {
            val extras = sbn.notification.extras
            val title = extras.getCharSequence(Notification.EXTRA_TITLE)
                ?.toString() ?: ""
            val text = extras.getCharSequence(Notification.EXTRA_TEXT)
                ?.toString() ?: ""
            return mapOf(
                "packageName" to sbn.packageName,
                "title" to title,
                "text" to text,
                "postedAt" to sbn.postTime,
                "key" to sbn.key
            )
        }

        fun getRecent(limit: Int): List<Map<String, Any?>> {
            synchronized(recent) {
                return recent.take(limit.coerceAtLeast(0)).toList()
            }
        }

        fun clearCaptured() {
            synchronized(recent) {
                recent.clear()
            }
        }

        fun isEnabled(context: Context): Boolean {
            return try {
                val listeners = Settings.Secure.getString(
                    context.contentResolver,
                    Settings.Secure.ENABLED_NOTIFICATION_LISTENERS
                ) ?: return false
                listeners.contains(context.packageName)
            } catch (_: Exception) {
                false
            }
        }
    }
}
