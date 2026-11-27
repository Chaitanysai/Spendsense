package com.example.spendsense

import android.app.Activity
import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Platform bridge for handing a validated `upi://pay` link to an installed UPI
 * app (channel `spendsense/upi`).
 *
 * Two rules shape this class:
 *  - the intent carries the URI and nothing else, so no amount, VPA or note is
 *    duplicated into extras that could disagree with the link;
 *  - results are passed back raw and truncated, never interpreted. Whether a
 *    result means paid, failed or pending is decided in Dart, which is
 *    unit-testable and can stay conservative.
 *
 * Failure detail is one of four codes with a fixed message, so nothing
 * sensitive reaches Dart on the error path.
 */
class UpiChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
    private val resolver: UpiAppResolver = PackageManagerUpiAppResolver(activity),
) {
    private val launcher = UpiPaymentLauncher(resolver)

    /** Only set while an intent is actually in flight. */
    private var pending: MethodChannel.Result? = null

    init {
        MethodChannel(messenger, CHANNEL_NAME).setMethodCallHandler { call, result ->
            when (call.method) {
                "listUpiApps" -> handleList(result)
                "launchPayment" -> handleLaunch(call.arguments, result)
                else -> result.notImplemented()
            }
        }
    }

    private fun handleList(result: MethodChannel.Result) {
        val apps = try {
            resolver.installedApps()
        } catch (e: Exception) {
            emptyList()
        }
        // Sorted by label so the sheet is stable; the package breaks ties.
        val payload = apps
            .sortedWith(
                compareBy<UpiApp, String>(String.CASE_INSENSITIVE_ORDER) { it.label }
                    .thenBy { it.packageName },
            )
            .map { mapOf("package" to it.packageName, "label" to it.label) }
        result.success(payload)
    }

    private fun handleLaunch(arguments: Any?, result: MethodChannel.Result) {
        if (pending != null) {
            fail(result, UpiValidationException.LAUNCH_FAILED, "A payment is already open.")
            return
        }
        val args = arguments as? Map<*, *>
        val uri = args?.get("uri") as? String
        if (args == null || uri == null) {
            fail(result, UpiValidationException.INVALID_URI, "The payment request is not valid.")
            return
        }
        val packageName = when (val requested = args["package"]) {
            null -> null
            is String -> requested
            else -> {
                fail(
                    result,
                    UpiValidationException.PACKAGE_NOT_ALLOWED,
                    "The chosen UPI app is not valid.",
                )
                return
            }
        }

        pending = result
        try {
            launcher.launch(uri, packageName)
        } catch (e: UpiValidationException) {
            pending = null
            fail(result, e.code, e.safeMessage)
        } catch (e: Exception) {
            pending = null
            fail(result, UpiValidationException.LAUNCH_FAILED, "The UPI app could not be opened.")
        }
    }

    /**
     * Completes the waiting call when our request code comes back. Returns true
     * when the result was ours.
     *
     * With no pending call (a late or duplicate delivery) nothing happens: Dart
     * already treats a missing answer conservatively.
     */
    fun handleActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val result = pending ?: return false
        pending = null

        val payload = HashMap<String, Any?>(6)
        payload["launched"] = true
        payload["resultCode"] = resultCode
        for (key in RESULT_KEYS) {
            val value = readValue(data, key) ?: continue
            payload[key] = if (key == "response") value.take(RESPONSE_LIMIT) else value
        }
        result.success(payload)
        return true
    }

    /** Fails a pending call when the host goes away for good. */
    fun onDestroy() {
        if (activity.isChangingConfigurations) return
        val result = pending ?: return
        pending = null
        // The intent was already dispatched. Report an ambiguous outcome, never
        // "launch failed", so nobody is told that nothing was started.
        result.success(mapOf("launched" to true, "status" to "unknown"))
    }

    /**
     * UPI apps answer in a query parameter or in an extra, and casing varies by
     * app, so both spellings are checked. Nothing else is read.
     */
    private fun readValue(data: Intent?, key: String): String? {
        return try {
            val uri = data?.data
            // Opaque results throw from getQueryParameter; treat them as absent
            // so Dart classifies the outcome as unknown, never crashes.
            if (uri != null && !uri.isOpaque) {
                val fromUri = uri.getQueryParameter(key)
                if (!fromUri.isNullOrEmpty()) {
                    return if (key == "response") fromUri.take(RESPONSE_LIMIT) else fromUri
                }
            }
            val extras = data?.extras ?: return null
            for (name in EXTRA_NAMES.getValue(key)) {
                val value = extras.getString(name)
                if (!value.isNullOrEmpty()) {
                    return if (key == "response") value.take(RESPONSE_LIMIT) else value
                }
            }
            null
        } catch (_: Exception) {
            null
        }
    }

    private fun fail(result: MethodChannel.Result, code: String, message: String) {
        result.error(code, message, null)
    }

    companion object {
        const val CHANNEL_NAME = "spendsense/upi"

        /** Distinct from every request code used elsewhere in the app. */
        const val REQUEST_CODE = 0x5501

        private const val RESPONSE_LIMIT = 512

        private val RESULT_KEYS = arrayOf("status", "txnRef", "responseCode", "response")

        private val EXTRA_NAMES = mapOf(
            "status" to arrayOf("status", "Status"),
            "txnRef" to arrayOf("txnRef", "TXNRef"),
            "responseCode" to arrayOf("responseCode", "ResponseCode"),
            "response" to arrayOf("response"),
        )
    }
}
