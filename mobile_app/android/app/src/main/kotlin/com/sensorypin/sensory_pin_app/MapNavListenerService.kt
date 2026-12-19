package com.sensorypin.sensory_pin_app

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Android NotificationListenerService (#4) capturing Google Maps turn notifications
 * (`com.google.android.apps.maps`) and forwarding them to Flutter over EventChannel.
 */
class MapNavListenerService : NotificationListenerService() {
    companion object {
        private const val MAPS_PACKAGE = "com.google.android.apps.maps"

        @Volatile
        private var listener: ((Map<String, String>) -> Unit)? = null

        fun setNavEventListener(callback: ((Map<String, String>) -> Unit)?) {
            listener = callback
        }

        fun isNotificationAccessEnabled(context: Context): Boolean {
            val enabledListeners = Settings.Secure.getString(
                context.contentResolver,
                "enabled_notification_listeners"
            ) ?: return false
            val component = ComponentName(context, MapNavListenerService::class.java)
            return enabledListeners.contains(component.flattenToString()) ||
                enabledListeners.contains(component.flattenToShortString())
        }

        fun openNotificationAccessSettings(context: Context) {
            val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null || sbn.packageName != MAPS_PACKAGE) return
        val extras = sbn.notification?.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim() ?: ""
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim() ?: ""
        if (title.isEmpty() && text.isEmpty()) return

        listener?.invoke(
            mapOf(
                "title" to title,
                "text" to text
            )
        )
    }
}
