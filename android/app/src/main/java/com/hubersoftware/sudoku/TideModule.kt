package com.hubersoftware.sudoku

import android.content.Context
import android.os.Handler
import android.os.Looper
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

    /**
     * Starts a stream. Call [emit] with a JSON value for every event, from any thread, until
     * the returned function is called to stop it.
     */
    fun listen(method: String, args: JSONObject, emit: (Any) -> Unit): () -> Unit =
        throw IllegalArgumentException("$method is not a stream")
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

/** Timers. `clock.every {"ms": 1000}` emits once per interval until stopped. */
class ClockModule : TideModule {
    private val main = Handler(Looper.getMainLooper())

    override fun call(method: String, args: JSONObject, reply: (Any) -> Unit) {
        when (method) {
            "after" -> main.postDelayed({ reply(JSONObject.NULL) }, args.getLong("ms"))
            else -> throw IllegalArgumentException("clock has no method $method")
        }
    }

    override fun listen(method: String, args: JSONObject, emit: (Any) -> Unit): () -> Unit {
        require(method == "every") { "clock has no stream $method" }
        val interval = args.getLong("ms").coerceAtLeast(1)
        val tick = object : Runnable {
            override fun run() {
                emit(JSONObject.NULL)
                main.postDelayed(this, interval)
            }
        }
        main.postDelayed(tick, interval)
        return { main.removeCallbacks(tick) }
    }
}

/** The app's place on screen. `app.state` emits "active" or "background" on every change. */
class AppModule : TideModule {
    private val listeners = mutableSetOf<(Any) -> Unit>()

    private var started = 0

    /** Every activity calls this from onStart and onStop. Counting keeps a recreation quiet. */
    fun moved(inFront: Boolean) {
        val before = started > 0
        started = (started + if (inFront) 1 else -1).coerceAtLeast(0)
        val now = started > 0
        if (now != before) listeners.toList().forEach { it(if (now) "active" else "background") }
    }

    override fun call(method: String, args: JSONObject, reply: (Any) -> Unit) {
        throw IllegalArgumentException("app has no method $method")
    }

    override fun listen(method: String, args: JSONObject, emit: (Any) -> Unit): () -> Unit {
        require(method == "state") { "app has no stream $method" }
        listeners.add(emit)
        return { listeners.remove(emit) }
    }
}
