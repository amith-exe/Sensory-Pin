package com.sensorypin.sensory_pin_app

import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.speech.tts.TextToSpeech
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * Native bridge for Android TextToSpeech fallback and custom tactile waveforms
 * (#3 Call Ring, #6 Gemini Ticks, SOS). Map notification capture is handled by
 * [NavNotificationListenerService] and [DirectionalHapticEngine].
 */
class AssistiveBridgePlugin(private val context: Context) {
    companion object {
        private const val METHOD_CHANNEL = "com.sensorypin.sensory_pin_app/assistive"
    }

    private var tts: TextToSpeech? = null
    private var ttsReady = false

    fun attach(messenger: BinaryMessenger) {
        tts = TextToSpeech(context.applicationContext) { status ->
            ttsReady = (status == TextToSpeech.SUCCESS)
            if (ttsReady) {
                tts?.language = Locale.US
            }
        }

        MethodChannel(messenger, METHOD_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "speak" -> {
                    val text = call.argument<String>("text") ?: ""
                    val speechRate = (call.argument<Double>("speechRate") ?: 0.50).toFloat()
                    result.success(speakText(text, speechRate))
                }
                "stopSpeaking" -> {
                    tts?.stop()
                    result.success(true)
                }
                "vibrateWaveform" -> {
                    val rawTimings = call.argument<List<Number>>("timings")
                    if (rawTimings != null && rawTimings.isNotEmpty()) {
                        vibrateWaveform(rawTimings.map { it.toLong() }.toLongArray())
                    }
                    result.success(true)
                }
                "hasMapNotificationAccess" -> {
                    result.success(NavNotificationListenerService.isNotificationAccessGranted(context))
                }
                "openMapNotificationSettings" -> {
                    NavNotificationListenerService.openNotificationAccessSettings(context)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun speakText(text: String, speechRate: Float): Boolean {
        if (!ttsReady || text.isBlank()) return false
        val rate = (speechRate * 2.0f).coerceIn(0.5f, 2.0f)
        tts?.setSpeechRate(rate)
        tts?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "sensory_pin_tts")
        return true
    }

    @Suppress("DEPRECATION")
    private fun vibrateWaveform(timings: LongArray) {
        try {
            val vibrator: Vibrator? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vm = context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                vm?.defaultVibrator
            } else {
                context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            }
            if (vibrator == null || !vibrator.hasVibrator()) return

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vibrator.vibrate(VibrationEffect.createWaveform(timings, -1))
            } else {
                vibrator.vibrate(timings, -1)
            }
        } catch (_: Exception) {
        }
    }

    fun dispose() {
        tts?.stop()
        tts?.shutdown()
        tts = null
    }
}
