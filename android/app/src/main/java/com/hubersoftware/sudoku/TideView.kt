package com.hubersoftware.sudoku

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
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
    val (container: Color, content: Color) = when (tone) {
        "accent" -> scheme.primary to scheme.onPrimary
        "danger" -> scheme.errorContainer to scheme.onErrorContainer
        "strong" -> scheme.secondaryContainer to scheme.onSecondaryContainer
        else -> scheme.surfaceVariant to scheme.onSurfaceVariant
    }
    Button(
        onClick = onTap,
        modifier = modifier.heightIn(min = 40.dp),
        shape = RoundedCornerShape(8.dp),
        contentPadding = PaddingValues(horizontal = 2.dp, vertical = 6.dp),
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
