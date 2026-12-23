package com.hubersoftware.sudoku

import android.Manifest.permission.*
import android.content.Context
import android.content.pm.PackageManager
import androidx.activity.ComponentActivity
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import org.json.JSONObject

/** Keep the reply across recreation, but never retain the destroyed activity. */
class PermissionModule : TideModule {
    private lateinit var context: Context
    private var launcher: ActivityResultLauncher<Array<String>>? = null
    private var pending: (() -> Unit)? = null

    fun attach(activity: ComponentActivity) {
        context = activity.applicationContext
        val current = activity.registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
            val finish = pending
            pending = null
            finish?.invoke()
        }
        launcher = current
        activity.lifecycle.addObserver(object : DefaultLifecycleObserver {
            override fun onDestroy(owner: LifecycleOwner) {
                if (launcher === current) launcher = null
            }
        })
    }

    override fun call(method: String, args: JSONObject, reply: (Any) -> Unit) {
        require(method == "check" || method == "request")
        val flags = when (args.getString("name")) {
            "camera" -> arrayOf(CAMERA)
            "microphone" -> arrayOf(RECORD_AUDIO)
            "contacts" -> arrayOf(READ_CONTACTS)
            "location" -> arrayOf(ACCESS_FINE_LOCATION, ACCESS_COARSE_LOCATION)
            else -> return reply("unavailable")
        }
        val declared = context.packageManager.getPackageInfo(context.packageName,
            PackageManager.GET_PERMISSIONS).requestedPermissions.orEmpty()
        if (!flags.all { it in declared }) return reply("unavailable")
        fun granted(flag: String) = context.checkSelfPermission(flag) == PackageManager.PERMISSION_GRANTED
        fun status() = when {
            granted(flags.first()) -> "granted"
            flags.any(::granted) -> "limited"
            else -> "denied"
        }
        val state = status()
        if (method == "check" || state != "denied") return reply(state)
        if (pending != null) return reply("busy")
        val current = launcher ?: return reply("unavailable")
        pending = { reply(status()) }
        try {
            current.launch(flags)
        } catch (error: RuntimeException) {
            pending = null
            throw error
        }
    }
}
