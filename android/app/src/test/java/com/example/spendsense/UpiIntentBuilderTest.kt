package com.example.spendsense

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Every rule of [UpiIntentBuilder], plus the promise that a rejection message
 * never carries data.
 */
class UpiIntentBuilderTest {

    private fun upi(vararg params: Pair<String, String>): String =
        "upi://pay?" + params.joinToString("&") { (key, value) -> "$key=$value" }

    private fun validUri(): String = upi(
        "pa" to "rahul@okhdfcbank",
        "pn" to "Rahul%20Sharma",
        "am" to "500.00",
        "cu" to "INR",
        "tn" to "Lunch",
        "tr" to "SPEND12345",
    )

    /** Codes are fixed, and the message stays free of the URI, VPA and amounts. */
    private fun assertSafe(exception: UpiValidationException) {
        assertEquals(UpiValidationException.INVALID_URI, exception.code)
        assertTrue(exception.safeMessage.isNotEmpty())
        assertFalse(exception.safeMessage.contains("upi://"))
        assertFalse(exception.safeMessage.contains("@"))
        assertFalse(exception.safeMessage.any { it.isDigit() })
    }

    private fun rejection(raw: String): UpiValidationException {
        try {
            UpiIntentBuilder.verify(raw)
        } catch (e: UpiValidationException) {
            assertSafe(e)
            return e
        }
        throw AssertionError("expected a rejection for: $raw")
    }

    @Test
    fun verifiesValidUriAndKeepsItByteForByte() {
        val raw = validUri()

        val verified = UpiIntentBuilder.verify(raw)

        assertEquals(raw, verified.rawUri)
        assertEquals("rahul@okhdfcbank", verified.vpa)
        assertEquals("Rahul Sharma", verified.payeeName)
        assertEquals(50_000L, verified.amountMinor)
        assertEquals("Lunch", verified.note)
        assertEquals("SPEND12345", verified.transactionRef)
    }

    @Test
    fun rejectsUriWithoutPayeeName() {
        // C1 always emits pn from a validated non-empty name, so native parity
        // requires it too.
        rejection(upi("pa" to "rahul@okhdfcbank", "am" to "1.00", "cu" to "INR", "tr" to "REF12345678"))
    }

    @Test
    fun rejectsTrailingSlashAfterHost() {
        rejection(validUri().replace("upi://pay?", "upi://pay/?"))
    }

    @Test
    fun rejectsEmptyUri() {
        rejection("")
    }

    @Test
    fun rejectsMissingPayee() {
        rejection(upi("am" to "500.00", "cu" to "INR", "tr" to "SPEND12345"))
    }

    @Test
    fun rejectsEmptyPayee() {
        rejection(upi("pa" to "", "am" to "500.00", "cu" to "INR", "tr" to "SPEND12345"))
    }

    @Test
    fun rejectsMalformedPayee() {
        rejection(upi("pa" to "rahul", "am" to "500.00", "cu" to "INR", "tr" to "SPEND12345"))
        rejection(upi("pa" to "rahul@", "am" to "500.00", "cu" to "INR", "tr" to "SPEND12345"))
        rejection(upi("pa" to "rahul@@okhdfcbank", "am" to "500.00", "cu" to "INR", "tr" to "SPEND12345"))
        rejection(upi("pa" to "-rahul@okhdfcbank", "am" to "500.00", "cu" to "INR", "tr" to "SPEND12345"))
    }

    @Test
    fun rejectsEncodedPayee() {
        rejection(
            upi("pa" to "rahul%40okhdfcbank", "am" to "500.00", "cu" to "INR", "tr" to "SPEND12345"),
        )
    }

    @Test
    fun rejectsMissingCurrency() {
        rejection(upi("pa" to "rahul@okhdfcbank", "am" to "500.00", "tr" to "SPEND12345"))
    }

    @Test
    fun rejectsNonRupeeCurrency() {
        rejection(upi("pa" to "rahul@okhdfcbank", "am" to "500.00", "cu" to "USD", "tr" to "SPEND12345"))
    }

