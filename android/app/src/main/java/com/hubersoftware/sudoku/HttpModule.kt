package com.hubersoftware.sudoku

import android.os.Handler
import android.os.Looper
import android.util.Base64
import okhttp3.Call
import okhttp3.Callback
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import org.json.JSONObject
import java.io.IOException
import java.io.InterruptedIOException
import java.util.concurrent.TimeUnit

/** A one-result stream. TideScreen drops queued events for closed stream IDs. */
class HttpModule : TideModule {
    private val client by lazy {
        OkHttpClient.Builder().followRedirects(false).retryOnConnectionFailure(false)
            .connectTimeout(0, TimeUnit.MILLISECONDS).readTimeout(0, TimeUnit.MILLISECONDS)
            .writeTimeout(0, TimeUnit.MILLISECONDS).build()
    }

    override fun call(method: String, args: JSONObject, reply: (Any) -> Unit) =
        throw IllegalArgumentException("Use http.request as a subscription")

    override fun listen(method: String, args: JSONObject, emit: (Any) -> Unit): () -> Unit {
        fun failure(reason: String) = JSONObject().put("error", reason)
        val call = try {
            require(method == "request")
            val url = args.getString("url").toHttpUrl()
            require(url.isHttps || url.host == "127.0.0.1")
            val request = Request.Builder().url(url)
            val headers = args.getJSONObject("headers")
            for (name in headers.keys()) request.header(name, headers.getString(name))
            val verb = args.getString("method")
            require(verb in listOf("GET", "POST", "PUT", "PATCH", "DELETE"))
            val body = when {
                !args.isNull("body") -> Base64.decode(args.getString("body"), Base64.DEFAULT).toRequestBody()
                verb in listOf("POST", "PUT", "PATCH") -> ByteArray(0).toRequestBody()
                else -> null
            }
            client.newCall(request.method(verb, body).build()).also {
                it.timeout().timeout(args.getLong("timeout").coerceIn(1L, 120000L), TimeUnit.MILLISECONDS)
            }
        } catch (_: Exception) {
            // Register the stream before delivering even a local validation failure.
            Handler(Looper.getMainLooper()).post { emit(failure("Invalid request")) }
            return {}
        }
        call.enqueue(object : Callback {
            override fun onFailure(call: Call, e: IOException) {
                emit(failure(if (e is InterruptedIOException) "Timeout" else "Network error"))
            }

            override fun onResponse(call: Call, response: Response) {
                val result = try {
                    response.use {
                        val status = JSONObject().put("status", it.code)
                        if (!it.isSuccessful) return@use status
                        val source = it.body!!.source()
                        if (source.request(1048577L)) failure("Response too large")
                        else status.put("body", Base64.encodeToString(source.readByteArray(), Base64.NO_WRAP))
                    }
                } catch (e: IOException) {
                    failure(if (e is InterruptedIOException) "Timeout" else "Network error")
                }
                emit(result)
            }
        })
        return { call.cancel() }
    }
}
