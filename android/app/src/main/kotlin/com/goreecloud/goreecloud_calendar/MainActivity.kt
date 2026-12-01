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
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.goreecloud.calendar/export")
            .setMethodCallHandler { call, result ->
                if (call.method != "saveIcs") { result.notImplemented(); return@setMethodCallHandler }
                val bytes = call.arguments as? ByteArray
                if (bytes == null || bytes.isEmpty() || bytes.size > 1024 * 1024) {
                    result.error("INVALID", "Invalid calendar resource", null); return@setMethodCallHandler
                }
                if (pending != null) { result.error("BUSY", "Export already active", null); return@setMethodCallHandler }
                pending = result
                payload = bytes
                try {
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "text/calendar"
                        putExtra(Intent.EXTRA_TITLE, "calendar-event.ics")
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
        super.onDestroy()
    }
}
