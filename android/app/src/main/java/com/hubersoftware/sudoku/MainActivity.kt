package com.hubersoftware.sudoku

import android.content.Context
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp

private val Dark = darkColorScheme(
    primary = Color(0xFFA99BFF),
    onPrimary = Color(0xFF0B1026),
    secondaryContainer = Color(0xFF2A2760),
    onSecondaryContainer = Color(0xFFE6E0FF),
    tertiaryContainer = Color(0xFF453F99),
    onTertiaryContainer = Color(0xFFFFFFFF),
    background = Color(0xFF0B1026),
    surface = Color(0xFF0B1026),
    surfaceVariant = Color(0xFF1B2040),
    onSurfaceVariant = Color(0xFFC9C6E8),
)

private val Light = lightColorScheme(
    primary = Color(0xFF5B4BDB),
    secondaryContainer = Color(0xFFE0DBFF),
    onSecondaryContainer = Color(0xFF1A1446),
    tertiaryContainer = Color(0xFFBDB2FF),
    onTertiaryContainer = Color(0xFF1A1446),
    surfaceVariant = Color(0xFFEFEDF7),
)

/**
 * The core is one per process, so everything that talks to it is too. An activity can be
 * destroyed and recreated at any time; the screen, its streams and the modules must not be.
 */
object TideHost {
    val app = AppModule()
    private var running: TideScreen? = null

    fun screen(context: Context): TideScreen = running ?: TideScreen(
        mapOf(
            "storage" to StorageModule(context.applicationContext),
            "clock" to ClockModule(),
            "app" to app,
        ),
    ).also {
        running = it
        it.start()
    }
}

class MainActivity : ComponentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val screen = TideHost.screen(this)
        setContent {
            MaterialTheme(colorScheme = if (isSystemInDarkTheme()) Dark else Light) {
                Surface(Modifier.fillMaxSize()) {
                    TideView(screen, Modifier.safeDrawingPadding().padding(12.dp))
                }
            }
        }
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
