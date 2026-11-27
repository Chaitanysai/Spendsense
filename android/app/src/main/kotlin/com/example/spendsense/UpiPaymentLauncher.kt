package com.example.spendsense

/** An installed app that can open a `upi://pay` link. */
data class UpiApp(val packageName: String, val label: String)

/**
 * Everything the launcher needs from Android.
 *
 * The interface exists so the launch order and its failure codes can be tested
 * in plain JVM unit tests, with a fake that decides which apps "exist".
 */
interface UpiAppResolver {
    /** Installed apps that advertise `VIEW upi://pay`, deduplicated. */
    fun installedApps(): List<UpiApp>

    /** Whether the system can resolve [rawUri] to some app. */
    fun hasSystemHandler(rawUri: String): Boolean

    /**
     * Starts the payment. [packageName] is null when the system chooser should
     * be used instead.
     */
    fun startPayment(rawUri: String, packageName: String?)
}

/**
 * Re-validates a launch request and opens the chosen UPI app.
 *
 * The URI is verified again here rather than trusted from Dart: this is where
 * the intent is actually built, so this is where the guarantee has to hold.
 * An explicitly chosen package is only accepted when it is a plausible package
 * name *and* is in the resolved target set, so a stale choice cannot open the
 * wrong app.
 */
class UpiPaymentLauncher(private val resolver: UpiAppResolver) {

    /**
     * @throws UpiValidationException with [UpiValidationException.INVALID_URI],
     * [UpiValidationException.NO_APP], [UpiValidationException.PACKAGE_NOT_ALLOWED]
     * or [UpiValidationException.LAUNCH_FAILED]
     */
    fun launch(uri: String, packageName: String?): VerifiedUpiRequest {
        val verified = UpiIntentBuilder.verify(uri)
        val installed = resolver.installedApps()
        if (installed.isEmpty()) {
            throw UpiValidationException(
                UpiValidationException.NO_APP,
                "No UPI app is installed.",
            )
        }
        val target = when {
            packageName == null -> {
                if (resolver.hasSystemHandler(verified.rawUri)) {
                    null
                } else {
                    throw UpiValidationException(
                        UpiValidationException.NO_APP,
                        "No UPI app can open this payment.",
                    )
                }
            }
            !UpiIntentBuilder.isPackageName(packageName) -> throw UpiValidationException(
                UpiValidationException.PACKAGE_NOT_ALLOWED,
                "The chosen UPI app is not valid.",
            )
            installed.none { it.packageName == packageName } -> throw UpiValidationException(
                UpiValidationException.PACKAGE_NOT_ALLOWED,
                "The chosen UPI app is not installed.",
            )
            else -> packageName
        }

        try {
            resolver.startPayment(verified.rawUri, target)
        } catch (e: UpiValidationException) {
            throw e
        } catch (e: Exception) {
            throw UpiValidationException(
                UpiValidationException.LAUNCH_FAILED,
                "The UPI app could not be opened.",
            )
        }
        return verified
    }
}
