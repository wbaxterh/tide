package com.hubersoftware.sudoku

import android.content.Context
import org.json.JSONObject

/**
 * A phone feature the core can call by name. The core's call "storage.get" runs method "get"
 * of the module registered as "storage". Anything Kotlin can do can be offered this way.
 */
fun interface TideModule {
    /**
     * Runs [method]. Call [reply] once, from any thread, with a JSON value: a String, Number,
     * Boolean, JSONObject, JSONArray or JSONObject.NULL. Throw to report a failure instead.
     */
    fun call(method: String, args: JSONObject, reply: (Any) -> Unit)
}

/** Small strings kept across launches, in the app's private SharedPreferences. */
class StorageModule(context: Context) : TideModule {
    private val store = context.getSharedPreferences("tide", Context.MODE_PRIVATE)

    override fun call(method: String, args: JSONObject, reply: (Any) -> Unit) {
        val key = args.getString("key")
        when (method) {
            "get" -> reply(store.getString(key, null) ?: JSONObject.NULL)
            "set" -> {
                store.edit().putString(key, args.getString("value")).apply()
                reply(JSONObject.NULL)
            }
            "remove" -> {
                store.edit().remove(key).apply()
                reply(JSONObject.NULL)
            }
            else -> throw IllegalArgumentException("storage has no method $method")
        }
    }
}
