package com.sensorypin.sensory_pin_app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.telecom.TelecomManager
import android.telephony.PhoneStateListener
import android.telephony.TelephonyCallback
import android.telephony.TelephonyManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * Android Call Manager bridge (#3) providing incoming/active call detection,
 * TelecomManager answer/reject/end, microphone mute toggle, and Caretaker SOS dialing.
 */
class CallManagerPlugin(private val activity: Activity) {
    companion object {
        private const val METHOD_CHANNEL = "com.sensorypin.sensory_pin_app/calls"
        private const val EVENT_CHANNEL = "com.sensorypin.sensory_pin_app/call_events"
        const val REQUEST_PHONE_PERMISSIONS = 4103
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val telephonyManager =
        activity.getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
    private val telecomManager =
        activity.getSystemService(Context.TELECOM_SERVICE) as? TelecomManager
    private val audioManager =
        activity.getSystemService(Context.AUDIO_SERVICE) as? AudioManager

    private var eventSink: EventChannel.EventSink? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var telephonyCallback: TelephonyCallback? = null
    @Suppress("DEPRECATION")
    private var legacyPhoneListener: PhoneStateListener? = null

    fun attach(messenger: BinaryMessenger) {
        MethodChannel(messenger, METHOD_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasPhonePermission" -> {
                    result.success(hasPhonePermissions())
                }
                "requestPhonePermission" -> {
                    if (hasPhonePermissions()) {
                        registerTelephonyState()
                        result.success(true)
                    } else {
                        pendingPermissionResult = result
                        val perms = mutableListOf(
                            Manifest.permission.READ_PHONE_STATE,
                            Manifest.permission.CALL_PHONE
                        )
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            perms.add(Manifest.permission.ANSWER_PHONE_CALLS)
                        }
                        ActivityCompat.requestPermissions(
                            activity,
                            perms.toTypedArray(),
                            REQUEST_PHONE_PERMISSIONS
                        )
                    }
                }
                "answerCall" -> {
                    result.success(answerIncomingCall())
                }
                "rejectOrEndCall" -> {
                    result.success(rejectOrEndCall())
                }
                "setMuted" -> {
                    val muted = call.argument<Boolean>("muted") ?: false
                    result.success(setMicrophoneMuted(muted))
                }
                "triggerSosCall" -> {
                    val phoneNumber = call.argument<String>("phoneNumber") ?: ""
                    result.success(triggerSosCall(phoneNumber))
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, EVENT_CHANNEL).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                eventSink = events
                if (hasPhonePermissions()) {
                    registerTelephonyState()
                }
            }

            override fun onCancel(arguments: Any?) {
                unregisterTelephonyState()
                eventSink = null
            }
        })
    }

    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray) {
        if (requestCode != REQUEST_PHONE_PERMISSIONS) return
        val granted = grantResults.isNotEmpty() &&
            grantResults.all { it == PackageManager.PERMISSION_GRANTED }
        if (granted) {
            registerTelephonyState()
        }
        pendingPermissionResult?.success(granted)
        pendingPermissionResult = null
    }

    fun dispose() {
        unregisterTelephonyState()
        eventSink = null
        pendingPermissionResult = null
    }

    private fun hasPhonePermissions(): Boolean {
        val readPhone = ContextCompat.checkSelfPermission(
            activity,
            Manifest.permission.READ_PHONE_STATE
        ) == PackageManager.PERMISSION_GRANTED
        val answerCalls = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            ContextCompat.checkSelfPermission(
                activity,
                Manifest.permission.ANSWER_PHONE_CALLS
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
        return readPhone && answerCalls
    }

    @SuppressLint("MissingPermission")
    private fun answerIncomingCall(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && hasPhonePermissions()) {
            return try {
                @Suppress("DEPRECATION")
                telecomManager?.acceptRingingCall()
                true
            } catch (_: Exception) {
                false
            }
        }
        return false
    }

    @SuppressLint("MissingPermission")
    private fun rejectOrEndCall(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && hasPhonePermissions()) {
            return try {
                @Suppress("DEPRECATION")
                telecomManager?.endCall() ?: false
            } catch (_: Exception) {
                false
            }
        }
        return false
    }

    private fun setMicrophoneMuted(muted: Boolean): Boolean {
        return try {
            audioManager?.isMicrophoneMute = muted
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun triggerSosCall(phoneNumber: String): Boolean {
        val trimmed = phoneNumber.trim()
        if (trimmed.isEmpty()) return false
        return try {
            val hasCallPerm = ContextCompat.checkSelfPermission(
                activity,
                Manifest.permission.CALL_PHONE
            ) == PackageManager.PERMISSION_GRANTED
            val action = if (hasCallPerm) Intent.ACTION_CALL else Intent.ACTION_DIAL
            val intent = Intent(action, Uri.parse("tel:$trimmed")).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            activity.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    @SuppressLint("MissingPermission")
    private fun registerTelephonyState() {
        val tm = telephonyManager ?: return
        if (!hasPhonePermissions()) return

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            if (telephonyCallback != null) return
            val callback = object : TelephonyCallback(), TelephonyCallback.CallStateListener {
                override fun onCallStateChanged(state: Int) {
                    emitCallState(state, null)
                }
            }
            telephonyCallback = callback
            tm.registerTelephonyCallback(activity.mainExecutor, callback)
        } else {
            if (legacyPhoneListener != null) return
            @Suppress("DEPRECATION")
            val listener = object : PhoneStateListener() {
                @Deprecated("Deprecated in Java")
                override fun onCallStateChanged(state: Int, phoneNumber: String?) {
                    emitCallState(state, phoneNumber)
                }
            }
            legacyPhoneListener = listener
            @Suppress("DEPRECATION")
            tm.listen(listener, PhoneStateListener.LISTEN_CALL_STATE)
        }
    }

    private fun unregisterTelephonyState() {
        val tm = telephonyManager ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            telephonyCallback?.let { tm.unregisterTelephonyCallback(it) }
            telephonyCallback = null
        } else {
            @Suppress("DEPRECATION")
            legacyPhoneListener?.let { tm.listen(it, PhoneStateListener.LISTEN_NONE) }
            legacyPhoneListener = null
        }
    }

    private fun emitCallState(state: Int, caller: String?) {
        val stateName = when (state) {
            TelephonyManager.CALL_STATE_RINGING -> "ringing"
            TelephonyManager.CALL_STATE_OFFHOOK -> "active"
            else -> "idle"
        }
        val payload = hashMapOf<String, Any?>(
            "state" to stateName,
            "caller" to caller
        )
        mainHandler.post {
            eventSink?.success(payload)
        }
    }
}
