package com.nxg.openclawproot

import android.content.Intent
import android.os.IBinder
import org.json.JSONObject
import rikka.shizuku.ShizukuUserService
import java.io.ByteArrayOutputStream
import java.util.concurrent.TimeUnit

// User service that runs inside the Shizuku privileged process (shell,
// uid 2000). Shizuku starts it on demand through ShizukuBridge; it is
// NOT declared in AndroidManifest.xml (user services are bound through
// the Shizuku provider, not the manifest).
//
// UNVERIFIED: Kotlin cannot be compiled in this sandbox (no Gradle
// build possible here). Confirm on a device/CI build.
class ShizukuCommandService : ShizukuUserService() {

    override fun onBind(intent: Intent?): IBinder {
        return object : IShizukuCommandService.Stub() {
            override fun executeCommand(command: String): String {
                return runCommand(command)
            }
        }
    }

    private fun runCommand(command: String): String {
        val stdout = ByteArrayOutputStream()
        val stderr = ByteArrayOutputStream()
        var exitCode = -1
        try {
            val process = Runtime.getRuntime().exec(arrayOf("sh", "-c", command))
            val outThread = Thread { process.inputStream.copyTo(stdout) }
            val errThread = Thread { process.errorStream.copyTo(stderr) }
            outThread.start()
            errThread.start()
            val finished = process.waitFor(120, TimeUnit.SECONDS)
            if (!finished) {
                process.destroyForcibly()
                exitCode = 124
            } else {
                exitCode = process.exitValue()
            }
            outThread.join(2000)
            errThread.join(2000)
        } catch (e: Exception) {
            stderr.write((e.message ?: "execution failed").toByteArray(Charsets.UTF_8))
        }
        val json = JSONObject()
        json.put("stdout", stdout.toString(Charsets.UTF_8.name()))
        json.put("stderr", stderr.toString(Charsets.UTF_8.name()))
        json.put("exitCode", exitCode)
        return json.toString()
    }
}
