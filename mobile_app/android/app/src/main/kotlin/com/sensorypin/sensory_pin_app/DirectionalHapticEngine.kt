package com.sensorypin.sensory_pin_app

import android.content.Context
import android.media.AudioAttributes
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

/**
 * Native Android tactile waveform engine for directional navigation cues
 * (LEFT, RIGHT, STRAIGHT, ARRIVED) supporting API 24+.
 */
class DirectionalHapticEngine(private val context: Context) {

    companion object {
        // Distinct tactile signatures (delay/on/off/on in milliseconds)
        private val PATTERN_LEFT = longArrayOf(0, 110, 85, 110)          // 2 short taps
        private val PATTERN_RIGHT = longArrayOf(0, 320)                  // 1 sustained pulse
        private val PATTERN_STRAIGHT = longArrayOf(0, 85)                // 1 brief tick
        private val PATTERN_UTURN = longArrayOf(0, 120, 80, 120, 80, 120) // 3 quick U-turn pulses
        private val PATTERN_ARRIVED = longArrayOf(0, 140, 80, 140, 80, 320) // 3-beat cadence
    }

    private fun getVibrator(): Vibrator? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val manager = context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
            manager?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
    }

    fun triggerCue(directionCode: String): Boolean {
        val timings = when (directionCode.uppercase()) {
            "LEFT" -> PATTERN_LEFT
            "RIGHT" -> PATTERN_RIGHT
            "STRAIGHT" -> PATTERN_STRAIGHT
            "U_TURN", "UTURN" -> PATTERN_UTURN
            "ARRIVED" -> PATTERN_ARRIVED
            else -> return false
        }

        val vibrator = getVibrator() ?: return false
        if (!vibrator.hasVibrator()) return false

        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                val effect = VibrationEffect.createWaveform(timings, -1)
                val attrs = VibrationAttributes.Builder()
                    .setUsage(VibrationAttributes.USAGE_ACCESSIBILITY)
                    .build()
                vibrator.vibrate(effect, attrs)
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val effect = VibrationEffect.createWaveform(timings, -1)
                @Suppress("DEPRECATION")
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                @Suppress("DEPRECATION")
                vibrator.vibrate(effect, attrs)
            } else {
                @Suppress("DEPRECATION")
                vibrator.vibrate(timings, -1)
            }
            true
        } catch (_: Exception) {
            false
        }
    }
}
