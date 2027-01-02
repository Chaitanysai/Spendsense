package com.example.spendsense

import android.content.Context
import java.io.File
import java.io.RandomAccessFile
import java.nio.channels.FileChannel
import java.nio.channels.FileLock
import java.util.UUID
import java.util.concurrent.Semaphore
import java.util.concurrent.TimeUnit

/**
 * Cross-engine and cross-process mutex guarding SpendSense's single-writer
 * encrypted SharedPreferences ledger.
 *
 * Combines:
 *  - an in-process [Semaphore] (safe across threads when held across async
 *    MethodChannel calls, unlike ReentrantLock), and
 *  - a kernel [FileLock] on `<filesDir>/spendsense_ledger.lock` (automatically
 *    released by the OS if the process crashes or is killed).
 */
object SyncFileLock {
    private val inProcess = Semaphore(1, true)
    private val stateLock = Any()

    @Volatile
    private var activeToken: String? = null
    private var activeChannel: FileChannel? = null
    private var activeLock: FileLock? = null
    private var activeRaf: RandomAccessFile? = null

    fun acquire(context: Context, timeoutMs: Long = 30_000L): String? {
        if (!inProcess.tryAcquire(timeoutMs, TimeUnit.MILLISECONDS)) {
            return null
        }
        return try {
            val file = File(context.filesDir, "spendsense_ledger.lock")
            val raf = RandomAccessFile(file, "rw")
            val channel = raf.channel
            val deadline = System.currentTimeMillis() + timeoutMs
            var lock: FileLock? = null
            while (lock == null && System.currentTimeMillis() < deadline) {
                lock = try {
                    channel.tryLock()
                } catch (_: java.nio.channels.OverlappingFileLockException) {
                    null
                }
                if (lock == null) Thread.sleep(25)
            }
            if (lock == null) {
                channel.close()
                raf.close()
                inProcess.release()
                return null
            }
            val token = UUID.randomUUID().toString()
            synchronized(stateLock) {
                activeToken = token
                activeRaf = raf
                activeChannel = channel
                activeLock = lock
            }
            token
        } catch (e: Exception) {
            synchronized(stateLock) { cleanupLocked() }
            inProcess.release()
            null
        }
    }

    fun release(token: String) {
        val shouldRelease = synchronized(stateLock) {
            if (token != activeToken) {
                false
            } else {
                cleanupLocked()
                true
            }
        }
        if (shouldRelease) {
            inProcess.release()
        }
    }

    private fun cleanupLocked() {
        try {
            activeLock?.release()
        } catch (_: Exception) {
        }
        try {
            activeChannel?.close()
        } catch (_: Exception) {
        }
        try {
            activeRaf?.close()
        } catch (_: Exception) {
        }
        activeToken = null
        activeLock = null
        activeChannel = null
        activeRaf = null
    }
}
