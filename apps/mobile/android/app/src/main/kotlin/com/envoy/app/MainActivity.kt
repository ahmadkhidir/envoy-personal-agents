package com.envoy.app

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SAFETY_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                OPEN_MAIL_COMPOSER_METHOD -> openMailComposer(call, result)
                else -> result.notImplemented()
            }
        }
    }

    /**
     * Opens the device mail composer for Screen 16 Contact support
     * (`docs/Envoy/screens/16-safety-help.md`; `FEAT-011`). Reports `false`
     * instead of failing when no mail app is installed so Dart can copy the
     * support address.
     */
    private fun openMailComposer(call: MethodCall, result: MethodChannel.Result) {
        val mailtoUri = mailComposerUri(call)
        if (mailtoUri == null) {
            result.success(false)
            return
        }
        val intent = Intent(Intent.ACTION_SENDTO, mailtoUri)
        try {
            if (intent.resolveActivity(packageManager) == null) {
                result.success(false)
                return
            }
            startActivity(intent)
            result.success(true)
        } catch (_: ActivityNotFoundException) {
            result.success(false)
        } catch (_: SecurityException) {
            result.success(false)
        }
    }

    private fun mailComposerUri(call: MethodCall): Uri? {
        val rawUrl = call.argument<String>("url")?.trim().orEmpty()
        val address = call.argument<String>("address")?.trim().orEmpty()
        val candidate = when {
            rawUrl.isNotEmpty() -> rawUrl
            address.isNotEmpty() -> "mailto:$address"
            else -> return null
        }
        val uri = try {
            Uri.parse(candidate)
        } catch (_: Exception) {
            return null
        }
        if (!uri.scheme.equals("mailto", ignoreCase = true)) {
            return null
        }
        val recipient = uri.schemeSpecificPart?.substringBefore('?')?.trim().orEmpty()
        if (recipient.isEmpty() || !recipient.contains('@')) {
            return null
        }
        return uri
    }

    private companion object {
        const val SAFETY_CHANNEL = "envoy/safety"
        const val OPEN_MAIL_COMPOSER_METHOD = "openMailComposer"
    }
}
