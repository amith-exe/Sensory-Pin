package com.sensorypin.sensory_pin_app

import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.speech.tts.TextToSpeech
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Locale

/**
 * Native bridge for Android TextToSpeech fallback, Sarvam AI WAV playback,
 * and custom tactile waveforms (#3 Call Ring, #6 Gemini Ticks, SOS).
 */
class AssistiveBridgePlugin(private val context: Context) {
    companion object {
        private const val METHOD_CHANNEL = "com.sensorypin.sensory_pin_app/assistive"
    }

    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var mediaPlayer: MediaPlayer? = null
    private var tempAudioFile: File? = null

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
                    stopWavPlayback()
                    result.success(true)
                }
                "playWavBytes" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    if (bytes == null || bytes.isEmpty()) {
                        result.success(false)
                    } else {
                        result.success(playWavBytes(bytes))
                    }
                }
                "stopWavPlayback" -> {
                    stopWavPlayback()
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
        stopWavPlayback()
        val rate = (speechRate * 2.0f).coerceIn(0.5f, 2.0f)
        tts?.setSpeechRate(rate)
        tts?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "sensory_pin_tts")
        return true
    }

    private fun playWavBytes(bytes: ByteArray): Boolean {
        return try {
            tts?.stop()
            stopWavPlayback()
            val file = File(context.cacheDir, "sensory_pin_sarvam_tts.wav")
            file.writeBytes(bytes)
            tempAudioFile = file

            val player = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ASSISTANCE_ACCESSIBILITY)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build()
                )
                setDataSource(file.absolutePath)
                setOnCompletionListener { mp ->
                    mp.release()
                    if (mediaPlayer === mp) mediaPlayer = null
                    tempAudioFile?.delete()
                    tempAudioFile = null
                }
                setOnErrorListener { mp, _, _ ->
                    mp.release()
                    if (mediaPlayer === mp) mediaPlayer = null
                    tempAudioFile?.delete()
                    tempAudioFile = null
                    true
                }
                prepare()
                start()
            }
            mediaPlayer = player
            true
        } catch (_: Exception) {
            stopWavPlayback()
            false
        }
    }

    private fun stopWavPlayback() {
        try {
            mediaPlayer?.let { mp ->
                if (mp.isPlaying) {
                    mp.stop()
                }
                mp.release()
            }
        } catch (_: Exception) {
        } finally {
            mediaPlayer = null
            tempAudioFile?.delete()
            tempAudioFile = null
        }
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
        stopWavPlayback()
        tts?.stop()
        tts?.shutdown()
        tts = null
    }
}
