package com.goreecloud.goreecloud_calendar

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private var payload: ByteArray? = null
    private val requestCode = 4176
    private val importCode = 4177
    private var pendingImport: MethodChannel.Result? = null
    private var importLimit = 256 * 1024
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.goreecloud.calendar/export")
            .setMethodCallHandler { call, result ->
                if (call.method == "openIcs" || call.method == "openSnapshot") {
                    if (pending != null || pendingImport != null) { result.error("BUSY", "Picker already active", null); return@setMethodCallHandler }
                    importLimit = if (call.method == "openSnapshot") 4 * 1024 * 1024 + 53 else 256 * 1024
                    pendingImport = result
                    try {
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply { addCategory(Intent.CATEGORY_OPENABLE); type = "*/*" }
                        startActivityForResult(intent, importCode)
                    } catch (_: Exception) { pendingImport = null; result.error("PICKER", "Unable to open calendar file", null) }
                    return@setMethodCallHandler
                }
                if (call.method != "saveIcs" && call.method != "saveSnapshot") { result.notImplemented(); return@setMethodCallHandler }
                val snapshot = call.method == "saveSnapshot"
                val limit = if (snapshot) 4 * 1024 * 1024 + 53 else 1024 * 1024
                val bytes = call.arguments as? ByteArray
                if (bytes == null || bytes.isEmpty() || bytes.size > limit) {
                    result.error("INVALID", "Invalid calendar resource", null); return@setMethodCallHandler
                }
                if (pending != null || pendingImport != null) { result.error("BUSY", "Export already active", null); return@setMethodCallHandler }
                pending = result
                payload = bytes
                try {
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = if (snapshot) "application/octet-stream" else "text/calendar"
                        putExtra(Intent.EXTRA_TITLE, if (snapshot) "calendar-schedule.gcalsnap" else "calendar-event.ics")
                    }
                    startActivityForResult(intent, requestCode)
                } catch (_: Exception) {
                    pending = null; payload = null
                    result.error("PICKER", "Unable to open save dialog", null)
                }
            }
    }
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == importCode) {
            val callback = pendingImport ?: return
            val limit = importLimit
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) { pendingImport = null; callback.success(null); return }
            Thread {
                val bytes = try {
                    contentResolver.openInputStream(uri)?.use { input ->
                        val out = java.io.ByteArrayOutputStream()
                        val buffer = ByteArray(8192)
                        while (true) {
                            val n = input.read(buffer)
                            if (n < 0) break
                            if (out.size() + n > limit) throw java.io.IOException("Too large")
                            out.write(buffer, 0, n)
                        }
                        out.toByteArray()
                    }
                } catch (_: Exception) { null }
                runOnUiThread {
                    if (pendingImport === callback) {
                        pendingImport = null
                        if (bytes != null) callback.success(bytes) else callback.error("READ", "Unable to read bounded calendar file", null)
                    }
                }
            }.start()
            return
        }
        if (requestCode != this.requestCode) return
        val callback = pending ?: return
        val bytes = payload
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || bytes == null) {
            pending = null; payload = null; callback.success(false); return
        }
        payload = null
        Thread {
            val ok = try {
                contentResolver.openOutputStream(uri, "wt")?.use { it.write(bytes) } != null
            } catch (_: Exception) { false }
            bytes.fill(0)
            runOnUiThread {
                if (pending === callback) {
                    pending = null
                    if (ok) callback.success(true) else callback.error("WRITE", "Unable to save calendar resource", null)
                }
            }
        }.start()
    }
    override fun onDestroy() {
        payload?.fill(0); payload = null
        pending?.error("CANCELLED", "Export interrupted", null); pending = null
        pendingImport?.error("CANCELLED", "Import interrupted", null); pendingImport = null
        super.onDestroy()
    }
}
