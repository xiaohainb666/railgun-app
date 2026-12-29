package com.railgun

import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import rikka.shizuku.Shizuku
import rikka.shizuku.ShizukuRemoteProcess
import java.io.File
import java.io.InputStream
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

class MainActivity : FlutterActivity() {
    companion object {
        private const val TAG = "Railgun"
        private const val SHIZUKU_CHANNEL = "stellar/shizuku"
        private const val DEVICE_INFO_CHANNEL = "stellar/device_info"
        private const val SHELL_CHANNEL = "stellar/shell"
        private const val MANAGERS_CHANNEL = "stellar/managers"
        private const val PREFS_CHANNEL = "stellar/prefs"
        private const val SHIZUKU_PACKAGE = "moe.shizuku.privileged.api"
        private const val ENGINE_DIR = "/data/local/tmp/ek99235"
        private const val PERMISSION_REQUEST_CODE = 0x5241

        /** Package name -> user-facing manager name. Order is preference order. */
        private val MANAGER_PACKAGES = linkedMapOf(
            "com.sukisu.nova" to "SukiSU Nova",
            "me.weishu.kernelsu" to "KernelSU",
            "me.yuki.fina" to "FinaSU",
            "com.rifsxd.ksunext" to "KernelSU Next",
            "com.sukisu.ultra" to "SukiSU Ultra",
        )

        /** engine asset path (relative to assets/engine/) -> executable bit. */
        private val ENGINE_ASSETS = linkedMapOf(
            "railgun" to true,
            "ksud_bind" to true,
            "ksud_from_manager.sh" to true,
            "chain.sh" to true,
            "run.sh" to true,
            "check_uhid.sh" to true,
            "profiles/6.12.81-android16-6-gc3e244f20fca-abogki576505657-4k.txt" to false,
            "profiles/6.12.81-android16-6-g84df9a467c3b-abogki592481371-4k.txt" to false,
            "profiles/6.12.81-android16-6-g4b700b5a3cba-abogki597212385-4k.txt" to false,
            "maps/6.12.81-android16-6-gc3e244f20fca-abogki576505657-4k.map" to false,
            "maps/6.12.81-android16-6-g84df9a467c3b-abogki592481371-4k.map" to false,
            "maps/6.12.81-android16-6-g4b700b5a3cba-abogki597212385-4k.map" to false,
        )

        /** Root-level files from pre-profile-v2 packages; they must not be reused. */
        private val LEGACY_ENGINE_FILES = listOf(
            "System.map",
            "profile-6.12.81.txt",
            "profile.txt",
        )
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val worker = Executors.newCachedThreadPool()
    private val prefs by lazy { getSharedPreferences("railgun_prefs", MODE_PRIVATE) }

    private var shizukuChannel: MethodChannel? = null
    private var shellChannel: MethodChannel? = null
    private var deviceInfoChannel: MethodChannel? = null
    private var managersChannel: MethodChannel? = null
    private var prefsChannel: MethodChannel? = null

    private var pendingPermissionResult: MethodChannel.Result? = null
    private var listenersRegistered = false
    private var binderReceivedListener: Shizuku.OnBinderReceivedListener? = null
    private var binderDeadListener: Shizuku.OnBinderDeadListener? = null

    private val permissionListener =
        Shizuku.OnRequestPermissionResultListener { requestCode, grantResult ->
            if (requestCode != PERMISSION_REQUEST_CODE) return@OnRequestPermissionResultListener
            val pending = pendingPermissionResult
            pendingPermissionResult = null
            if (pending != null) {
                pending.success(grantResult == PackageManager.PERMISSION_GRANTED)
            }
            notifyShizukuChanged()
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Shizuku's provider is declared in the manifest.  The provider and the
        // binder listeners are registered in configureFlutterEngine() so that
        // the Dart side is always attached before the first event is sent.
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        shizukuChannel = MethodChannel(messenger, SHIZUKU_CHANNEL).also { ch ->
            ch.setMethodCallHandler { call, result -> handleShizukuCall(call, result) }
        }
        deviceInfoChannel = MethodChannel(messenger, DEVICE_INFO_CHANNEL).also { ch ->
            ch.setMethodCallHandler { call, result -> handleDeviceInfoCall(call, result) }
        }
        shellChannel = MethodChannel(messenger, SHELL_CHANNEL).also { ch ->
            ch.setMethodCallHandler { call, result -> handleShellCall(call, result) }
        }
        managersChannel = MethodChannel(messenger, MANAGERS_CHANNEL).also { ch ->
            ch.setMethodCallHandler { call, result -> handleManagersCall(call, result) }
        }
        prefsChannel = MethodChannel(messenger, PREFS_CHANNEL).also { ch ->
            ch.setMethodCallHandler { call, result -> handlePrefsCall(call, result) }
        }

        if (!listenersRegistered) {
            Shizuku.addRequestPermissionResultListener(permissionListener)
            binderReceivedListener = Shizuku.OnBinderReceivedListener { notifyShizukuChanged() }
            binderDeadListener = Shizuku.OnBinderDeadListener { notifyShizukuChanged() }
            Shizuku.addBinderReceivedListenerSticky(binderReceivedListener!!)
            Shizuku.addBinderDeadListener(binderDeadListener!!)
            listenersRegistered = true
        }
        notifyShizukuChanged()
    }

    override fun onDestroy() {
        if (listenersRegistered) {
            binderReceivedListener?.let { Shizuku.removeBinderReceivedListener(it) }
            binderDeadListener?.let { Shizuku.removeBinderDeadListener(it) }
            Shizuku.removeRequestPermissionResultListener(permissionListener)
            listenersRegistered = false
        }
        pendingPermissionResult = null
        super.onDestroy()
    }

    // ---------------------------------------------------------------------
    // Shizuku channel
    // ---------------------------------------------------------------------

    private val stringArrayClass = arrayOf<String>().javaClass

    private fun handleShizukuCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "checkShizukuStatus" -> result.success(shizukuStatus())
            "requestShizukuPermission" -> requestShizukuPermission(result)
            else -> result.notImplemented()
        }
    }

    private fun notifyShizukuChanged() {
        mainHandler.post {
            try {
                shizukuChannel?.invokeMethod("statusChanged", shizukuStatus())
            } catch (_: Throwable) {
                // The Flutter side is gone or the binder is in transition.
            }
        }
    }

    private fun requestShizukuPermission(result: MethodChannel.Result) {
        val hasBinder = try {
            Shizuku.pingBinder()
        } catch (_: Throwable) {
            false
        }
        if (!hasBinder) {
            result.success(false)
            return
        }
        val granted = try {
            Shizuku.checkSelfPermission() == PackageManager.PERMISSION_GRANTED
        } catch (_: Throwable) {
            false
        }
        if (granted) {
            result.success(true)
            return
        }
        val rationale = try {
            Shizuku.shouldShowRequestPermissionRationale()
        } catch (_: Throwable) {
            false
        }
        if (rationale) {
            // The user chose "deny and don't ask again"; Shizuku will not show
            // the dialog again.  The manual page explains how to re-enable it.
            result.success(false)
            return
        }

        pendingPermissionResult?.success(false)
        pendingPermissionResult = result
        mainHandler.postDelayed({
            if (pendingPermissionResult === result) {
                pendingPermissionResult = null
                result.success(false)
            }
        }, 60_000L)
        try {
            Shizuku.requestPermission(PERMISSION_REQUEST_CODE)
        } catch (t: Throwable) {
            pendingPermissionResult = null
            result.success(false)
        }
    }

    private fun shizukuInstalled(): Boolean {
        return try {
            packageManager.getPackageInfo(SHIZUKU_PACKAGE, 0)
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun shizukuStatus(): Map<String, Any?> {
        val installed = shizukuInstalled()
        var binderAlive = false
        var permissionGranted = false
        var version: Int? = null
        var uid: Int? = null
        var rationale = false
        try {
            binderAlive = Shizuku.pingBinder()
        } catch (_: Throwable) {
            binderAlive = false
        }
        if (binderAlive) {
            try {
                permissionGranted = Shizuku.checkSelfPermission() == PackageManager.PERMISSION_GRANTED
            } catch (_: Throwable) {
                permissionGranted = false
            }
            try {
                version = Shizuku.getVersion()
            } catch (_: Throwable) {
                version = null
            }
            try {
                uid = Shizuku.getUid()
            } catch (_: Throwable) {
                uid = null
            }
            if (!permissionGranted) {
                try {
                    rationale = Shizuku.shouldShowRequestPermissionRationale()
                } catch (_: Throwable) {
                    rationale = false
                }
            }
        }
        val status = when {
            binderAlive && permissionGranted -> "authorized"
            binderAlive -> "not_authorized"
            installed -> "not_running"
            else -> "not_installed"
        }
        return mapOf(
            "status" to status,
            "installed" to installed,
            "binderAlive" to binderAlive,
            "permissionGranted" to permissionGranted,
            "version" to version,
            "backendUid" to uid,
            "shouldShowRationale" to rationale,
        )
    }

    // ---------------------------------------------------------------------
    // Device info channel
    // ---------------------------------------------------------------------

    private fun handleDeviceInfoCall(call: MethodCall, result: MethodChannel.Result) {
        worker.execute {
            val value: Any? = try {
                when (call.method) {
                    "getKernelVersion" -> kernelVersion()
                    "getDeviceModel" -> Build.MODEL?.trim()?.takeIf { it.isNotEmpty() }
                    "getSystemFingerprint" -> Build.FINGERPRINT?.trim()?.takeIf { it.isNotEmpty() }
                    "getSelinuxStatus" -> selinuxStatus()
                    else -> null
                }
            } catch (t: Throwable) {
                Log.w(TAG, "device info failed: ${call.method}", t)
                null
            }
            mainHandler.post {
                if (call.method in setOf(
                        "getKernelVersion",
                        "getDeviceModel",
                        "getSystemFingerprint",
                        "getSelinuxStatus",
                    )
                ) {
                    result.success(value)
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    private fun kernelVersion(): String? {
        try {
            val os = System.getProperty("os.version")?.trim()
            if (!os.isNullOrEmpty()) return os
        } catch (_: Throwable) {
        }
        try {
            val raw = File("/proc/version").readText()
            val match = Regex("Linux version\\s+(\\S+)").find(raw)
            if (match != null) return match.groupValues[1].trim()
        } catch (_: Throwable) {
        }
        return runProcessCapture(listOf("uname", "-r"))?.takeIf { it.isNotEmpty() }
    }

    private fun selinuxStatus(): String? {
        try {
            val raw = File("/sys/fs/selinux/enforce").readText().trim()
            when (raw) {
                "1" -> return "强制执行 (Enforcing)"
                "0" -> return "宽容模式 (Permissive)"
            }
        } catch (_: Throwable) {
        }
        val ge = runProcessCapture(listOf("getenforce"))?.lowercase()
        if (ge != null) {
            if (ge.contains("enforcing")) return "强制执行 (Enforcing)"
            if (ge.contains("permissive")) return "宽容模式 (Permissive)"
            if (ge.contains("disabled")) return "已禁用 (Disabled)"
        }
        val boot = runProcessCapture(listOf("getprop", "ro.boot.selinux"))?.lowercase()
        if (boot != null) {
            if (boot.contains("enforcing")) return "强制执行 (Enforcing)"
            if (boot.contains("permissive")) return "宽容模式 (Permissive)"
        }
        return null
    }

    private fun runProcessCapture(command: List<String>): String? {
        return try {
            val process = ProcessBuilder(command).redirectErrorStream(true).start()
            val out = process.inputStream.bufferedReader().use { it.readText() }
            if (!process.waitFor(2, TimeUnit.SECONDS)) {
                process.destroy()
            }
            out.trim().takeIf { it.isNotEmpty() }
        } catch (_: Throwable) {
            null
        }
    }

    // ---------------------------------------------------------------------
    // Manager detection channel
    // ---------------------------------------------------------------------

    private fun handleManagersCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "getInstalledManagers") {
            result.notImplemented()
            return
        }
        worker.execute {
            val managers = mutableListOf<Map<String, String>>()
            for ((pkg, label) in MANAGER_PACKAGES) {
                try {
                    val info = packageManager.getPackageInfo(pkg, 0)
                    val appInfo = info.applicationInfo
                    if (appInfo != null && appInfo.enabled) {
                        managers.add(mapOf("package" to pkg, "name" to label))
                    }
                } catch (_: Throwable) {
                }
            }
            mainHandler.post { result.success(managers) }
        }
    }

    // ---------------------------------------------------------------------
    // SharedPreferences channel (replaces plugin dependencies)
    // ---------------------------------------------------------------------

    private fun handlePrefsCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "getString" -> {
                    val key = call.argument<String>("key") ?: ""
                    val fallback = call.argument<String>("default") ?: ""
                    result.success(prefs.getString(key, fallback))
                }
                "setString" -> {
                    val key = call.argument<String>("key") ?: ""
                    val value = call.argument<String>("value") ?: ""
                    result.success(prefs.edit().putString(key, value).commit())
                }
                "getBool" -> {
                    val key = call.argument<String>("key") ?: ""
                    val fallback = call.argument<Boolean>("default") ?: false
                    result.success(prefs.getBoolean(key, fallback))
                }
                "setBool" -> {
                    val key = call.argument<String>("key") ?: ""
                    val value = call.argument<Boolean>("value") ?: false
                    result.success(prefs.edit().putBoolean(key, value).commit())
                }
                else -> result.notImplemented()
            }
        } catch (t: Throwable) {
            result.error("PREFS_ERROR", t.message ?: t.toString(), null)
        }
    }

    // ---------------------------------------------------------------------
    // Shell bridge
    // ---------------------------------------------------------------------

    private fun handleShellCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "runCommand" -> {
                val command = call.argument<String>("command") ?: ""
                val timeoutMs = (call.argument<Number>("timeoutMs")?.toLong() ?: 30_000L)
                        .coerceIn(1_000L, 180_000L)
                worker.execute {
                    val response = if (command.isBlank()) {
                        shellError("empty command")
                    } else {
                        runShell(command, timeoutMs)
                    }
                    mainHandler.post { result.success(response) }
                }
            }
            "prepareEngine" -> {
                worker.execute {
                    val response = prepareEngine()
                    mainHandler.post { result.success(response) }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun shellError(message: String): Map<String, Any?> = mapOf(
        "success" to false,
        "error" to message,
        "exitCode" to null,
        "stdout" to "",
        "stderr" to "",
        "timedOut" to false,
    )

    private fun ensureShizukuAuthorized(): String? {
        return try {
            if (!Shizuku.pingBinder()) return "SHIZUKU_NOT_RUNNING"
            if (Shizuku.checkSelfPermission() != PackageManager.PERMISSION_GRANTED) return "SHIZUKU_NOT_AUTHORIZED"
            null
        } catch (t: Throwable) {
            "SHIZUKU_ERROR: ${t.message ?: t.javaClass.simpleName}"
        }
    }

    private fun newShizukuProcess(command: Array<String>): ShizukuRemoteProcess {
        val method = Shizuku::class.java.getDeclaredMethod(
            "newProcess",
            stringArrayClass,
            stringArrayClass,
            String::class.java,
        )
        method.isAccessible = true
        return method.invoke(null, command, null, null) as ShizukuRemoteProcess
    }

    private fun drain(stream: InputStream, sink: StringBuilder): Thread =
        Thread {
            try {
                stream.bufferedReader().use { reader ->
                    var line = reader.readLine()
                    while (line != null) {
                        sink.append(line).append('\n')
                        line = reader.readLine()
                    }
                }
            } catch (_: Throwable) {
            }
        }.also {
            it.isDaemon = true
            it.start()
        }

    private fun runShell(command: String, timeoutMs: Long): Map<String, Any?> {
        ensureShizukuAuthorized()?.let { return shellError(it) }
        val process = try {
            newShizukuProcess(arrayOf("/system/bin/sh", "-c", command))
        } catch (t: Throwable) {
            return shellError("spawn failed: ${t.message ?: t.javaClass.simpleName}")
        }
        val out = StringBuilder()
        val err = StringBuilder()
        val outThread = drain(process.inputStream, out)
        val errThread = drain(process.errorStream, err)
        var finished = false
        var exitCode: Int? = null
        try {
            finished = process.waitForTimeout(timeoutMs, TimeUnit.MILLISECONDS)
            if (!finished) {
                process.destroy()
            } else {
                exitCode = try {
                    process.exitValue()
                } catch (_: Throwable) {
                    null
                }
            }
        } catch (t: Throwable) {
            try {
                process.destroy()
            } catch (_: Throwable) {
            }
            return shellError("wait failed: ${t.message ?: t.javaClass.simpleName}")
        }
        outThread.join(2_000L)
        errThread.join(2_000L)
        return mapOf(
            "success" to (finished && exitCode == 0),
            "error" to if (finished) null else "TIMEOUT",
            "exitCode" to exitCode,
            "stdout" to out.toString(),
            "stderr" to err.toString(),
            "timedOut" to !finished,
        )
    }

    private fun uploadAsset(name: String, executable: Boolean): String? {
        val target = "$ENGINE_DIR/$name"
        val parent = target.substringBeforeLast('/')
        val process = try {
            newShizukuProcess(
                arrayOf(
                    "/system/bin/sh",
                    "-c",
                    "mkdir -p '$parent' && rm -f '$target' && cat > '$target'",
                )
            )
        } catch (t: Throwable) {
            return "spawn for $name failed: ${t.message ?: t.javaClass.simpleName}"
        }
        val out = StringBuilder()
        val err = StringBuilder()
        val outThread = drain(process.inputStream, out)
        val errThread = drain(process.errorStream, err)
        try {
            assets.open("flutter_assets/assets/engine/$name").use { input ->
                process.outputStream.use { output ->
                    input.copyTo(output, 64 * 1024)
                }
            }
        } catch (t: Throwable) {
            try {
                process.destroy()
            } catch (_: Throwable) {
            }
            outThread.join(1_000L)
            errThread.join(1_000L)
            return "asset $name: ${t.message ?: t.javaClass.simpleName}"
        }
        val finished = try {
            process.waitForTimeout(120_000L, TimeUnit.MILLISECONDS)
        } catch (t: Throwable) {
            false
        }
        if (!finished) {
            try {
                process.destroy()
            } catch (_: Throwable) {
            }
        }
        outThread.join(2_000L)
        errThread.join(2_000L)
        val code = try {
            if (finished) process.exitValue() else null
        } catch (_: Throwable) {
            null
        }
        if (!finished || code != 0) {
            return "$name upload failed (code=$code, stderr=${err.toString().trim()})"
        }
        return null
    }

    private fun prepareEngine(): Map<String, Any?> {
        ensureShizukuAuthorized()?.let { return shellError(it) }
        // 1.0.0/1.0.1 shipped a single root-level System.map and profile.  The
        // profile-v2 engine only reads maps/<release>.map and profiles/<release>.txt;
        // drop the old root copies so they cannot be mistaken for the current build.
        val legacy = LEGACY_ENGINE_FILES.joinToString(" ") { "'$ENGINE_DIR/$it'" }
        runShell("rm -f $legacy", 15_000L)
        for (name in ENGINE_ASSETS.keys) {
            uploadAsset(name, ENGINE_ASSETS[name] == true)?.let {
                return shellError(it)
            }
        }
        val exec = ENGINE_ASSETS.filterValues { it }.keys.joinToString(" ") { "'$ENGINE_DIR/$it'" }
        val plain = ENGINE_ASSETS.filterValues { !it }.keys.joinToString(" ") { "'$ENGINE_DIR/$it'" }
        val chmod = runShell("chmod 755 $exec; chmod 644 $plain", 15_000L)
        if (chmod["success"] != true) {
            return mapOf(
                "success" to false,
                "error" to "chmod failed: ${chmod["error"] ?: chmod["stderr"]}",
            )
        }
        return mapOf("success" to true, "dir" to ENGINE_DIR, "files" to ENGINE_ASSETS.keys.toList())
    }
}
