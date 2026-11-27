package com.example.spendsense

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Launch ordering and failure codes, exercised against a fake app set instead of
 * a real `PackageManager`.
 */
class UpiPaymentLauncherTest {

    private val phonePe = UpiApp("com.phonepe.app", "PhonePe")
    private val gpay = UpiApp("com.google.android.apps.nbu.paisa.user", "Google Pay")

    private val uri =
        "upi://pay?pa=rahul@okhdfcbank&pn=Rahul%20Sharma&am=500.00&cu=INR&tr=SPEND12345"

    private class FakeResolver(
        private val apps: List<UpiApp>,
        private val handler: Boolean = true,
    ) : UpiAppResolver {
        var started: Pair<String, String?>? = null
        var failure: Throwable? = null

        override fun installedApps(): List<UpiApp> = apps

        override fun hasSystemHandler(rawUri: String): Boolean = handler

        override fun startPayment(rawUri: String, packageName: String?) {
            failure?.let { throw it }
            started = rawUri to packageName
        }
    }

    private fun failureOf(
        code: String,
        block: () -> Unit,
    ): UpiValidationException {
        try {
            block()
        } catch (e: UpiValidationException) {
            assertEquals(code, e.code)
            assertTrue(e.safeMessage.isNotEmpty())
            assertFalse(e.safeMessage.contains("upi://"))
            assertFalse(e.safeMessage.contains("@"))
            assertFalse(e.safeMessage.any { it.isDigit() })
            return e
        }
        throw AssertionError("expected $code")
    }

    @Test
    fun launchesChosenInstalledApp() {
        val resolver = FakeResolver(listOf(phonePe, gpay))

        val verified = UpiPaymentLauncher(resolver).launch(uri, "com.phonepe.app")

        assertEquals(uri, verified.rawUri)
        assertEquals(uri, resolver.started?.first)
        assertEquals("com.phonepe.app", resolver.started?.second)
    }

    @Test
    fun launchesSystemChooserWhenNoPackageGiven() {
        val resolver = FakeResolver(listOf(phonePe, gpay))

        UpiPaymentLauncher(resolver).launch(uri, null)

        assertEquals(uri, resolver.started?.first)
        assertNull(resolver.started?.second)
    }

    @Test
    fun rejectsPackageThatIsNotInstalled() {
        val resolver = FakeResolver(listOf(phonePe))

        failureOf(UpiValidationException.PACKAGE_NOT_ALLOWED) {
            UpiPaymentLauncher(resolver).launch(uri, "com.example.other")
        }
        assertNull(resolver.started)
    }

    @Test
    fun rejectsPackageWithBadShape() {
        val resolver = FakeResolver(listOf(phonePe))

        failureOf(UpiValidationException.PACKAGE_NOT_ALLOWED) {
            UpiPaymentLauncher(resolver).launch(uri, "phonepe")
        }
        failureOf(UpiValidationException.PACKAGE_NOT_ALLOWED) {
            UpiPaymentLauncher(resolver).launch(uri, "")
        }
        assertNull(resolver.started)
    }

    @Test
    fun rejectsWhenNoAppIsInstalled() {
        val resolver = FakeResolver(emptyList())

        failureOf(UpiValidationException.NO_APP) {
            UpiPaymentLauncher(resolver).launch(uri, null)
        }
        assertNull(resolver.started)
    }

    @Test
    fun rejectsWhenNoAppIsInstalledEvenWithChosenPackage() {
        val resolver = FakeResolver(emptyList())

        failureOf(UpiValidationException.NO_APP) {
            UpiPaymentLauncher(resolver).launch(uri, "com.phonepe.app")
        }
    }

    @Test
    fun rejectsWhenSystemHasNoHandler() {
        val resolver = FakeResolver(listOf(phonePe), handler = false)

        failureOf(UpiValidationException.NO_APP) {
            UpiPaymentLauncher(resolver).launch(uri, null)
        }
        assertNull(resolver.started)
    }

    @Test
    fun ignoresHandlerCheckWhenPackageChosen() {
        val resolver = FakeResolver(listOf(phonePe), handler = false)

        UpiPaymentLauncher(resolver).launch(uri, "com.phonepe.app")

        assertEquals("com.phonepe.app", resolver.started?.second)
    }

    @Test
    fun reportsLaunchFailure() {
        val resolver = FakeResolver(listOf(phonePe))
        resolver.failure = IllegalStateException("ActivityNotFoundException: secret detail")

        failureOf(UpiValidationException.LAUNCH_FAILED) {
            UpiPaymentLauncher(resolver).launch(uri, "com.phonepe.app")
        }
        assertNull(resolver.started)
    }

    @Test
    fun rejectsMalformedRequest() {
        val resolver = FakeResolver(listOf(phonePe))

        failureOf(UpiValidationException.INVALID_URI) {
            UpiPaymentLauncher(resolver).launch("upi://pay?am=500", "com.phonepe.app")
        }
        failureOf(UpiValidationException.INVALID_URI) {
            UpiPaymentLauncher(resolver).launch("", null)
        }
        assertNull(resolver.started)
    }
}
