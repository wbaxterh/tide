package com.hubersoftware.sudoku

import androidx.compose.foundation.background
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.foundation.border
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.LocalMinimumInteractiveComponentSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.key
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.error
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.roundToInt

/** The colors a Material scheme has no slot for: three strengths of shade and two weights of line. */
data class TidePalette(val tint: Color, val mid: Color, val fill: Color, val rule: Color, val hairline: Color)

val LocalTidePalette = staticCompositionLocalOf {
    TidePalette(Color(0xFFEDEAFB), Color(0xFFD3CCFF), Color(0xFFB4A7FF), Color(0xFF1D1B20), Color(0xFFC9C5D6))
}

/** The width of one cell of the nearest square grid, so its buttons can size their text to it. */
private val LocalCell = compositionLocalOf { Dp.Unspecified }

private data class CardTokens(val surface: Color, val border: Color, val radius: Dp)
private val LocalCard = compositionLocalOf<CardTokens?> { null }
private val LocalInset = compositionLocalOf { 16.dp }
private val LocalTypeScale = compositionLocalOf { 1f }

@Composable
private fun ThemedColumn(node: TideNode, content: @Composable () -> Unit) {
    if ("lightAccent" !in node.props) {
        content()
        return
    }
    val mode = if (isSystemInDarkTheme()) "dark" else "light"
    fun color(name: String) = Color(node.number(mode + name).toInt() or 0xFF000000.toInt())
    val card = CardTokens(color("Card"), color("Border"), node.number("radius").dp)
    val scheme = MaterialTheme.colorScheme.copy(primary = color("Accent"), onPrimary = color("OnAccent"))
    MaterialTheme(colorScheme = scheme) {
        CompositionLocalProvider(
            LocalCard provides card,
            LocalInset provides if ("inset" in node.props) node.number("inset").dp else LocalInset.current,
            LocalTypeScale provides if ("typeScale" in node.props) node.number("typeScale").toFloat() else LocalTypeScale.current,
            content = content,
        )
    }
}

/**
 * Where every node was laid out, in pixels, by its path from the root. Off unless a debug
 * build is asked for it: scripts/fidelity.py reads it to measure the browser preview.
 */
object TideLayout {
    var on = false
    private val boxes = HashMap<String, FloatArray>()

    fun put(path: List<Int>, x: Float, y: Float, w: Float, h: Float) {
        boxes[path.joinToString("/")] = floatArrayOf(x, y, w, h)
    }

    fun json(density: Float): String = boxes.entries.joinToString(",", "{", "}") { (path, box) ->
        "\"$path\":[${box.joinToString(",") { (it / density).toString() }}]"
    }
}

/**
 * A screen reader says a node's `label` when it has one, and its text otherwise. It is told
 * apart from that when a button is the selected one of several.
 */
private fun Modifier.spoken(node: TideNode, onAct: (String) -> Unit = {}): Modifier {
    val words = node.text("label")
    val chosen = node.flag("selected")
    // Named actions go in TalkBack's actions menu.
    val actions = node.text("actions").split("\n").filter { it.isNotEmpty() }
    if (words.isEmpty() && !chosen && actions.isEmpty()) return this
    return semantics {
        if (words.isNotEmpty()) contentDescription = words
        if (chosen) selected = true
        if (actions.isNotEmpty()) {
            customActions = actions.map { name -> CustomAccessibilityAction(name) { onAct(name); true } }
        }
    }
}

/**
 * The text of a node that has a spoken label is for the eye only. The text of a disabled
 * control says it is disabled too, so a contrast check knows the dimming is meant.
 */
private fun Modifier.silentIfSpoken(node: TideNode): Modifier = when {
    node.text("label").isNotEmpty() -> clearAndSetSemantics { }
    node.flag("disabled") -> semantics { disabled() }
    else -> this
}

/**
 * Lays children out in equal columns. Every edge is the exact position rounded to a pixel, so
 * a width that does not divide evenly spreads its spare pixels and never adds up down the grid.
 */
