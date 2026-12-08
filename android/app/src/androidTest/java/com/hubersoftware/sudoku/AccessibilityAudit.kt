package com.hubersoftware.sudoku

import android.accessibilityservice.AccessibilityServiceInfo
import android.util.Log
import android.view.accessibility.AccessibilityNodeInfo
import androidx.test.ext.junit.rules.ActivityScenarioRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.UiScrollable
import androidx.test.uiautomator.UiSelector
import androidx.test.uiautomator.Until
import com.google.android.apps.common.testing.accessibility.framework.AccessibilityCheckPreset
import com.google.android.apps.common.testing.accessibility.framework.AccessibilityCheckResult.AccessibilityCheckResultType
import com.google.android.apps.common.testing.accessibility.framework.AccessibilityHierarchyCheckResult
import com.google.android.apps.common.testing.accessibility.framework.Parameters
import com.google.android.apps.common.testing.accessibility.framework.checks.TouchTargetSizeCheck
import com.google.android.apps.common.testing.accessibility.framework.uielement.AccessibilityHierarchyAndroid
import com.google.android.apps.common.testing.accessibility.framework.utils.contrast.BitmapImage
import java.util.Locale
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Runs Google's Accessibility Test Framework over the screen (spec I-09). The checks read the
 * same tree of nodes TalkBack reads, taken from the system and not from the app's own views,
 * plus a screenshot for contrast. scripts/android-audit.sh runs this and prints what it found.
 */
@RunWith(AndroidJUnit4::class)
class AccessibilityAudit {
    @get:Rule
    val activity = ActivityScenarioRule(MainActivity::class.java)

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val device = UiDevice.getInstance(instrumentation)

    /**
     * The one exemption. The board and the digit pad are nine across, and nine targets of 48 dp
     * do not fit across a phone. They must still be 24 dp each way, the floor WCAG 2.2 sets.
     */
    private fun nineAcross(result: AccessibilityHierarchyCheckResult): Boolean {
        val element = result.element ?: return false
        val key = element.resourceName ?: return false
        val density = instrumentation.targetContext.resources.displayMetrics.density
        val bounds = element.boundsInScreen
        return result.sourceCheckClass == TouchTargetSizeCheck::class.java &&
            Regex("(cell|digit)-\\d+").matches(key) &&
            bounds.width / density >= 24 && bounds.height / density >= 24
    }

    /** The app's window as the system hands it to a screen reader. */
    private fun window(): AccessibilityNodeInfo {
        val automation = instrumentation.uiAutomation
        // Ask for every window, then take the app's. The system needs a moment after launch
        // before it hands one over, and a system dialog may be the active window instead.
        automation.serviceInfo = automation.serviceInfo.apply {
            flags = flags or AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS
        }
        val ours = instrumentation.targetContext.packageName
        fun find() = automation.windows.mapNotNull { it.root }.firstOrNull { it.packageName == ours }
        return generateSequence { find() ?: run { Thread.sleep(500); null } }.take(40).firstOrNull()
            ?: error("no window of $ours to audit; on screen: " + automation.windows.map { it.root?.packageName ?: it.title })
    }

    /** The node a screen reader sees for this key. */
    private fun node(key: String, from: AccessibilityNodeInfo = window()): AccessibilityNodeInfo? {
        if (from.viewIdResourceName == key) return from
        for (i in 0 until from.childCount) {
            from.getChild(i)?.let { child -> node(key, child)?.let { return it } }
        }
        return null
    }

    /** What a screen reader says for this key. Compose puts a button's label on a child node. */
    private fun says(key: String): String? {
        val found = node(key) ?: return null
        return (sequenceOf(found) + (0 until found.childCount).asSequence().mapNotNull { found.getChild(it) })
            .firstNotNullOfOrNull { it.contentDescription?.toString() }
    }

    /** The names of the actions TalkBack's menu would offer on this node. */
    private fun actions(key: String) =
        node(key)!!.actionList.filter { it.label != null && it.id >= 0x01020000 }.map { it.label.toString() }

