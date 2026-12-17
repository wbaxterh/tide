package com.hubersoftware.sudoku

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.LruCache
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.IOException
import java.util.concurrent.TimeUnit

private val pictures = object : LruCache<String, Bitmap>(16 * 1024 * 1024) {
    override fun sizeOf(key: String, value: Bitmap) = value.allocationByteCount
}
private val client = OkHttpClient.Builder().followRedirects(false)
    .callTimeout(15, TimeUnit.SECONDS).build()

private fun decode(bytes: ByteArray): Bitmap? {
    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
    if (bounds.outWidth !in 1..4096 || bounds.outHeight !in 1..4096 ||
        bounds.outWidth * bounds.outHeight > 4_194_304) return null
    return BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
}

@Composable
fun TideImage(node: TideNode, modifier: Modifier) {
    val src = node.text("url")
    val assets = LocalContext.current.assets
    val scope = rememberCoroutineScope()
    var bitmap by remember(src) { mutableStateOf(pictures.get(src)) }
    var failed by remember(src) { mutableStateOf(false) }
    DisposableEffect(src) {
        if (bitmap != null) return@DisposableEffect onDispose {}
        val call = src.toHttpUrlOrNull()?.takeIf { it.isHttps || it.host == "127.0.0.1" }
            ?.let { client.newCall(Request.Builder().url(it).build()) }
        val job = scope.launch {
            val result = withContext(Dispatchers.IO) {
                try {
                    if (src.matches(Regex("asset:[A-Za-z0-9_-]+\\.(png|jpg|jpeg)"))) {
                        assets.open("images/${src.drop(6)}").use { decode(it.readBytes()) }
                    } else call?.execute()?.use {
                        val source = it.body?.source() ?: return@use null
                        if (!it.isSuccessful || source.request(1_048_577)) null
                        else decode(source.readByteArray())
                    }
                } catch (_: IOException) { null }
            }
            if (result != null) pictures.put(src, result)
            bitmap = result
            failed = result == null
        }
        onDispose {
            job.cancel()
            call?.cancel()
        }
    }
    val status = node.text(if (failed) "fallback" else "placeholder")
    Box(modifier.fillMaxWidth().height(node.number("height").dp).clearAndSetSemantics {
        role = Role.Image
        contentDescription = node.text("label")
        if (bitmap == null) stateDescription = status
    }, contentAlignment = Alignment.Center) {
        val picture = bitmap
        if (picture == null) Text(status) else Image(
            picture.asImageBitmap(), null, Modifier.fillMaxSize(),
            contentScale = when (node.text("fit")) {
                "contain" -> ContentScale.Fit
                "fill" -> ContentScale.FillBounds
                else -> ContentScale.Crop
            }
        )
    }
}
