package com.example.spendsense

import android.content.Context
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicReference

/**
 * Registers the narrow `spendsense/sync_lock` and `spendsense/auto_sync`
 * channels for both the foreground Activity engine and headless WorkManager
 * background engines.
 */
class AutoSyncChannel(
    private val context: Context,
    messenger: BinaryMessenger,
) {
    private val lockExecutor = Executors.newSingleThreadExecutor()
    private val scheduleChannel = MethodChannel(messenger, AUTO_SYNC_CHANNEL)
    private val lockChannel = MethodChannel(messenger, SYNC_LOCK_CHANNEL)

    init {
        registerLockChannel(context, lockChannel, lockExecutor, null)
        scheduleChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "syncSchedule" -> {
                    val smsMinutes = call.argument<Int>("smsMinutes") ?: 0
                    val gmailMinutes = call.argument<Int>("gmailMinutes") ?: 0
                    val replace = call.argument<Boolean>("replace") ?: false
                    AutoSyncWorkManager.syncSchedule(
                        context = context,
                        smsMinutes = smsMinutes,
                        gmailMinutes = gmailMinutes,
                        replace = replace,
                    )
                    result.success(null)
                }
                "cancelSource" -> {
                    val source = call.argument<String>("source")
                    if (source != null) {
                        AutoSyncWorkManager.cancelSource(context, source)
                    }
                    result.success(null)
                }
                "cancelAll" -> {
                    AutoSyncWorkManager.cancelAll(context)
                    result.success(null)
                }
                "getNextScheduleTimeMs" -> {
                    val source = call.argument<String>("source")
                    if (source == null) {
                        result.success(null)
                    } else {
                        lockExecutor.execute {
                            val next = AutoSyncWorkManager.getNextScheduleTimeMs(context, source)
                            android.os.Handler(android.os.Looper.getMainLooper()).post {
                                try {
                                    result.success(next)
                                } catch (_: Exception) {
                                }
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    fun onResume() {
        AutoSyncWorkManager.setForegroundState(true, scheduleChannel)
    }

    fun onPause() {
        AutoSyncWorkManager.setForegroundState(false, null)
    }

    fun onDestroy() {
        AutoSyncWorkManager.setForegroundState(false, null)
        lockExecutor.shutdown()
    }

    /** Tracks resources owned by a short-lived headless WorkManager engine. */
    class HeadlessHandle(
        private val executor: ExecutorService,
        private val ownedToken: AtomicReference<String?>,
    ) {
        /** Releases any orphaned lock token left held on timeout/crash and stops the executor. */
        fun close() {
            ownedToken.getAndSet(null)?.let { SyncFileLock.release(it) }
            executor.shutdown()
        }
    }

    companion object {
        const val AUTO_SYNC_CHANNEL = "spendsense/auto_sync"
        const val SYNC_LOCK_CHANNEL = "spendsense/sync_lock"

        fun registerHeadless(
            context: Context,
            messenger: BinaryMessenger,
        ): HeadlessHandle {
            val executor = Executors.newSingleThreadExecutor()
            val ownedToken = AtomicReference<String?>(null)
            registerLockChannel(
                context = context,
                channel = MethodChannel(messenger, SYNC_LOCK_CHANNEL),
                executor = executor,
                ownedToken = ownedToken,
            )
            return HeadlessHandle(executor, ownedToken)
        }

        private fun registerLockChannel(
            context: Context,
            channel: MethodChannel,
            executor: ExecutorService,
            ownedToken: AtomicReference<String?>?,
        ) {
            val main = android.os.Handler(android.os.Looper.getMainLooper())
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "acquire" -> {
                        executor.execute {
                            val token = SyncFileLock.acquire(context.applicationContext)
                            if (token != null) {
                                ownedToken?.set(token)
                            }
                            main.post {
                                try {
                                    if (token == null) {
                                        result.error("lock_timeout", "Could not acquire ledger lock", null)
                                    } else {
                                        result.success(token)
                                    }
                                } catch (_: Exception) {
                                    // Engine was destroyed before reply arrived; release token.
                                    if (token != null) {
                                        ownedToken?.compareAndSet(token, null)
                                        SyncFileLock.release(token)
                                    }
                                }
                            }
                        }
                    }
                    "release" -> {
                        val token = call.argument<String>("token")
                        if (token != null) {
                            executor.execute {
                                ownedToken?.compareAndSet(token, null)
                                SyncFileLock.release(token)
                                main.post {
                                    try {
                                        result.success(null)
                                    } catch (_: Exception) {
                                    }
                                }
                            }
                        } else {
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }
}
