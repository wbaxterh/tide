package com.hubersoftware.sudoku

/** The MoonBit core, loaded as a native library. UTF-8 JSON in both directions. */
object TideCore {
    init {
        System.loadLibrary("tide")
    }

    @JvmStatic
    external fun firstFrame(): ByteArray

    @JvmStatic
    external fun handle(request: ByteArray): ByteArray
}
