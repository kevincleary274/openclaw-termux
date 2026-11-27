package com.nxg.openclawproot

import android.content.Intent

// Collects ACTION_SEND intents (shared text/links from other apps).
// MainActivity must forward intents here from onCreate and onNewIntent
// (see docs/handoff-privilege.md for the two lines). Items wait in a
// capped in-memory queue until Dart drains them; nothing is acted on
// automatically.
//
// UNVERIFIED: Kotlin cannot be compiled in this sandbox (no Gradle
// build possible here). Confirm on a device/CI build.
object ShareIntentHandler {

    const val MAX_KEPT = 100

    private val pending = mutableListOf<Map<String, Any?>>()

    // Set by PrivilegeChannels when the Dart event channel listens.
    var onNewItem: ((Map<String, Any?>) -> Unit)? = null

    // Returns true when the intent was a share this handler kept.
    fun handleIntent(intent: Intent?): Boolean {
        if (intent == null) return false
        if (intent.action != Intent.ACTION_SEND) return false
        val text = intent.getStringExtra(Intent.EXTRA_TEXT) ?: return false
        val item = mapOf<String, Any?>(
            "text" to text,
            "mimeType" to (intent.type ?: "text/plain"),
            "receivedAt" to System.currentTimeMillis(),
            "sourcePackage" to null
        )
        synchronized(pending) {
            pending.add(item)
            while (pending.size > MAX_KEPT) {
                pending.removeAt(0)
            }
        }
        onNewItem?.invoke(item)
        return true
    }

    // Take all pending items, clearing the queue.
    fun drainPending(): List<Map<String, Any?>> {
        synchronized(pending) {
            val copy = pending.toList()
            pending.clear()
            return copy
        }
    }

    fun clear() {
        synchronized(pending) {
            pending.clear()
        }
    }
}
