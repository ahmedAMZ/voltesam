package com.ahmad.voltekeeper

import android.content.Context
import android.util.Log
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Logs to logcat (tag VolteKeeper) and to a small rotating file in device-protected storage. */
object Klog {
    private const val TAG = "VolteKeeper"
    private const val MAX_BYTES = 100_000L
    private var file: File? = null
    private val fmt = SimpleDateFormat("MM-dd HH:mm:ss", Locale.US)

    fun init(ctx: Context) {
        try {
            val dir = ctx.createDeviceProtectedStorageContext().filesDir
            dir.mkdirs()
            file = File(dir, "keeper.log")
        } catch (t: Throwable) {
            Log.w(TAG, "log file unavailable: $t")
        }
    }

    @Synchronized
    fun i(msg: String) {
        Log.i(TAG, msg)
        val f = file ?: return
        try {
            if (f.length() > MAX_BYTES) {
                val old = File(f.parentFile, "keeper.log.1")
                old.delete()
                f.renameTo(old)
            }
            f.appendText(fmt.format(Date()) + " " + msg + "\n")
        } catch (t: Throwable) {
            // logging must never break the engine
        }
    }

    fun statusFile(ctx: Context): File =
        File(ctx.createDeviceProtectedStorageContext().filesDir, "status.txt")
}
