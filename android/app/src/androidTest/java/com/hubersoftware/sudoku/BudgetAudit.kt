package com.hubersoftware.sudoku

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.uiautomator.By
import androidx.test.uiautomator.Until
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/** C-21: the native field exposes errors and keeps the last accepted value. */
@RunWith(AndroidJUnit4::class)
class BudgetAudit : Audit() {
    private fun edit(value: String) {
        tap("limit")
        device.findObject(By.res("limit")).text = value
        assertTrue("limit should show $value", device.wait(Until.hasObject(By.res("limit").text(value)), 5000))
        device.waitForIdle()
        device.pressBack()
        device.waitForIdle()
    }

    @Test
    fun validateCorrectAndReset() {
        assertTrue(device.wait(Until.hasObject(By.res("title").text("Monthly budget")), 20000))
        assertTrue(node("title")!!.isHeading)
        var findings = audit("Ocean")
        tap("history")
        assertTrue(device.wait(Until.hasObject(By.text("No saves yet")), 5000))
        findings += audit("Empty history")
        tap("back")
        edit("0")
        tap("save")
        assertTrue("the form should show the validation error", device.wait(
            Until.hasObject(By.text("Enter a whole number from 1 to 999999.")), 5000))
        device.waitForIdle()
        assertEquals("Enter a whole number from 1 to 999999.", node("limit")!!.error?.toString())
        assertEquals("$450", node("total")!!.text.toString())
        findings += audit("Ocean with error")
        edit("650")
        tap("plum")
        tap("save")
        assertTrue(device.wait(Until.hasObject(By.res("total").text("$650")), 5000))
        edit("90")
        tap("reset")
        assertTrue(device.wait(Until.hasObject(By.text("Keep editing")), 5000))
        device.pressBack()
        assertTrue(device.wait(Until.hasObject(By.res("limit").text("90")), 5000))
        tap("reset")
        device.wait(Until.findObject(By.text("Discard")), 5000).click()
        assertTrue(device.wait(Until.hasObject(By.res("limit").text("650")), 5000))
        tap("history")
        assertTrue(device.wait(Until.hasObject(By.res("save-0:value").text("$650")), 5000))
        findings += audit("Saved history")
        tap("detail-0")
        assertTrue(device.wait(Until.hasObject(By.res("saved-limit").text("$650")), 5000))
        findings += audit("Saved detail")
        device.pressBack()
        assertTrue(device.wait(Until.hasObject(By.res("title").text("Recent saves")), 5000))
        tap("back")
        assertTrue(device.wait(Until.hasObject(By.res("limit").text("650")), 5000))
        try {
            device.executeShellCommand("cmd uimode night yes")
            Thread.sleep(3000)
            assertTrue(device.wait(Until.hasObject(By.res("title")), 10000))
            tap("plum")
            device.waitForIdle()
            findings += audit("Plum dark")
        } finally {
            device.executeShellCommand("cmd uimode night no")
        }
        assertEquals(0, findings)
    }
}