    @Test
    fun rejectsZeroAmount() {
        rejection(upi("pa" to "rahul@okhdfcbank", "am" to "0", "cu" to "INR", "tr" to "SPEND12345"))
        rejection(upi("pa" to "rahul@okhdfcbank", "am" to "0.00", "cu" to "INR", "tr" to "SPEND12345"))
    }

    @Test
    fun rejectsNegativeAmount() {
        rejection(upi("pa" to "rahul@okhdfcbank", "am" to "-5", "cu" to "INR", "tr" to "SPEND12345"))
    }

    @Test
    fun rejectsAmountAboveLimit() {
        rejection(
            upi("pa" to "rahul@okhdfcbank", "am" to "100000.01", "cu" to "INR", "tr" to "SPEND12345"),
        )
    }

    @Test
    fun acceptsAmountAtLimit() {
        val verified = UpiIntentBuilder.verify(
            upi("pa" to "rahul@okhdfcbank", "pn" to "Rahul%20Sharma", "am" to "100000.00", "cu" to "INR", "tr" to "SPEND12345"),
        )
        assertEquals(10_000_000L, verified.amountMinor)
    }

    @Test
    fun rejectsAmountWithTooManyDigits() {
        rejection(
            upi("pa" to "rahul@okhdfcbank", "am" to "123456789", "cu" to "INR", "tr" to "SPEND12345"),
        )
    }

    @Test
    fun rejectsAmountWithBadDecimals() {
        rejection(upi("pa" to "rahul@okhdfcbank", "am" to "12.345", "cu" to "INR", "tr" to "SPEND12345"))
        rejection(upi("pa" to "rahul@okhdfcbank", "am" to "12.", "cu" to "INR", "tr" to "SPEND12345"))
        rejection(upi("pa" to "rahul@okhdfcbank", "am" to ".50", "cu" to "INR", "tr" to "SPEND12345"))
    }

    @Test
    fun acceptsEmptyNote() {
        val verified = UpiIntentBuilder.verify(
            upi(
                "pa" to "rahul@okhdfcbank",
                "pn" to "Rahul%20Sharma",
                "am" to "500.00",
                "cu" to "INR",
                "tn" to "",
                "tr" to "SPEND12345",
            ),
        )

        assertEquals("", verified.note)
    }

    @Test
    fun rejectsOversizedNote() {
        rejection(
            upi(
                "pa" to "rahul@okhdfcbank",
                "am" to "500.00",
                "cu" to "INR",
                "tn" to "n".repeat(51),
                "tr" to "SPEND12345",
            ),
        )
    }

    @Test
    fun acceptsMaximumLengthNote() {
        UpiIntentBuilder.verify(
            upi(
                "pa" to "rahul@okhdfcbank",
                "pn" to "Rahul%20Sharma",
                "am" to "500.00",
                "cu" to "INR",
                "tn" to "n".repeat(50),
                "tr" to "SPEND12345",
            ),
        )
    }

    @Test
    fun rejectsNoteWithControlCharacters() {
        rejection(
            upi(
                "pa" to "rahul@okhdfcbank",
                "am" to "500.00",
                "cu" to "INR",
                "tn" to "Lunch%0Adinner",
                "tr" to "SPEND12345",
            ),
        )
    }

    @Test
    fun rejectsEmptyPayeeName() {
        rejection(
            upi("pa" to "rahul@okhdfcbank", "pn" to "", "am" to "500.00", "cu" to "INR", "tr" to "SPEND12345"),
        )
    }

    @Test
    fun rejectsOversizedPayeeName() {
        rejection(
            upi(
                "pa" to "rahul@okhdfcbank",
                "pn" to "R".repeat(51),
                "am" to "500.00",
                "cu" to "INR",
                "tr" to "SPEND12345",
            ),
        )
    }

    @Test
    fun decodesSpecialCharactersOnce() {
        val verified = UpiIntentBuilder.verify(
            upi(
                "pa" to "rahul@okhdfcbank",
                "pn" to "Rahul%20%26%20Co",
                "am" to "500.00",
                "cu" to "INR",
                "tn" to "50%25%20off",
                "tr" to "SPEND12345",
            ),
        )

        assertEquals("Rahul & Co", verified.payeeName)
        assertEquals("50% off", verified.note)
    }

