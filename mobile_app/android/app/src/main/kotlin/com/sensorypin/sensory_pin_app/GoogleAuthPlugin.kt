package com.sensorypin.sensory_pin_app

import android.accounts.AccountManager
import android.app.Activity
import android.content.Intent
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Native Android Google Account picker bridge using AccountManager.
 * Requires zero external Play Services / pub.dev dependencies so offline builds stay clean.
 */
class GoogleAuthPlugin(private val activity: Activity) {
    companion object {
        private const val CHANNEL = "com.sensorypin.sensory_pin_app/google_auth"
        const val REQUEST_CHOOSE_ACCOUNT = 4109
    }

    private var pendingResult: MethodChannel.Result? = null

    fun attach(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "signInWithGoogle" -> {
                    if (pendingResult != null) {
                        result.error("IN_PROGRESS", "Google account picker already open.", null)
                        return@setMethodCallHandler
                    }
                    pendingResult = result
                    launchAccountPicker()
                }
                else -> result.notImplemented()
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun launchAccountPicker() {
        try {
            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                AccountManager.newChooseAccountIntent(
                    null,
                    null,
                    arrayOf("com.google"),
                    null,
                    null,
                    null,
                    null
                )
            } else {
                AccountManager.newChooseAccountIntent(
                    null,
                    null,
                    arrayOf("com.google"),
                    false,
                    null,
                    null,
                    null,
                    null
                )
            }
            activity.startActivityForResult(intent, REQUEST_CHOOSE_ACCOUNT)
        } catch (e: Exception) {
            pendingResult?.success(
                mapOf(
                    "status" to "error",
                    "error" to (e.message ?: "Unable to open Google account picker")
                )
            )
            pendingResult = null
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CHOOSE_ACCOUNT) return false
        val result = pendingResult ?: return true
        pendingResult = null

        if (resultCode == Activity.RESULT_OK && data != null) {
            val accountName = data.getStringExtra(AccountManager.KEY_ACCOUNT_NAME)?.trim()
            if (!accountName.isNullOrEmpty()) {
                result.success(
                    mapOf(
                        "status" to "ok",
                        "email" to accountName
                    )
                )
                return true
            }
        }

        result.success(
            mapOf(
                "status" to "cancelled",
                "error" to "No Google account selected. Add a Google account in device settings or enter email manually."
            )
        )
        return true
    }

    fun dispose() {
        pendingResult = null
    }
}
