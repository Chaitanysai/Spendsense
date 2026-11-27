package com.example.spendsense

import java.io.ByteArrayOutputStream
import java.nio.charset.StandardCharsets

/**
 * A rejected payment attempt.
 *
 * [code] is one of the four codes the `spendsense/upi` contract allows and
 * [safeMessage] is shown to the user. Neither repeats the URI, the VPA, the
 * amount, the note or an exception message, so a failure can be logged or
 * displayed without leaking anything.
 */
class UpiValidationException(
    val code: String,
    val safeMessage: String,
) : Exception(safeMessage) {

    companion object {
        const val INVALID_URI = "invalid_uri"
        const val NO_APP = "no_app"
        const val PACKAGE_NOT_ALLOWED = "package_not_allowed"
        const val LAUNCH_FAILED = "launch_failed"
    }
}

/**
 * A `upi://pay` URI that passed every check, plus the fields that were parsed
 * out of it. [rawUri] is the original string and is what the intent carries;
 * the builder never re-serialises, so nothing is reordered or re-encoded.
 */
data class VerifiedUpiRequest(
    val rawUri: String,
    val vpa: String,
    val payeeName: String?,
    val amountMinor: Long,
    val note: String?,
    val transactionRef: String,
)

/**
 * Verifies an already-built `upi://pay` URI. Pure Kotlin: no `android.net.Uri`
 * and no framework classes, so every rule below is JVM-unit-testable.
 *
 * The checks are structural, not cosmetic:
 *  - exactly `upi://pay`, with no userinfo, port, fragment or extra path;
 *  - no raw `#` and no raw space, so nothing is ambiguous;
 *  - only the six known keys, each at most once, none of them a credential;
 *  - every value percent-decoded exactly once before validation.
 *
 * `pa` is deliberately rejected when the raw value contains `%`: a UPI ID
 * should be plain ASCII, so an encoded one means the caller encoded something
 * it should not have, and different apps disagree about how to read it.
 */
object UpiIntentBuilder {
    private const val PREFIX = "upi://"
    private const val HOST = "pay"
    private const val MAX_MINOR = 10_000_000L // 1,00,000.00 rupees
    private const val MAX_NAME = 50
    private const val MAX_NOTE = 50

    private val VPA = Regex("^[A-Za-z0-9][A-Za-z0-9._-]{1,255}@[A-Za-z][A-Za-z0-9.-]{1,63}$")
    // Exact two decimals, matching UpiPaymentRequest.amountString byte for byte.
    private val AMOUNT = Regex("^\\d{1,8}\\.\\d{2}$")
    private val REFERENCE = Regex("^[A-Za-z0-9]{8,35}$")
    private val CONTROL = Regex("[\\u0000-\\u001f\\u007f]")
    private val PACKAGE_NAME = Regex("^[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z0-9_]+)+$")

    private val ALLOWED_KEYS = setOf("pa", "pn", "am", "cu", "tn", "tr")
    private val CREDENTIAL_KEYS = setOf("pin", "otp", "password", "token", "secret", "credentials")

    /** True when [value] is shaped like a Java package name. */
    fun isPackageName(value: String): Boolean = PACKAGE_NAME.matches(value)

