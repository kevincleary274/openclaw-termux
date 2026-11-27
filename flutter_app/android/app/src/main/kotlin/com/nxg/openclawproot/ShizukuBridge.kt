package com.nxg.openclawproot

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.content.pm.PackageManager
import android.net.Uri
import android.os.IBinder
import rikka.shizuku.Shizuku

// Shizuku client: availability, permission, and command execution
// through a Shizuku user service (ShizukuCommandService).
//
// Shizuku 13.x has no direct newProcess API: commands run inside a
// user service bound through the Shizuku binder. The service runs as
// shell (uid 2000), not root.
//
// UNVERIFIED: Kotlin cannot be compiled in this sandbox (no Gradle
// build possible here). Confirm on a device/CI build, especially the
// UserServiceArgs builder and unbindUserService signatures against
// dev.rikka.shizuku:api:13.1.5.
object ShizukuBridge {

    const val REQUEST_CODE_PERMISSION = 5001
    const val SHIZUKU_PACKAGE = "moe.shizuku.privileged.api"

    fun isAvailable(): Boolean {
        return try {
            Shizuku.pingBinder()
        } catch (_: Exception) {
            false
        }
    }

    fun getServerVersion(): Int {
        return try {
            Shizuku.getServerVersion()
        } catch (_: Exception) {
            -1
        }
    }

    fun isPermissionGranted(): Boolean {
        return try {
            Shizuku.checkSelfPermission() == PackageManager.PERMISSION_GRANTED
        } catch (_: Exception) {
            false
        }
    }

    fun requestPermission() {
        Shizuku.requestPermission(REQUEST_CODE_PERMISSION)
    }

    fun addPermissionResultListener(
        listener: Shizuku.OnRequestPermissionResultListener
    ) {
        Shizuku.addRequestPermissionResultListener(listener)
    }

    fun removePermissionResultListener(
        listener: Shizuku.OnRequestPermissionResultListener
    ) {
        Shizuku.removeRequestPermissionResultListener(listener)
    }

    fun isShizukuAppInstalled(context: Context): Boolean {
        return try {
            @Suppress("DEPRECATION")
            context.packageManager.getPackageInfo(SHIZUKU_PACKAGE, 0)
            true
        } catch (_: PackageManager.NameNotFoundException) {
            false
        }
    }

    // Open the Shizuku app, or its Play Store page when not installed.
    fun openShizukuApp(context: Context): Boolean {
        return try {
            val launch = context.packageManager
                .getLaunchIntentForPackage(SHIZUKU_PACKAGE)
            if (launch != null) {
                launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                context.startActivity(launch)
                true
            } else {
                val store = Intent(
                    Intent.ACTION_VIEW,
                    Uri.parse(
                        "https://play.google.com/store/apps/details?id=$SHIZUKU_PACKAGE"
                    )
                ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                context.startActivity(store)
                true
            }
        } catch (_: Exception) {
            false
        }
    }

    // Run one command as shell (uid 2000). The callback receives the
    // JSON result from the user service, or null on failure. The
    // callback runs on a background thread; callers must hop to the
    // main thread before answering a MethodChannel result.
    fun executeCommand(
        context: Context,
        command: String,
        callback: (String?) -> Unit
    ) {
        if (!isAvailable()) {
            callback(null)
            return
        }
        val args = Shizuku.UserServiceArgs(
            ComponentName(
                context.packageName,
                ShizukuCommandService::class.java.name
            )
        )
            .daemon(false)
            .processNameSuffix("shizuku_cmd")
            .debuggable(false)
            .version(1)
        val connection = object : ServiceConnection {
            override fun onServiceConnected(name: ComponentName?, binder: IBinder?) {
                if (binder == null) {
                    callback(null)
                    return
                }
                Thread {
                    try {
                        val service =
                            IShizukuCommandService.Stub.asInterface(binder)
                        val result = service.executeCommand(command)
                        try {
                            Shizuku.unbindUserService(args, this, true)
                        } catch (_: Exception) {
                        }
                        callback(result)
                    } catch (_: Exception) {
                        try {
                            Shizuku.unbindUserService(args, this, true)
                        } catch (_: Exception) {
                        }
                        callback(null)
                    }
                }.start()
            }

            override fun onServiceDisconnected(name: ComponentName?) {}
        }
        try {
            Shizuku.bindUserService(args, connection)
        } catch (_: Exception) {
            callback(null)
        }
    }
}