@Composable
private fun TideGrid(columns: Int, gap: Dp, square: Boolean, content: @Composable () -> Unit) {
    Layout(content) { measurables, constraints ->
        val space = gap.roundToPx()
        val width = constraints.maxWidth
        val unit = (width + space).toFloat() / columns
        val edge = { index: Int -> (index * unit).roundToInt() }
        val rows = (measurables.size + columns - 1) / columns
        val placeables = measurables.mapIndexed { index, measurable ->
            val column = index % columns
            val wide = edge(column + 1) - edge(column) - space
            if (square) {
                val row = index / columns
                measurable.measure(Constraints.fixed(wide, edge(row + 1) - edge(row) - space))
            } else {
                measurable.measure(Constraints.fixedWidth(wide))
            }
        }
        val tops = IntArray(rows + 1)
        for (row in 0 until rows) {
            val tall = if (square) {
                edge(row + 1) - edge(row) - space
            } else {
                (0 until columns).maxOf { placeables.getOrNull(row * columns + it)?.height ?: 0 }
            }
            tops[row + 1] = tops[row] + tall + space
        }
        layout(width, (tops[rows] - space).coerceAtLeast(0)) {
            placeables.forEachIndexed { index, placeable ->
                placeable.place(edge(index % columns), tops[index / columns])
            }
        }
    }
}

/** Whether this node is a list that asks to be the part of the screen that scrolls. */
fun TideNode.fillsScreen(): Boolean = kind == "List" && flag("fill")

/** Whether the screen stays fixed because a child of its root column is such a list. */
fun TideScreen.isFixed(): Boolean = root?.let { it.kind == "Column" && it.children.any { child -> child.fillsScreen() } } == true

/**
 * Draws a Tide screen with Material 3 controls. A node's key is its resource id, so a test
 * or an audit can find on the phone the node it knows from the core.
 */
@OptIn(ExperimentalComposeUiApi::class)
@Composable
fun TideView(screen: TideScreen, modifier: Modifier = Modifier) {
    screen.root?.let { Render(it, emptyList(), screen, modifier.semantics { testTagsAsResourceId = true }) }
}

@Composable
private fun Render(
    node: TideNode,
    path: List<Int>,
    screen: TideScreen,
    modifier: Modifier = Modifier,
    ruled: Boolean = false,
) {
    val placed = if (!TideLayout.on) modifier else modifier.onGloballyPositioned {
        // Position and size, not visible bounds: a node scrolled off screen is still laid out.
        val at = it.positionInRoot()
        TideLayout.put(path, at.x, at.y, it.size.width.toFloat(), it.size.height.toFloat())
    }
    Draw(node, path, screen, node.key?.let { placed.testTag(it) } ?: placed, ruled)
}

