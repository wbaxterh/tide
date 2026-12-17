package com.hubersoftware.sudoku

import android.util.Log
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.uiautomator.By
import androidx.test.uiautomator.Direction
import androidx.test.uiautomator.Until
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The audit of the gallery, examples/gallery: every component in every state, so a component
 * Sudoku does not use is audited too (spec I-09). It needs the gallery's core in the app:
 * scripts/android-build.sh debug gallery, then scripts/android-audit.sh gallery.
 */
@RunWith(AndroidJUnit4::class)
class GalleryAudit : Audit() {
    /** The gallery is taller than the phone. Audits the top of it, then the bottom. */
    private fun auditAll(what: String): Int {
        val page = device.findObject(By.scrollable(true))
        page?.scroll(Direction.UP, 1f)
        device.waitForIdle()
        var findings = audit("$what, top")
        page?.scroll(Direction.DOWN, 1f)
        device.waitForIdle()
        // C-12: the system gets a real fraction only when the total is known.
        val range = requireNotNull(node("download")?.rangeInfo)
        assertTrue("40% complete", range.min == 0f && range.max == 1f && range.current == 0.4f)
        assertTrue("spinner has no fraction", requireNotNull(node("connecting")).rangeInfo == null)
        findings += audit("$what, bottom")
        page?.scroll(Direction.UP, 1f)
        device.waitForIdle()
        return findings
    }

    @Test
    fun everyComponentPassesTheAccessibilityChecks() {
        assertNotNull("the gallery should be on screen", device.wait(Until.findObject(By.res("title")), 20000))
        assertTrue("the title is a heading", node("title")!!.isHeading)
        assertTrue("with nothing counted, Clear is disabled", !device.findObject(By.res("clear")).isEnabled)
        var findings = auditAll("gallery at rest")

        // Every control in its other state: counted, the second choice, a name typed, Wi-Fi on.
        tap("count")
        tap("pick-Two")
        tap("name")
        device.findObject(By.res("name")).text = "Wes"
        device.pressBack() // puts the keyboard away
        device.waitForIdle()
        tap("wifi")
        tap("count")
        assertTrue("two taps were counted", device.wait(Until.hasObject(By.res("taps").text("Tapped 2 times")), 5000))
        findings += auditAll("gallery in use")

        // The count can be cleared from the actions menu, without a trip to the Clear button.
        assertTrue("Count offers its action: ${actions("count")}", actions("count") == listOf("Clear the count"))
        val count = node("count")!!
        assertTrue(count.performAction(count.actionList.first { it.label?.toString() == "Clear the count" }.id))
        assertTrue("the action cleared the count", device.wait(Until.hasObject(By.res("taps").text("Tapped 0 times")), 5000))
        Log.w("TideAudit", "a custom action: Clear the count on Count set it to 0")

        try {
            device.executeShellCommand("cmd uimode night yes")
            Thread.sleep(3000) // the activity is recreated on a theme change
            findings += auditAll("gallery in use, dark")
        } finally {
            device.executeShellCommand("cmd uimode night no")
        }
        assertTrue("$findings accessibility findings, see logcat tag TideAudit", findings == 0)
    }
}
