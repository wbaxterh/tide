package com.hubersoftware.sudoku

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.uiautomator.By
import androidx.test.uiautomator.Until
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/** P-05: use a fresh reports-server.py and adb reverse for each run. */
@RunWith(AndroidJUnit4::class)
class ReportsAudit : Audit() {
    private fun checkState(key: String, text: String): Int {
        assertTrue("Expected $key: $text", device.wait(Until.hasObject(By.res(key).text(text)), 20000))
        device.waitForIdle()
        return audit(key)
    }

    @Test
    fun retryAndRefresh() {
        var findings = checkState("error", "HTTP 503")
        tap("retry")
        findings += checkState("empty", "No reports today")
        tap("refresh")
        findings += checkState("Newport", "1 to 2 ft")
        tap("refresh")
        findings += checkState("loading", "Loading…")
        tap("cancel")
        assertTrue(device.wait(Until.hasObject(By.res("load")), 5000))
        device.waitForIdle()
        findings += audit("cancelled")
        assertEquals(0, findings)
    }
}
