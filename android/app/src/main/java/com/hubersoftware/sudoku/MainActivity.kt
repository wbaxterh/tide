package com.hubersoftware.sudoku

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

class MainActivity : ComponentActivity() {
    private lateinit var screen: TideScreen
    private val app = AppModule()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        screen = TideScreen(
            mapOf(
                "storage" to StorageModule(applicationContext),
                "clock" to ClockModule(),
                "app" to app,
            ),
        )
        screen.start()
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
        app.moved(inFront = true)
    }

    override fun onStop() {
        super.onStop()
        app.moved(inFront = false)
    }
}
