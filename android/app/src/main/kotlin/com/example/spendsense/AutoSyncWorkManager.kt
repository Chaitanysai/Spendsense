package com.example.spendsense

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkInfo
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Native Android WorkManager scheduler for SpendSense automatic sync.
 *
 * Design guarantees:
 *  - Separate unique periodic workers for SMS (no network required) and Gmail
 *    (requires [NetworkType.CONNECTED]).
 *  - Uses [ExistingPeriodicWorkPolicy.KEEP] on reconciliation and
 *    [ExistingPeriodicWorkPolicy.UPDATE] when intervals change, preventing
 *    duplicate workers after reboot or app updates.
 *  - No exact alarms, no permanent foreground service, no persistent
 *    notification, and no battery-optimization exemption requests.
 *  - Honest minimum interval: Android WorkManager enforces 15 minutes.
 *  - Respects Android force-stop, Doze, App Standby, and OEM limits.
 */
object AutoSyncWorkManager {
    const val WORK_SMS = "spendsense_auto_sync_sms"
    const val WORK_GMAIL = "spendsense_auto_sync_gmail"
    const val KEY_SOURCE = "source"
    const val SOURCE_SMS = "sms"
    const val SOURCE_GMAIL = "gmail"
    const val MIN_INTERVAL_MINUTES = 15L
    private const val BACKOFF_MINUTES = 15L

    private val foregroundActive = AtomicBoolean(false)

    @Volatile
    private var foregroundChannel: MethodChannel? = null

    fun setForegroundState(active: Boolean, channel: MethodChannel?) {
        foregroundActive.set(active)
        foregroundChannel = if (active) channel else null
    }

    fun isForegroundActive(): Boolean = foregroundActive.get()

    fun getForegroundChannel(): MethodChannel? = foregroundChannel

    fun syncSchedule(
        context: Context,
        smsMinutes: Int,
        gmailMinutes: Int,
        replace: Boolean,
    ) {
        val wm = WorkManager.getInstance(context.applicationContext)
        updateSource(
            wm = wm,
            uniqueName = WORK_SMS,
            source = SOURCE_SMS,
            minutes = smsMinutes,
            requiresNetwork = false,
            replace = replace,
        )
        updateSource(
            wm = wm,
            uniqueName = WORK_GMAIL,
            source = SOURCE_GMAIL,
            minutes = gmailMinutes,
            requiresNetwork = true,
            replace = replace,
        )
    }

    private fun updateSource(
        wm: WorkManager,
        uniqueName: String,
        source: String,
        minutes: Int,
        requiresNetwork: Boolean,
        replace: Boolean,
    ) {
        if (minutes <= 0) {
            wm.cancelUniqueWork(uniqueName)
            return
        }
        val clampedMinutes = minutes.toLong().coerceAtLeast(MIN_INTERVAL_MINUTES)
        val constraints = Constraints.Builder()
            .setRequiredNetworkType(
                if (requiresNetwork) NetworkType.CONNECTED else NetworkType.NOT_REQUIRED,
            )
            .build()
        val request = PeriodicWorkRequestBuilder<AutoSyncWorker>(
            clampedMinutes,
            TimeUnit.MINUTES,
        )
            .setConstraints(constraints)
            .setInputData(workDataOf(KEY_SOURCE to source))
            .setBackoffCriteria(
                BackoffPolicy.EXPONENTIAL,
                BACKOFF_MINUTES,
                TimeUnit.MINUTES,
            )
            .build()
        val policy = if (replace) {
            ExistingPeriodicWorkPolicy.UPDATE
        } else {
            ExistingPeriodicWorkPolicy.KEEP
        }
        wm.enqueueUniquePeriodicWork(uniqueName, policy, request)
    }

    fun cancelSource(context: Context, source: String) {
        val wm = WorkManager.getInstance(context.applicationContext)
        when (source) {
            SOURCE_SMS -> wm.cancelUniqueWork(WORK_SMS)
            SOURCE_GMAIL -> wm.cancelUniqueWork(WORK_GMAIL)
        }
    }

    fun cancelAll(context: Context) {
        val wm = WorkManager.getInstance(context.applicationContext)
        wm.cancelUniqueWork(WORK_SMS)
        wm.cancelUniqueWork(WORK_GMAIL)
    }

    fun getNextScheduleTimeMs(context: Context, source: String): Long? {
        return try {
            val uniqueName = when (source) {
                SOURCE_SMS -> WORK_SMS
                SOURCE_GMAIL -> WORK_GMAIL
                else -> return null
            }
            val infos = runBlocking {
                withTimeoutOrNull(5_000L) {
                    WorkManager.getInstance(context.applicationContext)
                        .getWorkInfosForUniqueWorkFlow(uniqueName)
                        .first()
                }
            } ?: return null
            val next = infos
                .filter {
                    it.state == WorkInfo.State.ENQUEUED ||
                        it.state == WorkInfo.State.RUNNING ||
                        it.state == WorkInfo.State.BLOCKED
                }
                .map { it.nextScheduleTimeMillis }
                .filter { it > 0L && it < Long.MAX_VALUE }
                .minOrNull()
            next
        } catch (_: Exception) {
            null
        }
    }
}

