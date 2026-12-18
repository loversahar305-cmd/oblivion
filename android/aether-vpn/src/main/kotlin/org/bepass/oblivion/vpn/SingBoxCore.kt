package org.bepass.oblivion.vpn

import android.content.Context
import android.util.Log
import java.io.BufferedReader
import java.io.File
import java.io.IOException
import java.io.InputStreamReader
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.concurrent.thread

/**
 * Runs the bundled sing-box binary (libsing-box.so in the native library
 * directory, downloaded from the official SagerNet release at build
 * time) with a generated JSON config. The config exposes the same local
 * SOCKS/HTTP ports as the Aether core, so the VPN service's validation
 * probe and hev-socks5-tunnel routing work unchanged.
 */
class SingBoxCore(
    private val context: Context,
    private val onLog: (String) -> Unit,
    private val onExit: (Int, String?) -> Unit,
) {
    private val running = AtomicBoolean(false)
    private var process: Process? = null
    private var readerThread: Thread? = null

    val isRunning: Boolean get() = running.get()

    fun binary(): File {
        val nativeDir = File(context.applicationInfo.nativeLibraryDir)
        return File(nativeDir, BINARY_NAME)
    }

    fun version(): String {
        val binary = binary()
        if (!binary.canExecute()) return "unavailable"

        return runCatching {
            val process = ProcessBuilder(binary.absolutePath, "version")
                .redirectErrorStream(true)
                .start()
            val output = process.inputStream.bufferedReader().readText().trim()
            process.waitFor()
            output.lineSequence().firstOrNull()?.trim()?.ifEmpty { "unknown" }
                ?: "unknown"
        }.getOrElse { "unavailable" }
    }

    @Synchronized
    fun start(configJson: String) {
        if (running.get()) stop()

        val binary = binary()
        if (!binary.exists()) {
            onLog("[sing-box] [-] sing-box core binary is missing at ${binary.absolutePath}")
            onExit(-1, "sing-box core is not bundled in this build")
            return
        }
        if (configJson.isBlank()) {
            onLog("[sing-box] [-] no sing-box configuration was provided")
            onExit(-1, "missing sing-box configuration")
            return
        }

        ProcessReaper.clearLeftovers(BINARY_NAME, emptySet(), null)
            .forEach { onLog("[sing-box] $it") }

        val workDir = File(context.filesDir, WORK_DIR).apply { mkdirs() }
        val configFile = File(workDir, CONFIG_NAME)
        val written = runCatching { configFile.writeText(configJson) }
            .onFailure { error ->
                onLog("[sing-box] [-] could not write the config: ${error.message}")
                onExit(-1, error.message)
            }
            .isSuccess
        if (!written) return

        val builder = ProcessBuilder(
            binary.absolutePath,
            "run",
            "-c", configFile.absolutePath,
            "-D", workDir.absolutePath,
        )
            .directory(workDir)
            .redirectErrorStream(true)

        builder.environment().apply {
            put("HOME", workDir.absolutePath)
            put("TMPDIR", context.cacheDir.absolutePath)
            put(
                "SSL_CERT_DIR",
                "/apex/com.android.conscrypt/cacerts:/system/etc/security/cacerts",
            )
            put(ProcessReaper.OWNER_VARIABLE, ProcessReaper.owner())
        }

        val started = runCatching { builder.start() }.getOrElse { error ->
            onLog("[sing-box] [-] failed to launch sing-box core: ${error.message}")
            onExit(-1, error.message)
            return
        }

        process = started
        running.set(true)
        onLog("[sing-box] [+] sing-box core started")

        readerThread = thread(name = "sing-box-core-log", isDaemon = true) {
            drainOutput(started)
        }
    }

    private fun drainOutput(target: Process) {
        var problem: String? = null
        try {
            BufferedReader(InputStreamReader(target.inputStream)).use { reader ->
                while (true) {
                    val line = reader.readLine() ?: break
                    if (line.isBlank()) continue
                    val text = line.trimEnd()
                    onLog("[sing-box] $text")
                    problemOf(text)?.let { problem = it }
                }
            }
        } catch (error: IOException) {
            Log.d(TAG, "core output closed: ${error.message}")
        }

        val exitCode = runCatching { target.waitFor() }.getOrDefault(-1)
        val wasRunning = running.getAndSet(false)
        if (wasRunning) {
            onLog("[sing-box] [-] sing-box core exited with code $exitCode")
            onExit(exitCode, problem)
        }
    }

    @Synchronized
    fun stop() {
        val target = process ?: return
        running.set(false)
        process = null

        runCatching { target.destroy() }
        if (!target.waitForTimeout(GRACEFUL_SHUTDOWN_MS)) {
            runCatching { target.destroyForcibly() }
            target.waitForTimeout(GRACEFUL_SHUTDOWN_MS)
        }

        readerThread?.interrupt()
        readerThread = null
    }

    private fun Process.waitForTimeout(millis: Long): Boolean {
        val deadline = System.currentTimeMillis() + millis
        while (System.currentTimeMillis() < deadline) {
            if (!isAlive) return true
            Thread.sleep(30)
        }
        return !isAlive
    }

    companion object {
        const val BINARY_NAME = "libsing-box.so"
        private const val TAG = "SingBoxCore"
        private const val WORK_DIR = "sing-box"
        private const val CONFIG_NAME = "config.json"
        private const val GRACEFUL_SHUTDOWN_MS = 1500L

        private val ANSI = Regex("""\u001B\[[0-9;]*m""")

        /** Last fatal/error line, cleaned up for the failure message. */
        fun problemOf(line: String): String? {
            val text = line.replace(ANSI, "").trim()
            val marker = when {
                text.contains("FATAL") -> "FATAL"
                text.contains("ERROR") -> "ERROR"
                else -> return null
            }
            val detail = text.substringAfter(marker).trim(' ', ':', '-', ']')
            return detail.ifEmpty { null }
        }
    }
}