    /**
     * @throws UpiValidationException with code [UpiValidationException.INVALID_URI]
     */
    fun verify(rawUri: String): VerifiedUpiRequest {
        if (rawUri.isEmpty()) fail("The payment link is empty.")
        if (rawUri.indexOf('#') >= 0) fail("The payment link has a fragment.")
        if (rawUri.indexOf(' ') >= 0) fail("The payment link has an unencoded space.")
        if (!rawUri.startsWith(PREFIX)) fail("The payment link is not a UPI link.")

        val rest = rawUri.substring(PREFIX.length)
        val queryStart = rest.indexOf('?')
        if (queryStart < 0) fail("The payment link has no parameters.")
        val authority = rest.substring(0, queryStart)
        val query = rest.substring(queryStart + 1)

        if (authority.isEmpty()) fail("The payment link has no host.")
        if (authority.indexOf('@') >= 0) fail("The payment link has credentials in the authority.")
        if (authority.indexOf(':') >= 0) fail("The payment link has a port.")
        if (authority != HOST) {
            fail("The payment link is not a UPI link.")
        }
        if (query.isEmpty()) fail("The payment link has no parameters.")

        val values = HashMap<String, String>(6)
        for (pair in query.split('&')) {
            if (pair.isEmpty()) fail("The payment link has an empty parameter.")
            val separator = pair.indexOf('=')
            if (separator <= 0) fail("The payment link has a parameter without a value.")
            val key = pair.substring(0, separator).lowercase()
            if (!ALLOWED_KEYS.contains(key)) {
                fail(
                    if (CREDENTIAL_KEYS.contains(key)) {
                        "The payment link asks for a credential."
                    } else {
                        "The payment link has an unknown parameter."
                    },
                )
            }
            if (values.put(key, pair.substring(separator + 1)) != null) {
                fail("The payment link repeats a parameter.")
            }
        }

        val vpa = values["pa"] ?: fail("The UPI ID is missing.")
        if (vpa.indexOf('%') >= 0) fail("The UPI ID is encoded.")
        if (!VPA.matches(vpa)) fail("The UPI ID is not valid.")

        val currency = values["cu"] ?: fail("The currency is missing.")
        if (currency != "INR") fail("The currency must be INR.")

        val amount = values["am"] ?: fail("The amount is missing.")
        val amountMinor = parseMinor(amount)

        val reference = values["tr"] ?: fail("The payment reference is missing.")
        if (!REFERENCE.matches(reference)) fail("The payment reference is not valid.")

        // `pn` is mandatory: C1 always emits it from a validated, non-empty name.
        val payeeName = values["pn"]?.let { raw ->
            val decoded = decodeOnce(raw)
            if (decoded.isEmpty() || decoded.length > MAX_NAME) {
                fail("The recipient name is not valid.")
            }
            if (CONTROL.containsMatchIn(decoded)) {
                fail("The recipient name is not valid.")
            }
            decoded
        } ?: fail("The recipient name is missing.")

        var note: String? = null
        values["tn"]?.let { raw ->
            val decoded = decodeOnce(raw)
            if (decoded.length > MAX_NOTE) fail("The note is too long.")
            if (CONTROL.containsMatchIn(decoded)) fail("The note has unsupported characters.")
            note = decoded
        }

        return VerifiedUpiRequest(
            rawUri = rawUri,
            vpa = vpa,
            payeeName = payeeName,
            amountMinor = amountMinor,
            note = note,
            transactionRef = reference,
        )
    }

    /** Rupees to paise with integer maths only; no floating point. */
    private fun parseMinor(raw: String): Long {
        if (!AMOUNT.matches(raw)) fail("The amount is not valid.")
        val dot = raw.indexOf('.')
        val rupees = if (dot < 0) raw else raw.substring(0, dot)
        val paise = if (dot < 0) "0" else raw.substring(dot + 1)
        val minor = rupees.toLong() * 100 + paise.padEnd(2, '0').toLong()
        if (minor <= 0L) fail("The amount must be above zero.")
        if (minor > MAX_MINOR) fail("The amount is above the single-payment limit.")
        return minor
    }

    /** Decodes `%XX` exactly once, UTF-8 aware, and fails on a broken escape. */
    private fun decodeOnce(value: String): String {
        val bytes = ByteArrayOutputStream(value.length)
        var index = 0
        while (index < value.length) {
            val char = value[index]
            if (char == '%') {
                if (index + 2 >= value.length) fail("The payment link has a broken escape.")
                val high = Character.digit(value[index + 1], 16)
                val low = Character.digit(value[index + 2], 16)
                if (high < 0 || low < 0) fail("The payment link has a broken escape.")
                bytes.write((high shl 4) or low)
                index += 3
            } else {
                val chunk = char.toString().toByteArray(StandardCharsets.UTF_8)
                bytes.write(chunk, 0, chunk.size)
                index++
            }
        }
        return String(bytes.toByteArray(), StandardCharsets.UTF_8)
    }

    private fun fail(message: String): Nothing =
        throw UpiValidationException(UpiValidationException.INVALID_URI, message)
}
