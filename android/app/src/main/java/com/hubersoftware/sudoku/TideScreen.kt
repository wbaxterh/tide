package com.hubersoftware.sudoku

import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.json.JSONArray
import org.json.JSONObject

/** One node of the screen, held in Compose state so a patch redraws only what changed. */
class TideNode(val kind: String, val key: String?) {
    val props = mutableStateMapOf<String, Any>()
    val events = mutableStateListOf<String>()
    val children = mutableStateListOf<TideNode>()

    fun text(name: String): String = props[name] as? String ?: ""
    fun number(name: String): Double = props[name] as? Double ?: 0.0
    fun flag(name: String): Boolean = props[name] as? Boolean ?: false
}

/**
 * The renderer's copy of the screen. It changes only by applying patches from the core.
 * Use it from the main thread: the core is single threaded.
 */
class TideScreen(private val modules: Map<String, TideModule> = emptyMap()) {
    var root by mutableStateOf<TideNode?>(null)
        private set
    private var version = 0
    private val main = Handler(Looper.getMainLooper())
    private val streams = mutableMapOf<Int, () -> Unit>()

    fun start() {
        val frame = JSONObject(String(TideCore.firstFrame(), Charsets.UTF_8))
        version = frame.getInt("version")
        root = parseNode(frame.getJSONObject("tree"))
        runCalls(frame)
    }

    fun send(path: List<Int>, event: String, text: String? = null, flag: Boolean? = null) {
        val request = JSONObject()
            .put("version", version)
            .put("path", JSONArray(path))
            .put("event", event)
        if (text != null) request.put("text", text)
        if (flag != null) request.put("flag", flag)
        exchange(request)
    }

    private fun exchange(request: JSONObject) {
        val bytes = TideCore.handle(request.toString().toByteArray(Charsets.UTF_8))
        val reply = JSONObject(String(bytes, Charsets.UTF_8))
        version = reply.getInt("version")
        if (reply.has("error")) {
            Log.w("Tide", "refused: ${reply.getString("error")}")
        } else {
            val patches = reply.getJSONArray("patches")
            for (i in 0 until patches.length()) {
                apply(patches.getJSONArray(i))
            }
        }
        runCalls(reply)
    }

    /** Runs the calls the core asked for and sends each answer back as a message. */
    private fun runCalls(message: JSONObject) {
        message.optJSONArray("listen")?.let { opened ->
            for (i in 0 until opened.length()) {
                val stream = opened.getJSONObject(i)
                val id = stream.getInt("id")
                val name = stream.getString("name")
                try {
                    val module = modules[name.substringBefore('.')] ?: error("no module for $name")
                    streams[id] = module.listen(name.substringAfter('.'), stream.getJSONObject("args")) { value ->
                        onMain { if (id in streams) exchange(JSONObject().put("signal", id).put("value", value)) }
                    }
                } catch (failure: Exception) {
                    Log.w("Tide", "$name would not start", failure)
                }
            }
        }
        message.optJSONArray("unlisten")?.let { closed ->
            for (i in 0 until closed.length()) streams.remove(closed.getInt(i))?.invoke()
        }
        val calls = message.optJSONArray("calls") ?: return
        for (i in 0 until calls.length()) {
            val call = calls.getJSONObject(i)
            val id = call.getInt("id")
            val name = call.getString("name")
            val wantsReply = call.getBoolean("reply")
            var answered = false
            fun answer(result: JSONObject) {
                if (!wantsReply || answered) return
                answered = true
                onMain { exchange(result) }
            }
            try {
                val module = modules[name.substringBefore('.')] ?: error("no module for $name")
                module.call(name.substringAfter('.'), call.getJSONObject("args")) { value ->
                    answer(JSONObject().put("result", id).put("ok", value))
                }
            } catch (failure: Exception) {
                Log.w("Tide", "$name failed", failure)
                answer(JSONObject().put("result", id).put("error", failure.message ?: failure.toString()))
            }
        }
    }

    private fun onMain(work: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) work() else main.post(work)
    }

    private fun apply(patch: JSONArray) {
        val body = patch.getJSONObject(1)
        val path = body.getJSONArray("path").let { array -> List(array.length()) { array.getInt(it) } }
        when (patch.getString(0)) {
            "Replace" -> {
                val element = parseNode(body.getJSONObject("element"))
                if (path.isEmpty()) {
                    root = element
                } else {
                    nodeAt(path.dropLast(1)).children[path.last()] = element
                }
            }
            "SetProp" -> nodeAt(path).props[body.getString("name")] = propValue(body.getJSONArray("value"))
            "RemoveProp" -> nodeAt(path).props.remove(body.getString("name"))
            "SetEvents" -> nodeAt(path).events.let { events ->
                events.clear()
                events.addAll(strings(body.getJSONArray("events")))
            }
            "Insert" -> nodeAt(path).children.add(body.getInt("index"), parseNode(body.getJSONObject("element")))
            "Remove" -> nodeAt(path).children.removeAt(body.getInt("index"))
            "Reorder" -> {
                val children = nodeAt(path).children
                val order = body.getJSONArray("order")
                val retained = List(order.length()) { children[order.getInt(it)] }
                children.clear()
                children.addAll(retained)
            }
        }
    }

    private fun nodeAt(path: List<Int>): TideNode {
        var node = root ?: error("no screen")
        for (index in path) node = node.children[index]
        return node
    }

    private fun parseNode(json: JSONObject): TideNode {
        val node = TideNode(json.getString("kind"), if (json.has("key")) json.getString("key") else null)
        val props = json.getJSONObject("props")
        for (name in props.keys()) node.props[name] = propValue(props.getJSONArray(name))
        node.events.addAll(strings(json.getJSONArray("events")))
        val children = json.getJSONArray("children")
        for (i in 0 until children.length()) node.children.add(parseNode(children.getJSONObject(i)))
        return node
    }

    private fun propValue(value: JSONArray): Any = when (value.getString(0)) {
        "Str" -> value.getString(1)
        "Num" -> value.getDouble(1)
        else -> value.getBoolean(1)
    }

    private fun strings(array: JSONArray): List<String> = List(array.length()) { array.getString(it) }
}
