package com.hubersoftware.sudoku

import android.accessibilityservice.AccessibilityServiceInfo
import android.util.Log
import android.view.accessibility.AccessibilityNodeInfo
import androidx.test.ext.junit.rules.ActivityScenarioRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.Direction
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
import org.junit.Rule
import org.junit.runner.RunWith

/**
 * What both audits share: Google's Accessibility Test Framework run over the screen (spec
 * I-09). The checks read the same tree of nodes TalkBack reads, taken from the system and not
 * from the app's own views, plus a screenshot for contrast.
 */
@RunWith(AndroidJUnit4::class)
abstract class Audit {
    @get:Rule
    val activity = ActivityScenarioRule(MainActivity::class.java)

    protected val instrumentation = InstrumentationRegistry.getInstrumentation()
    protected val device = UiDevice.getInstance(instrumentation)

    /**
     * The one exemption. The board and the digit pad are nine across, and nine targets of 48 dp
     * do not fit across a phone. They must still be 24 dp each way, the floor WCAG 2.2 sets.
     */
    protected fun nineAcross(result: AccessibilityHierarchyCheckResult): Boolean {
        val element = result.element ?: return false
        val key = element.resourceName ?: return false
        val density = instrumentation.targetContext.resources.displayMetrics.density
        val bounds = element.boundsInScreen
        return result.sourceCheckClass == TouchTargetSizeCheck::class.java &&
            Regex("(cell|digit)-\\d+").matches(key) &&
            bounds.width / density >= 24 && bounds.height / density >= 24
    }

    /** The app's window as the system hands it to a screen reader. */
    protected fun window(): AccessibilityNodeInfo {
        val automation = instrumentation.uiAutomation
        // Ask for every window, then take the app's. The system needs a moment after launch
        // before it hands one over, and a system dialog may be the active window instead.
        val needed = AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS or
            AccessibilityServiceInfo.FLAG_REPORT_VIEW_IDS
        // Reset the service's cached accessibility tree before each snapshot.
        // Otherwise Compose edits can leave the previous error or action in it.
        automation.serviceInfo = automation.serviceInfo.apply { flags = flags or needed }
        val ours = instrumentation.targetContext.packageName
        fun find() = automation.windows.mapNotNull { it.root }.firstOrNull { it.packageName == ours }
        repeat(40) {
            find()?.let { return it }
            Thread.sleep(500)
        }
        error("no window of $ours to audit; on screen: " + automation.windows.map { it.root?.packageName ?: it.title })
    }

    /** The node a screen reader sees for this key. */
    protected fun node(key: String, from: AccessibilityNodeInfo = window()): AccessibilityNodeInfo? {
        if (from.viewIdResourceName == key) return from
        for (i in 0 until from.childCount) {
            from.getChild(i)?.let { child -> node(key, child)?.let { return it } }
        }
        return null
    }

    /** What a screen reader says for this key. Compose puts a button's label on a child node. */
    protected fun says(key: String): String? {
        val found = node(key) ?: return null
        return (sequenceOf(found) + (0 until found.childCount).asSequence().mapNotNull { found.getChild(it) })
            .firstNotNullOfOrNull { it.contentDescription?.toString() }
    }

    /** The names of the actions TalkBack's menu would offer on this node. */
    protected fun actions(key: String) =
        node(key)!!.actionList.filter { it.label != null && it.id >= 0x01020000 }.map { it.label.toString() }

    /** Audits what is on screen now. Returns how many findings are left after the exemption. */
    protected fun audit(what: String): Int {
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
            val where = if (element == null) null else "${element.resourceName} ${element.boundsInScreen.toShortString()}"
            val check = result.sourceCheckClass.simpleName
            Log.w("TideAudit", "  ${result.type} $check: ${result.getMessage(Locale.ENGLISH)} [$where]")
        }
        return found.size
    }

    protected fun tap(key: String) {
        // A page transition can briefly expose neither the key nor a scroll container.
        // Use the same By selector throughout and reacquire the page after each move.
        val target = By.res(key)
        if (!device.wait(Until.hasObject(target), 1500)) {
            for (direction in listOf(Direction.UP, Direction.DOWN)) {
                for (step in 0 until 8) {
                    if (device.hasObject(target)) break
                    val page = device.findObject(By.scrollable(true)) ?: break
                    val more = page.scroll(direction, 0.65f)
                    device.waitForIdle()
                    if (!more) break
                }
            }
        }
        val node = device.wait(Until.findObject(target), 5000)
        assertNotNull("no node on screen has the key $key in ${device.currentPackageName}", node)
        node.click()
        device.waitForIdle()
    }
}