@Composable
private fun Draw(node: TideNode, path: List<Int>, screen: TideScreen, modifier: Modifier, ruled: Boolean) {
    when (node.kind) {
        "Column" -> if (node.flag("dialog")) {
            AlertDialog(
                onDismissRequest = { screen.send(path + 0, "Tap") },
                title = { Text(node.text("text")) },
                text = { Text(node.text("detail")) },
                dismissButton = { Render(node.children[0], path + 0, screen) },
                confirmButton = { Render(node.children[1], path + 1, screen) },
            )
        } else ThemedColumn(node) {
            val frame = if (node.flag("card")) {
                val tokens = LocalCard.current
                val shape = RoundedCornerShape(tokens?.radius ?: 16.dp)
                val surface = tokens?.surface ?: MaterialTheme.colorScheme.surface
                val accent = MaterialTheme.colorScheme.primary
                val summary = node.flag("summary")
                modifier.background(if (summary) androidx.compose.ui.graphics.lerp(surface, accent, 0.08f) else surface, shape)
                    .border(1.dp, if (summary) accent else tokens?.border ?: LocalTidePalette.current.hairline, shape)
                    .padding(LocalInset.current)
            } else modifier
            Column(frame, verticalArrangement = Arrangement.spacedBy(node.number("spacing").dp)) {
                node.children.forEachIndexed { index, child ->
                    val fills = path.isEmpty() && child.fillsScreen()
                    key(child) {
                        Render(child, path + index, screen, if (fills) Modifier.fillMaxWidth().weight(1f) else Modifier.fillMaxWidth())
                    }
                }
            }
        }

        "Row" -> Row(
            modifier,
            horizontalArrangement = Arrangement.spacedBy(node.number("spacing").dp.coerceAtLeast(2.dp)),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            node.children.forEachIndexed { index, child ->
                key(child) { Render(child, path + index, screen, Modifier.weight(1f)) }
            }
        }

        // A list scrolls only when it fills: then the screen is fixed and has a height to give it.
        // Otherwise it is as tall as its children and the screen scrolls, so it must not scroll too.
        "List" -> Column(if (path.size == 1 && node.fillsScreen()) modifier.verticalScroll(rememberScrollState()) else modifier) {
            node.children.forEachIndexed { index, child ->
                key(child) { Render(child, path + index, screen, Modifier.fillMaxWidth()) }
            }
        }

        "Grid" -> {
            val columns = node.number("columns").toInt().coerceAtLeast(1)
            val gap = node.number("spacing").dp
            val square = node.flag("square")
            val lines = node.flag("ruled")
            val palette = LocalTidePalette.current
            // A ruled grid shows its background through its gaps. Nested in another, it draws the lighter line.
            val frame = when {
                lines && ruled -> modifier.background(palette.hairline)
                lines -> modifier.background(palette.rule).padding(gap)
                else -> modifier
            }
            BoxWithConstraints(frame) {
                val cell = if (square) (maxWidth - gap * (columns - 1)) / columns else LocalCell.current
                // Material pads a control out to a 48 dp touch target. In a square grid the cell is the size.
                val touch = if (square) 0.dp else LocalMinimumInteractiveComponentSize.current
                CompositionLocalProvider(LocalCell provides cell, LocalMinimumInteractiveComponentSize provides touch) {
                    TideGrid(columns, gap, square) {
                        node.children.forEachIndexed { index, child ->
                            key(child) { Render(child, path + index, screen, Modifier, lines) }
                        }
                    }
                }
            }
        }

        "Text" -> {
            val tone = node.text("tone")
            val typography = MaterialTheme.typography
            val style = when (node.text("style")) {
                "title" -> typography.headlineMedium.copy(fontWeight = FontWeight.Bold)
                "section" -> typography.titleMedium.copy(fontWeight = FontWeight.SemiBold)
                "caption" -> typography.bodySmall
                "metric" -> typography.headlineLarge.copy(fontWeight = FontWeight.Bold)
                else -> if (tone == "strong") typography.headlineMedium.copy(fontWeight = FontWeight.Bold) else typography.bodyLarge
            }
            val scale = when (node.text("style")) {
                "title", "metric", "section" -> LocalTypeScale.current
                else -> 1f
            }
            val frame = if (node.flag("badge")) modifier.wrapContentWidth(Alignment.Start)
                .background(MaterialTheme.colorScheme.primary, RoundedCornerShape(50))
                .padding(horizontal = 10.dp, vertical = 4.dp) else modifier
            Text(
                node.text("text"),
                (if (node.flag("heading")) frame.semantics { heading() } else frame).spoken(node),
                color = if (node.flag("badge")) MaterialTheme.colorScheme.onPrimary else when (tone) {
                    "muted" -> MaterialTheme.colorScheme.onSurfaceVariant
                    "accent" -> MaterialTheme.colorScheme.primary
                    "danger" -> MaterialTheme.colorScheme.error
                    "success" -> if (MaterialTheme.colorScheme.surface.luminance() < 0.5f) Color(0xFF77EDAC) else Color(0xFF00663D)
                    else -> MaterialTheme.colorScheme.onSurface
                },
                style = if (scale == 1f) style else style.copy(
                    fontSize = style.fontSize * scale, lineHeight = style.lineHeight * scale,
                ),
                textAlign = when (node.text("align")) {
                    "center" -> TextAlign.Center
                    "end" -> TextAlign.End
                    else -> TextAlign.Start
                },
            )
        }

        "Button" ->
            if (ruled) TideCell(node, modifier, { screen.send(path, "Act", text = it) }) { screen.send(path, "Tap") }
            else TideButton(node, modifier, { screen.send(path, "Act", text = it) }) { screen.send(path, "Tap") }

        "TextField" -> {
            val name = node.text("text")
            val words = node.text("label")
            val problem = node.text("error")
            val feedback = problem.ifEmpty { node.text("help") }
            // Spoken words replace what a screen reader says for the text they ride on.
            val said = if (words.isEmpty()) Modifier else Modifier.semantics { contentDescription = words }
            OutlinedTextField(
                value = node.text("value"),
                onValueChange = { screen.send(path, "Input", text = it) },
                modifier = if (problem.isEmpty()) modifier else modifier.semantics { error(problem) },
                enabled = !node.flag("disabled"),
                isError = problem.isNotEmpty(),
                supportingText = if (feedback.isEmpty()) null else ({ Text(feedback) }),
                shape = LocalCard.current?.let { RoundedCornerShape(it.radius) } ?: OutlinedTextFieldDefaults.shape,
                // The label is the field's name: it stays, and is said, once something is typed.
                label = if (name.isEmpty()) null else ({ Text(name, said) }),
                // With no label, the words name the field the way a hint does: they are said for
                // the empty field, and never in place of what has been typed, as a description
                // of the field would be.
                placeholder = { Text(node.text("placeholder"), if (name.isEmpty()) said else Modifier, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                singleLine = true,
                // A field that is off keeps a name that can be read. Material dims it past reading.
                colors = OutlinedTextFieldDefaults.colors(disabledLabelColor = MaterialTheme.colorScheme.onSurfaceVariant),
            )
        }

        "Toggle" -> Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
            // The switch says the label, so the text above it is for the eye only.
            Text(node.text("text"), Modifier.clearAndSetSemantics { }, maxLines = 1, softWrap = false, fontSize = 12.sp)
            Switch(
                checked = node.flag("on"),
                onCheckedChange = { screen.send(path, "Switch", flag = it) },
                modifier = Modifier.semantics { contentDescription = node.text("label").ifEmpty { node.text("text") } },
                enabled = !node.flag("disabled"),
            )
        }

        "Progress" -> {
            val percent = if ("percent" in node.props) node.number("percent").toInt() else null
            val label = node.text("text")
            // UIAutomator reads the unmerged tree. Put the name and range on
            // the same node so it is also the only stop for TalkBack.
            val frame = modifier.fillMaxWidth().clearAndSetSemantics {
                text = AnnotatedString(label)
                progressBarRangeInfo = if (percent == null) ProgressBarRangeInfo.Indeterminate
                    else ProgressBarRangeInfo(percent / 100f, 0f..1f)
            }
            if (percent == null) {
                Row(frame, horizontalArrangement = Arrangement.spacedBy(10.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
                    Text(label)
                }
            } else {
                Column(frame, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(label, Modifier.weight(1f))
                        Text("$percent%")
                    }
                    LinearProgressIndicator(progress = { percent / 100f },
                        modifier = Modifier.fillMaxWidth())
                }
            }
        }
        "Image" -> if (node.text("url").isEmpty()) Text(node.text("label"), modifier)
                   else TideImage(node, modifier)

        "Spacer" -> Spacer(modifier.size(8.dp))
    }
}

@Composable
private fun TideButton(node: TideNode, modifier: Modifier, onAct: (String) -> Unit, onTap: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    val tone = node.text("tone")
    val shade = node.text("shade")
    val variant = node.text("variant")
    val (container: Color, content: Color) = when {
        variant == "outline" || variant == "ghost" -> Color.Transparent to scheme.primary
        tone == "accent" -> scheme.primary to scheme.onPrimary
        tone == "success" -> Color(0xFF00663D) to Color.White
        tone == "danger" -> scheme.errorContainer to scheme.onErrorContainer
        shade == "fill" -> LocalTidePalette.current.fill to scheme.onSurface
        shade == "mid" -> LocalTidePalette.current.mid to scheme.onSurface
        shade == "tint" -> LocalTidePalette.current.tint to scheme.onSurface
        else -> scheme.surfaceVariant to scheme.onSurface
    }
    // Inside a square grid a button fills its cell and sizes its text to it.
    val cell = LocalCell.current
    val inGrid = cell != Dp.Unspecified
    val size = if (inGrid) with(LocalDensity.current) { (cell * 0.5f).toSp() } else 15.sp
    Button(
        onClick = onTap,
        modifier = (if (inGrid) modifier else modifier.heightIn(min = 40.dp)).spoken(node, onAct),
        enabled = !node.flag("disabled"),
        shape = RoundedCornerShape(LocalCard.current?.radius ?: 8.dp),
        border = if (variant == "outline") BorderStroke(1.dp,
            if (node.flag("disabled")) scheme.outlineVariant else scheme.primary) else null,
        contentPadding = PaddingValues(if (inGrid) 0.dp else 2.dp),
        colors = ButtonDefaults.buttonColors(
            containerColor = container,
            contentColor = if (tone == "muted") scheme.onSurfaceVariant.copy(alpha = 0.45f) else content,
        ),
    ) {
        Text(
            node.text("text"),
            Modifier.silentIfSpoken(node),
            // At a large system font a label wraps before it is cut off. In a grid the text is sized to the cell.
            maxLines = if (inGrid) 1 else 2,
            softWrap = !inGrid,
            textAlign = TextAlign.Center,
            fontSize = size,
            fontWeight = if (tone == "strong" || tone == "success") FontWeight.Bold else FontWeight.Normal,
        )
    }
}

/** A button inside a ruled grid: a flat cell. Tone colors the text, shade the background. */
@Composable
private fun TideCell(node: TideNode, modifier: Modifier, onAct: (String) -> Unit, onTap: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    val palette = LocalTidePalette.current
    val tone = node.text("tone")
    val cell = LocalCell.current
    val background = when {
        tone == "success" -> Color(0xFF00663D)
        node.text("shade") == "fill" -> palette.fill
        tone == "danger" -> scheme.errorContainer
        node.text("shade") == "mid" -> palette.mid
        node.text("shade") == "tint" -> palette.tint
        else -> scheme.surface
    }
    val notes = tone == "muted"
    val size = with(LocalDensity.current) {
        (if (cell == Dp.Unspecified) 16.dp else cell * (if (notes) 0.25f else 0.5f)).toSp()
    }
    val off = node.flag("disabled")
    Box(
        modifier.background(background).clickable(enabled = !off, role = Role.Button, onClick = onTap).spoken(node, onAct),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            node.text("text"),
            Modifier.silentIfSpoken(node).alpha(if (off) 0.38f else 1f),
            color = when (tone) {
                "danger" -> scheme.error
                "success" -> Color.White
                "accent" -> scheme.primary
                "muted" -> scheme.onSurfaceVariant
                else -> scheme.onSurface
            },
            fontSize = size,
            lineHeight = size * (if (notes) 1.2f else 1f),
            fontFamily = if (notes) FontFamily.Monospace else null,
            fontWeight = if (tone == "strong" || tone == "success") FontWeight.Bold else if (notes) FontWeight.Medium else FontWeight.Normal,
            softWrap = false,
        )
    }
}