/**
 * Executes one scheduled SMS or Gmail incremental sync safely.
 *
 * - If the foreground [MainActivity] engine is alive, delegates directly to
 *   it so only ONE Flutter engine touches the encrypted ledger.
 * - If Android reclaimed the process or the app is in the background/locked,
 *   acquires [SyncFileLock] (cross-engine + cross-process), boots a short-lived
 *   headless [FlutterEngine] running `autoSyncBackgroundMain`, waits up to
 *   4 minutes for completion, notifies the foreground channel if attached, and
 *   destroys the engine cleanly.
 * - Never shows interactive permission or OAuth prompts.
 */
class AutoSyncWorker(
    appContext: Context,
    params: WorkerParameters,
) : CoroutineWorker(appContext, params) {

    override suspend fun doWork(): Result {
        val source = inputData.getString(AutoSyncWorkManager.KEY_SOURCE)
            ?: return Result.failure()
        if (source != AutoSyncWorkManager.SOURCE_SMS &&
            source != AutoSyncWorkManager.SOURCE_GMAIL
        ) {
            return Result.failure()
        }

        // Delegate to the live foreground engine when active.
        val fgChannel = AutoSyncWorkManager.getForegroundChannel()
        if (AutoSyncWorkManager.isForegroundActive() && fgChannel != null) {
            val outcome = invokeForeground(fgChannel, source)
            return mapOutcome(outcome)
        }

        // Headless single-writer execution when app is backgrounded or killed.
        val outcome = runHeadless(source)
        if (outcome == "disabled") {
            AutoSyncWorkManager.cancelSource(applicationContext, source)
        }
        return mapOutcome(outcome)
    }

    private suspend fun invokeForeground(
        channel: MethodChannel,
        source: String,
    ): String {
        val deferred = CompletableDeferred<String>()
        Handler(Looper.getMainLooper()).post {
            try {
                channel.invokeMethod(
                    "runSourceFromWorker",
                    mapOf("source" to source),
                    object : MethodChannel.Result {
                        override fun success(result: Any?) {
                            deferred.complete(result as? String ?: "failed")
                        }

                        override fun error(
                            errorCode: String,
                            errorMessage: String?,
                            errorDetails: Any?,
                        ) {
                            deferred.complete("retry")
                        }

                        override fun notImplemented() {
                            deferred.complete("retry")
                        }
                    },
                )
            } catch (_: Exception) {
                deferred.complete("retry")
            }
        }
        return withTimeoutOrNull(240_000L) { deferred.await() } ?: "retry"
    }

    private suspend fun runHeadless(source: String): String {
        // Wait up to 30s if another headless worker is already finishing.
        if (!headlessGate.tryAcquire(30_000L, TimeUnit.MILLISECONDS)) {
            return "busy"
        }
        return try {
            runHeadlessSerialized(source)
        } finally {
            headlessGate.release()
        }
    }

    private suspend fun runHeadlessSerialized(source: String): String {
        val mainHandler = Handler(Looper.getMainLooper())
        val done = CompletableDeferred<String>()
        var engine: FlutterEngine? = null
        var headlessHandle: AutoSyncChannel.HeadlessHandle? = null

        return try {
            withContext(Dispatchers.Main) {
                val loader = FlutterInjector.instance().flutterLoader()
                loader.startInitialization(applicationContext)
                loader.ensureInitializationComplete(applicationContext, null)

                val headless = FlutterEngine(applicationContext)
                engine = headless

                // Register the cross-engine ledger lock channel for the
                // background Dart entrypoint (and release any orphaned token +
                // shut down its executor cleanly when this worker finishes).
                headlessHandle = AutoSyncChannel.registerHeadless(
                    applicationContext,
                    headless.dartExecutor.binaryMessenger,
                )

                val resultChannel = MethodChannel(
                    headless.dartExecutor.binaryMessenger,
                    "spendsense/auto_sync_worker",
                )
                resultChannel.setMethodCallHandler { call, result ->
                    when (call.method) {
                        "getWorkerArgs" -> result.success(mapOf("source" to source))
                        "reportResult" -> {
                            val outcome = call.argument<String>("outcome") ?: "failed"
                            if (!done.isCompleted) done.complete(outcome)
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                }

                val entrypoint = DartExecutor.DartEntrypoint(
                    loader.findAppBundlePath(),
                    "autoSyncBackgroundMain",
                )
                headless.dartExecutor.executeDartEntrypoint(entrypoint)
            }

            withTimeoutOrNull(240_000L) { done.await() } ?: "retry"
        } catch (_: Exception) {
            "retry"
        } finally {
            headlessHandle?.close()
            val toDestroy = engine
            if (toDestroy != null) {
                mainHandler.post {
                    try {
                        toDestroy.destroy()
                    } catch (_: Exception) {
                    }
                }
            }
        }
    }

    private fun mapOutcome(outcome: String): Result {
        // Non-transient outcomes (user disabled sync, revoked permission,
        // missing consent, expired Gmail OAuth, unreadable ledger) return
        // success so WorkManager stops draining battery retrying until fixed.
        return when (outcome) {
            "succeeded",
            "disabled",
            "permission_denied",
            "consent_required",
            "auth_expired",
            "ledger_unavailable",
            -> Result.success()
            "busy", "offline", "retry", "failed" -> Result.retry()
            else -> Result.retry()
        }
    }

    companion object {
        private val headlessGate = java.util.concurrent.Semaphore(1, true)
    }
}
