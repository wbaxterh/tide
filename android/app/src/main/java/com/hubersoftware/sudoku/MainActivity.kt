package com.hubersoftware.sudoku

import android.content.Context
import android.content.pm.ApplicationInfo
import android.os.Handler
import android.os.Looper
import java.io.File
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.graphicsLayer
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp

// The same values as the Android skin in preview/tide-preview.css. Change both together.
private val Dark = darkColorScheme(
    primary = Color(0xFFA99BFF),
    onPrimary = Color(0xFF0B1026),
    background = Color(0xFF0B1026),
    surface = Color(0xFF0B1026),
    onSurface = Color(0xFFE6E0FF),
    surfaceVariant = Color(0xFF1B2040),
    onSurfaceVariant = Color(0xFFC9C6E8),
    error = Color(0xFFF2B8B5),
    errorContainer = Color(0xFF8C1D18),
    onErrorContainer = Color(0xFFF9DEDC),
)
private val DarkPalette = TidePalette(
    tint = Color(0xFF1E2247), mid = Color(0xFF343078), fill = Color(0xFF4E47B0),
    rule = Color(0xFFE6E0FF), hairline = Color(0xFF3A3F66),
)

private val Light = lightColorScheme(
    primary = Color(0xFF5B4BDB),
    onPrimary = Color(0xFFFFFFFF),
    background = Color(0xFFFEF7FF),
    surface = Color(0xFFFEF7FF),
    onSurface = Color(0xFF1D1B20),
    surfaceVariant = Color(0xFFEFEDF7),
    onSurfaceVariant = Color(0xFF49454F),
    error = Color(0xFFB3261E),
    errorContainer = Color(0xFFF9DEDC),
    onErrorContainer = Color(0xFF410E0B),
)
private val LightPalette = TidePalette(
    tint = Color(0xFFEDEAFB), mid = Color(0xFFD3CCFF), fill = Color(0xFFB4A7FF),
    rule = Color(0xFF1D1B20), hairline = Color(0xFFC9C5D6),
)

/**
 * The core is one per process, so everything that talks to it is too. An activity can be
 * destroyed and recreated at any time; the screen, its streams and the modules must not be.
 */
object TideHost {
    val app = AppModule()
    val permissions = PermissionModule()
    private var running: TideScreen? = null

    fun screen(context: Context): TideScreen = running ?: TideScreen(
        mapOf(
            "storage" to StorageModule(context.applicationContext),
            "http" to HttpModule(),
            "clock" to ClockModule(),
            "app" to app,
            "permission" to permissions,
        ),
    ).also {
        running = it
        it.start()
    }
}

@Composable
private fun PageSurface(depth: Int, content: @Composable () -> Unit) {
    val previous = remember { mutableIntStateOf(depth) }
    key(depth) {
        val offset = remember { Animatable((depth - previous.intValue).coerceIn(-1, 1).toFloat()) }
        LaunchedEffect(depth) {
            previous.intValue = depth
            offset.animateTo(0f, tween(200))
        }
        Surface(Modifier.fillMaxSize().graphicsLayer {
            translationX = size.width * 0.15f * offset.value
        }, content = content)
    }
}

class MainActivity : ComponentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        TideHost.permissions.attach(this)
        enableEdgeToEdge()
        reportLayout()
        val screen = TideHost.screen(this)
        setContent {
            val dark = isSystemInDarkTheme()
            val base = if (dark) Dark else Light
            val root = screen.root
            val mode = if (dark) "dark" else "light"
            val page = root?.takeIf { "inset" in it.props }
            val back = page?.props?.get("backKey") as? String
            val depth = (page?.props?.get("depth") as? Number)?.toInt() ?: if (back != null) 1 else 0
            BackHandler(enabled = back != null) {
                // Dispatch the current header button, including its normal update and effects.
                val current = screen.root
                if (current?.props?.get("backKey") == back &&
                    current?.children?.firstOrNull()?.children?.firstOrNull()?.key == back) {
                    screen.send(listOf(0, 0), "Tap")
                }
            }
            val inset = page?.number("inset")?.dp ?: 12.dp
            val scheme = if (page == null) base else {
                fun color(name: String) = Color(page.number(mode + name).toInt() or 0xFF000000.toInt())
                base.copy(
                    background = color("Background"), surface = color("Background"),
                    onBackground = color("Ink"), onSurface = color("Ink"), onSurfaceVariant = color("Muted"),
                )
            }
            MaterialTheme(colorScheme = scheme) {
                CompositionLocalProvider(LocalTidePalette provides if (dark) DarkPalette else LightPalette) {
                    PageSurface(depth) {
                        // Surface stretches its one child to the screen. The box lets the app's root keep its own height.
                        // A screen taller than the phone scrolls, as it does in the preview.
                        // Unless the app gave the scrolling to a list: then the screen is fixed.
                        if (screen.isFixed()) {
                            Box(Modifier.safeDrawingPadding().fillMaxSize().padding(inset)) {
                                TideView(screen, Modifier.fillMaxSize())
                            }
                        } else {
                            Box(Modifier.safeDrawingPadding().verticalScroll(rememberScrollState()).padding(inset)) {
                                TideView(screen)
                            }
                        }
                    }
                }
            }
        }
    }

    /**
     * `am start --ez tide.layout true` on a debug build writes where every node was laid out
     * to files/tide-layout.json once a second, for scripts/fidelity.py.
     */
    private fun reportLayout() {
        val debug = applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
        if (!debug || !intent.getBooleanExtra("tide.layout", false) || TideLayout.on) return
        TideLayout.on = true
        val out = File(applicationContext.filesDir, "tide-layout.json")
        val density = resources.displayMetrics.density
        val main = Handler(Looper.getMainLooper())
        main.postDelayed(object : Runnable {
            override fun run() {
                out.writeText(TideLayout.json(density))
                main.postDelayed(this, 1000)
            }
        }, 1000)
    }

    override fun onStart() {
        super.onStart()
        TideHost.app.moved(inFront = true)
    }

    override fun onStop() {
        super.onStop()
        TideHost.app.moved(inFront = false)
    }
}
