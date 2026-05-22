package com.kaesnap_print_service.escpos

import java.io.ByteArrayOutputStream

/**
 * ESC/POS Command Builder for Thermal Printers
 * Supports standard receipt printer commands
 */
object EscPosHelper {

    // ── ESC/POS Constants ────────────────────────────────────────────────
    private const val ESC: Byte = 0x1B
    private const val GS: Byte  = 0x1D
    private const val FS: Byte  = 0x1C
    private const val DLE: Byte = 0x10
    private const val EOT: Byte = 0x04
    private const val LF: Byte  = 0x0A
    private const val FF: Byte  = 0x0C
    private const val CR: Byte  = 0x0D

    /** Initialize printer */
    fun initialize(): ByteArray = byteArrayOf(ESC, 0x40)

    /** Line feed */
    fun lineFeed(lines: Int = 1): ByteArray = ByteArray(lines) { LF }

    /** Cut paper - full cut */
    fun cutPaper(partial: Boolean = false): ByteArray =
        byteArrayOf(GS, 0x56, if (partial) 0x01 else 0x00)

    /** Set print density (0-8, default 8 = max) */
    fun setPrintDensity(density: Int): ByteArray {
        val d = density.coerceIn(0, 8)
        return byteArrayOf(GS, 0x7C, d.toByte())
    }

    /** Set character size */
    fun setCharSize(width: Int = 0, height: Int = 0): ByteArray {
        val size = ((width and 0x07) shl 4 or (height and 0x07)).toByte()
        return byteArrayOf(ESC, 0x21, size)
    }

    /** Bold on/off */
    fun setBold(on: Boolean): ByteArray = byteArrayOf(ESC, 0x45, if (on) 0x01 else 0x00)

    /** Align: 0=left, 1=center, 2=right */
    fun setAlign(align: Int): ByteArray = byteArrayOf(ESC, 0x61, align.toByte())

    /** Set line spacing */
    fun setLineSpacing(dots: Int = 30): ByteArray = byteArrayOf(ESC, 0x33, dots.toByte())

    /**
     * Build ESC/POS Raster Bit Image command (GS v 0)
     * monoPixels: true = black dot, false = white
     */
    fun buildRasterImage(
        monoPixels: BooleanArray,
        width: Int,
        height: Int,
        printDensity: Int = 8
    ): ByteArray {
        val bos = ByteArrayOutputStream()

        // Initialize
        bos.write(initialize())

        // Set print density
        bos.write(setPrintDensity(printDensity))

        // GS v 0 header
        // xL, xH = (width_bytes * 8) / 8 = width_bytes
        val widthBytes = (width + 7) / 8
        val xL = (widthBytes and 0xFF).toByte()
        val xH = ((widthBytes shr 8) and 0xFF).toByte()
        val yL = (height and 0xFF).toByte()
        val yH = ((height shr 8) and 0xFF).toByte()

        // GS v 0 m xL xH yL yH d1...dk
        bos.write(byteArrayOf(GS, 0x76, 0x30, 0x00, xL, xH, yL, yH))

        // Image data: pack 8 pixels into 1 byte, MSB first
        for (y in 0 until height) {
            for (byteX in 0 until widthBytes) {
                var byte = 0
                for (bit in 0 until 8) {
                    val x = byteX * 8 + bit
                    if (x < width) {
                        val idx = y * width + x
                        if (idx < monoPixels.size && monoPixels[idx]) {
                            byte = byte or (0x80 shr bit)
                        }
                    }
                }
                bos.write(byte)
            }
        }

        // Feed and cut
        bos.write(lineFeed(3))

        return bos.toByteArray()
    }

    /**
     * Build a test print page
     */
    fun buildTestPage(): ByteArray {
        val bos = ByteArrayOutputStream()

        bos.write(initialize())
        bos.write(setAlign(1)) // Center

        // Header
        bos.write(setBold(true))
        bos.write(setCharSize(1, 1))
        bos.write("THERMAL PRINT SERVICE\n".toByteArray())
        bos.write(setCharSize(0, 0))
        bos.write("====================\n".toByteArray())
        bos.write(setBold(false))

        bos.write(setAlign(0)) // Left
        bos.write("Test Page\n".toByteArray())
        bos.write("Date: ${java.util.Date()}\n".toByteArray())
        bos.write("Status: OK\n".toByteArray())
        bos.write("====================\n".toByteArray())
        bos.write("Photobooth Print Service\n".toByteArray())
        bos.write("Version 1.0.0\n".toByteArray())
        bos.write("====================\n".toByteArray())

        bos.write(lineFeed(3))
        bos.write(cutPaper())

        return bos.toByteArray()
    }

    /**
     * Build ESC/POS image using column format (alternative method)
     * Used by some older printers
     */
    fun buildColumnImage(monoPixels: BooleanArray, width: Int, height: Int): ByteArray {
        val bos = ByteArrayOutputStream()
        bos.write(initialize())

        // Set line spacing to 24 dots
        bos.write(byteArrayOf(ESC, 0x33, 24))

        val heightBytes = (height + 23) / 24

        for (yByte in 0 until heightBytes) {
            // ESC * m nL nH data...
            bos.write(byteArrayOf(ESC, 0x2A, 0x21))
            bos.write((width and 0xFF).toByte().toInt())
            bos.write(((width shr 8) and 0xFF).toByte().toInt())

            for (x in 0 until width) {
                for (slice in 0 until 3) {
                    var byte = 0
                    for (bit in 0 until 8) {
                        val y = yByte * 24 + slice * 8 + bit
                        if (y < height) {
                            val idx = y * width + x
                            if (idx < monoPixels.size && monoPixels[idx]) {
                                byte = byte or (0x80 shr bit)
                            }
                        }
                    }
                    bos.write(byte)
                }
            }
            bos.write(LF.toInt())
        }

        bos.write(byteArrayOf(ESC, 0x32)) // Default line spacing
        return bos.toByteArray()
    }

    /** Request printer status via DLE EOT */
    fun requestStatus(): ByteArray = byteArrayOf(DLE, EOT, 0x01)
}