    @Test
    fun decodesUtf8Characters() {
        val verified = UpiIntentBuilder.verify(
            upi("pa" to "rahul@okhdfcbank", "pn" to "Rahul%20Caf%C3%A9", "am" to "500.00", "cu" to "INR", "tr" to "SPEND12345"),
        )

        assertEquals("Rahul Café", verified.payeeName)
    }

    @Test
    fun rejectsBrokenPercentEscape() {
        rejection(
            upi("pa" to "rahul@okhdfcbank", "pn" to "Rahul%2", "am" to "500.00", "cu" to "INR", "tr" to "SPEND12345"),
        )
        rejection(
            upi("pa" to "rahul@okhdfcbank", "pn" to "Rahul%zz", "am" to "500.00", "cu" to "INR", "tr" to "SPEND12345"),
        )
    }

    @Test
    fun rejectsRawFragment() {
        rejection(validUri() + "#fragment")
    }

    @Test
    fun rejectsRawSpace() {
        rejection(
            upi("pa" to "rahul@okhdfcbank", "pn" to "Rahul Sharma", "am" to "500.00", "cu" to "INR", "tr" to "SPEND12345"),
        )
    }

    @Test
    fun rejectsDuplicateKeys() {
        rejection(validUri() + "&am=1")
    }

    @Test
    fun rejectsUnknownKey() {
        rejection(validUri() + "&mode=02")
    }

    @Test
    fun rejectsCredentialKeys() {
        rejection(validUri() + "&pin=1234")
        rejection(validUri() + "&otp=999999")
        rejection(validUri() + "&token=abc")
        rejection(validUri() + "&PASSWORD=x")
    }

    @Test
    fun rejectsShortReference() {
        rejection(upi("pa" to "rahul@okhdfcbank", "am" to "500.00", "cu" to "INR", "tr" to "SHORT"))
    }

    @Test
    fun rejectsReferenceWithSeparators() {
        rejection(upi("pa" to "rahul@okhdfcbank", "am" to "500.00", "cu" to "INR", "tr" to "SPEND-1234"))
    }

    @Test
    fun rejectsNonUpiScheme() {
        rejection(validUri().replace("upi://", "https://"))
    }

    @Test
    fun rejectsWrongHost() {
        rejection(validUri().replace("pay?", "payee?"))
    }

    @Test
    fun rejectsExtraPathSegments() {
        rejection(validUri().replace("pay?", "pay/extra?"))
    }

    @Test
    fun rejectsPortAndUserInfo() {
        rejection(validUri().replace("pay?", "pay:8080?"))
        rejection(validUri().replace("pay?", "user@pay?"))
    }

    @Test
    fun rejectsMissingOrEmptyQuery() {
        rejection("upi://pay")
        rejection("upi://pay?")
        rejection(validUri() + "&")
    }

    @Test
    fun rejectsKeyWithoutValue() {
        rejection("upi://pay?pa")
    }

    @Test
    fun rejectsEmptyHost() {
        rejection("upi://?pa=rahul@okhdfcbank&am=1&cu=INR&tr=SPEND12345")
    }

    @Test
    fun acceptsReasonablePackageNames() {
        assertTrue(UpiIntentBuilder.isPackageName("com.google.android.apps.nbu.paisa.user"))
        assertTrue(UpiIntentBuilder.isPackageName("com.phonepe.app"))
        assertTrue(UpiIntentBuilder.isPackageName("a.b"))
    }

    @Test
    fun rejectsImpossiblePackageNames() {
        assertFalse(UpiIntentBuilder.isPackageName(""))
        assertFalse(UpiIntentBuilder.isPackageName("nodot"))
        assertFalse(UpiIntentBuilder.isPackageName(".com.phonepe"))
        assertFalse(UpiIntentBuilder.isPackageName("com..phonepe"))
        assertFalse(UpiIntentBuilder.isPackageName("com.phonepe."))
        assertFalse(UpiIntentBuilder.isPackageName("com.phone-pe.app"))
        assertFalse(UpiIntentBuilder.isPackageName("1com.phonepe"))
    }
}
