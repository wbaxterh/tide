package com.hubersoftware.sudoku

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** Draws a Tide screen with Material 3 controls. */
@Composable
fun TideView(screen: TideScreen, modifier: Modifier = Modifier) {
    screen.root?.let { Render(it, emptyList(), screen, modifier) }
}

@Composable
private fun Render(node: TideNode, path: List<Int>, screen: TideScreen, modifier: Modifier = Modifier) {
    when (node.kind) {
        "Column" -> Column(modifier, verticalArrangement = Arrangement.spacedBy(node.number("spacing").dp)) {
            node.children.forEachIndexed { index, child ->
                Render(child, path + index, screen, Modifier.fillMaxWidth())
            }
        }

        "Row" -> Row(
            modifier,
            horizontalArrangement = Arrangement.spacedBy(node.number("spacing").dp.coerceAtLeast(2.dp)),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            node.children.forEachIndexed { index, child ->
                Render(child, path + index, screen, Modifier.weight(1f))
            }
        }

        "List" -> Column(modifier.verticalScroll(rememberScrollState())) {
            node.children.forEachIndexed { index, child ->
                Render(child, path + index, screen, Modifier.fillMaxWidth())
            }
        }

        "Grid" -> {
            val columns = node.number("columns").toInt().coerceAtLeast(1)
            val gap = node.number("spacing").dp
            val cell = if (node.flag("square")) Modifier.aspectRatio(1f) else Modifier
            Column(modifier, verticalArrangement = Arrangement.spacedBy(gap)) {
                for (first in 0 until node.children.size step columns) {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(gap)) {
                        for (offset in 0 until columns) {
                            val index = first + offset
                            if (index < node.children.size) {
                                Render(node.children[index], path + index, screen, Modifier.weight(1f).then(cell))
                            } else {
                                Spacer(Modifier.weight(1f))
                            }
                        }
                    }
                }
            }
        }

        "Text" -> {
            val tone = node.text("tone")
            Text(
                node.text("text"),
                modifier,
                color = when (tone) {
                    "muted" -> MaterialTheme.colorScheme.onSurfaceVariant
                    "accent" -> MaterialTheme.colorScheme.primary
                    "danger" -> MaterialTheme.colorScheme.error
                    else -> MaterialTheme.colorScheme.onSurface
                },
                style = if (tone == "strong") MaterialTheme.typography.headlineMedium else MaterialTheme.typography.bodyLarge,
                fontWeight = if (tone == "strong") FontWeight.Bold else FontWeight.Normal,
            )
        }

        "Button" -> TideButton(node, modifier) { screen.send(path, "Tap") }

        "TextField" -> OutlinedTextField(
            value = node.text("value"),
            onValueChange = { screen.send(path, "Input", text = it) },
            modifier = modifier,
            placeholder = { Text(node.text("placeholder")) },
            singleLine = true,
        )

        "Toggle" -> Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
            Text(node.text("text"), maxLines = 1, softWrap = false, fontSize = 12.sp)
            Switch(
                checked = node.flag("on"),
                onCheckedChange = { screen.send(path, "Switch", flag = it) },
                modifier = Modifier.semantics { contentDescription = node.text("text") },
            )
        }

        // No image loader yet: show the accessibility label so nothing is silently missing.
        "Image" -> Text(node.text("label"), modifier)

        "Spacer" -> Spacer(modifier.size(8.dp))
    }
}

@Composable
private fun TideButton(node: TideNode, modifier: Modifier, onTap: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    val tone = node.text("tone")
    val shade = node.text("shade")
    val (container: Color, content: Color) = when {
        tone == "accent" -> scheme.primary to scheme.onPrimary
        tone == "danger" -> scheme.errorContainer to scheme.onErrorContainer
        shade == "fill" -> scheme.tertiaryContainer to scheme.onTertiaryContainer
        shade == "tint" -> scheme.secondaryContainer to scheme.onSecondaryContainer
        else -> scheme.surfaceVariant to scheme.onSurface
    }
    Button(
        onClick = onTap,
        modifier = modifier.heightIn(min = 40.dp),
        shape = RoundedCornerShape(8.dp),
        contentPadding = PaddingValues(horizontal = 2.dp, vertical = 2.dp),
        colors = ButtonDefaults.buttonColors(containerColor = container, contentColor = content),
    ) {
        Text(
            node.text("text"),
            maxLines = 1,
            softWrap = false,
            fontSize = if (tone == "muted") 9.sp else 15.sp,
            fontWeight = if (tone == "strong") FontWeight.Bold else FontWeight.Normal,
        )
    }
}
