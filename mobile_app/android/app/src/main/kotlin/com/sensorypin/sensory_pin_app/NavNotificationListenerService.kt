package com.sensorypin.sensory_pin_app

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import io.flutter.plugin.common.EventChannel

/**
 * Background NotificationListenerService that silently captures live walking
 * turn-by-turn navigation notifications from installed Maps apps without
 * requiring paid Maps API keys or spoken audio output.
 */
class NavNotificationListenerService : NotificationListenerService() {

    companion object {
        private val SUPPORTED_NAV_PACKAGES = setOf(
            "com.google.android.apps.maps",
            "net.osmand",
            "net.osmand.plus",
            "app.organicmaps",
            "com.waze",
        )

        private val mainHandler = Handler(Looper.getMainLooper())

        @Volatile
        private var eventSink: EventChannel.EventSink? = null

        @Volatile
        private var latestPayload: Map<String, Any>? = null

        @Volatile
        private var lastDedupeKey: String? = null

        @Volatile
        private var lastEventTimeMs: Long = 0L

        fun attachEventSink(sink: EventChannel.EventSink?) {
            eventSink = sink
            val cached = latestPayload
            if (sink != null && cached != null) {
                mainHandler.post {
                    eventSink?.success(cached)
                }
            }
        }

        fun getLatestPayload(): Map<String, Any>? = latestPayload

        fun isNotificationAccessGranted(context: Context): Boolean {
            val enabledListeners = Settings.Secure.getString(
                context.contentResolver,
                "enabled_notification_listeners"
            ) ?: return false
            val componentName = ComponentName(context, NavNotificationListenerService::class.java)
            val flattened = componentName.flattenToString()
            val shortFlattened = componentName.flattenToShortString()
            return enabledListeners.split(':').any { entry ->
                entry.equals(flattened, ignoreCase = true) ||
                    entry.equals(shortFlattened, ignoreCase = true)
            }
        }

        fun openNotificationAccessSettings(context: Context) {
            val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
        }
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        try {
            activeNotifications?.forEach { sbn ->
                processNotification(sbn)
            }
        } catch (_: Exception) {
            // Ignore transient system IPC errors on listener bind
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        processNotification(sbn)
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification?) {
        if (sbn == null) return
        val pkg = sbn.packageName ?: return
        if (pkg in SUPPORTED_NAV_PACKAGES && latestPayload?.get("package") == pkg) {
            val cleared = mapOf<String, Any>(
                "package" to pkg,
                "title" to "",
                "text" to "",
                "subText" to "",
                "removed" to true,
                "timestampMs" to System.currentTimeMillis()
            )
            latestPayload = null
            lastDedupeKey = null
            mainHandler.post {
                eventSink?.success(cleared)
            }
        }
    }

    private fun processNotification(sbn: StatusBarNotification) {
        val pkg = sbn.packageName ?: return
        val notification = sbn.notification ?: return
        val isSupportedPkg = pkg in SUPPORTED_NAV_PACKAGES
        val isNavCategory = notification.category == Notification.CATEGORY_NAVIGATION

        if (!isSupportedPkg && !isNavCategory) {
            return
        }

        val extras = notification.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim().orEmpty()
        val text = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
            ?: extras.getCharSequence(Notification.EXTRA_TEXT))
            ?.toString()?.trim().orEmpty()
        val subText = extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString()?.trim().orEmpty()

        if (title.isEmpty() && text.isEmpty() && subText.isEmpty()) {
            return
        }

        val dedupeKey = "$pkg|$title|$text|$subText"
        val now = System.currentTimeMillis()
        if (dedupeKey == lastDedupeKey && (now - lastEventTimeMs) < 1500L) {
            return
        }

        lastDedupeKey = dedupeKey
        lastEventTimeMs = now

        val payload = mapOf<String, Any>(
            "package" to pkg,
            "title" to title,
            "text" to text,
            "subText" to subText,
            "removed" to false,
            "timestampMs" to now
        )
        latestPayload = payload

        mainHandler.post {
            eventSink?.success(payload)
        }
    }
}
