package com.hubersoftware.sudoku

import android.util.Log
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.uiautomator.By
import androidx.test.uiautomator.Until
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The audit of Sudoku, over three states of a game. scripts/android-audit.sh runs this and
 * prints what it found.
 */
@RunWith(AndroidJUnit4::class)
class AccessibilityAudit : Audit() {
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
        assertTrue("a rejected digit adds no undo step", !device.findObject(By.res("undo")).isEnabled)
        tap("cell-2")
        tap("digit-5")
        tap("cell-4")
        tap("notes")
        tap("digit-3")
        tap("digit-8")
        tap("cell-0")
        assertTrue("rejected 2 was never placed", says("cell-0") == "Row 1, column 1, empty")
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