    /** Audits what is on screen now. Returns how many findings are left after the exemption. */
    private fun audit(what: String): Int {
        val automation = instrumentation.uiAutomation
        val root = window()
        val hierarchy = AccessibilityHierarchyAndroid.newBuilder(root, instrumentation.targetContext).build()
        val parameters = Parameters()
        automation.takeScreenshot()?.let { parameters.putScreenCapture(BitmapImage(it)) }
        val checks = AccessibilityCheckPreset.getAccessibilityHierarchyChecksForPreset(AccessibilityCheckPreset.LATEST)
        val (exempt, found) = checks
            .flatMap { it.runCheckOnHierarchy(hierarchy, null, parameters) }
            .filter { it.type == AccessibilityCheckResultType.ERROR || it.type == AccessibilityCheckResultType.WARNING }
            .partition(::nineAcross)
        val nodes = hierarchy.activeWindow.allViews.size
        Log.w("TideAudit", "$what: ${checks.size} checks over $nodes nodes, ${found.size} findings, " +
            "${exempt.size} touch targets exempt as nine across")
        for (result in found) {
            val element = result.element
            val where = element?.let { "${it.resourceName} ${it.boundsInScreen.toShortString()}" }
            val check = result.sourceCheckClass.simpleName
            Log.w("TideAudit", "  ${result.type} $check: ${result.getMessage(Locale.ENGLISH)} [$where]")
        }
        return found.size
    }

    private fun tap(key: String) {
        // On a short screen the number pad starts below the fold, so scroll to a node first.
        if (!device.hasObject(By.res(key))) {
            UiScrollable(UiSelector().scrollable(true)).scrollIntoView(UiSelector().resourceId(key))
        }
        val node = device.wait(Until.findObject(By.res(key)), 5000)
        assertNotNull("no node on screen has the key $key", node)
        node.click()
        device.waitForIdle()
    }

    @Test
    fun theGamePassesTheAccessibilityChecks() {
        assertNotNull("the board should be on screen", device.wait(Until.findObject(By.res("board")), 20000))
        // Compose reports a selected button as checked.
        assertTrue("the level in play is the selected one", device.findObject(By.res("level-Easy")).isChecked)
        assertTrue("no other level is", !device.findObject(By.res("level-Hard")).isChecked)
        assertTrue("with nothing to undo, Undo is disabled", !device.findObject(By.res("undo")).isEnabled)
        var findings = audit("first screen")

        // Every state a square can be in: selected, clashing, the player's own digit, notes.
        tap("cell-0")
        tap("digit-2") // row 1 already holds a 2, so this clashes
        tap("cell-2")
        tap("digit-5")
        tap("cell-4")
        tap("notes")
        tap("digit-3")
        tap("digit-8")
        tap("cell-0")
        assertTrue("a tapped square is selected", device.findObject(By.res("cell-0")).isChecked)
        assertTrue("and only that one", !device.findObject(By.res("cell-2")).isChecked)
        assertTrue("after a move, Undo is enabled", device.findObject(By.res("undo")).isEnabled)
        findings += audit("a game in play")

        // A square the player filled can be erased from the actions menu, without a trip to
        // the Erase button. A given offers no such action.
        assertTrue("a filled square offers Erase: ${actions("cell-2")}", actions("cell-2") == listOf("Erase"))
        assertTrue("a given offers nothing: ${actions("cell-1")}", actions("cell-1").isEmpty())
        val filled = node("cell-2")!!
        assertTrue(filled.performAction(filled.actionList.first { it.label?.toString() == "Erase" }.id))
        val said = generateSequence { says("cell-2").also { Thread.sleep(250) } }.take(20).first { it != "Row 1, column 3, 5" }
        assertTrue("the action erased the square, which now says: $said", said == "Row 1, column 3, empty")
        assertTrue("and then has nothing left to erase", actions("cell-2").isEmpty())
        Log.w("TideAudit", "a custom action: Erase on a filled square emptied it")

        try {
            device.executeShellCommand("cmd uimode night yes")
            Thread.sleep(3000) // the activity is recreated on a theme change
            findings += audit("a game in play, dark")
        } finally {
            device.executeShellCommand("cmd uimode night no")
        }
        assertTrue("$findings accessibility findings, see logcat tag TideAudit", findings == 0)
    }
}
