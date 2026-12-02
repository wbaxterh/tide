package com.hubersoftware.sudoku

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

/** The renderer's copy of the screen. It changes only by applying patches from the core. */
class TideScreen {
    var root by mutableStateOf<TideNode?>(null)
        private set
    private var version = 0

    fun start() {
        val frame = JSONObject(String(TideCore.firstFrame(), Charsets.UTF_8))
        version = frame.getInt("version")
        root = parseNode(frame.getJSONObject("tree"))
    }

    fun send(path: List<Int>, event: String, text: String? = null, flag: Boolean? = null) {
        val request = JSONObject()
            .put("version", version)
            .put("path", JSONArray(path))
            .put("event", event)
        if (text != null) request.put("text", text)
        if (flag != null) request.put("flag", flag)

        val bytes = TideCore.handle(request.toString().toByteArray(Charsets.UTF_8))
        val reply = JSONObject(String(bytes, Charsets.UTF_8))
        version = reply.getInt("version")
        if (reply.has("error")) {
            Log.w("Tide", "event refused: ${reply.getString("error")}")
            return
        }
        val patches = reply.getJSONArray("patches")
        for (i in 0 until patches.length()) {
            apply(patches.getJSONArray(i))
        }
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
