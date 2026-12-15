package com.localcricket.app.broadcast

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.text.TextPaint
import android.text.TextUtils

/**
 * The "Sky Sports" (Broadcast Blue) score bar: a slim glossy strip with navy team boxes, mid-blue match info,
 * and a light centre showing the two batters. Colours come from the same settings as the other
 * looks (background = navy, accent = mid blue). Only drawing lives here.
 */
internal object BlueStripOverlay {

    private const val LIGHT_TOP = 0xFFFFFFFF.toInt()
    private const val LIGHT_BOTTOM = 0xFFDCE2EA.toInt()
    private const val DARK_TEXT = 0xFF14213D.toInt()
    private const val MUTED_DARK = 0xFF6B7788.toInt()

    private fun paint(size: Float, color: Int, bold: Boolean) = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        textSize = size
        this.color = color
        typeface = if (bold) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
        GhostText.style(this)
    }

    /** Draws one line of text, shrinking a little to fit [maxWidth]. Returns the width drawn. */
    private fun text(
        canvas: Canvas, s: String, x: Float, baseline: Float, size: Float, color: Int,
        bold: Boolean = false, align: Paint.Align = Paint.Align.LEFT, maxWidth: Float = 0f
    ): Float {
        if (s.isEmpty()) return 0f
        val p = paint(size, color, bold)
        var shown = s
        if (maxWidth > 0f) {
            val minSize = size * 0.6f
            while (p.measureText(shown) > maxWidth && p.textSize > minSize) p.textSize -= 1f
            shown = TextUtils.ellipsize(shown, p, maxWidth, TextUtils.TruncateAt.END).toString()
        }
        val width = p.measureText(shown)
        val left = when (align) {
            Paint.Align.LEFT -> x
            Paint.Align.RIGHT -> x - width
            Paint.Align.CENTER -> x - width / 2f
        }
        canvas.drawText(shown, left, baseline, p)
        return width
    }

    private fun mix(a: Int, b: Int, t: Float): Int {
        fun ch(x: Int, y: Int) = (x + (y - x) * t).toInt().coerceIn(0, 255)
        return Color.argb(255, ch(Color.red(a), Color.red(b)), ch(Color.green(a), Color.green(b)), ch(Color.blue(a), Color.blue(b)))
    }

    /** A box with a soft top-to-bottom shine. */
    private fun box(canvas: Canvas, l: Float, t: Float, r: Float, b: Float, top: Int, bottom: Int, opacity: Float) {
        val p = Paint().apply {
            shader = LinearGradient(0f, t, 0f, b, OverlayRenderer.translucent(top, opacity), OverlayRenderer.translucent(bottom, opacity), Shader.TileMode.CLAMP)
        }
        canvas.drawRect(l, t, r, b, p)
    }

    private fun colourBox(canvas: Canvas, l: Float, t: Float, r: Float, b: Float, color: Int, opacity: Float) =
        box(canvas, l, t, r, b, mix(color, Color.WHITE, 0.22f), mix(color, Color.BLACK, 0.18f), opacity)

    private fun lightBox(canvas: Canvas, l: Float, t: Float, r: Float, b: Float, opacity: Float) =
        box(canvas, l, t, r, b, LIGHT_TOP, LIGHT_BOTTOM, opacity)

    private fun divider(canvas: Canvas, x: Float, t: Float, b: Float) {
        canvas.drawLine(x, t, x, b, Paint().apply { color = 0x66FFFFFF; strokeWidth = 2f })
    }

    /**
     * Short team label for the score bar. One word: its first 3 letters ("Karachi" -> "KAR").
     * Two or more words: the first letter of each of the first two words ("Islamabad United" -> "IU").
     * Only letters and digits count, so stray symbols never show up.
     */
    internal fun teamCode(name: String): String {
        val words = name.trim().split(Regex("\\s+"))
            .map { w -> w.filter { it.isLetterOrDigit() } }
            .filter { it.isNotEmpty() }
        val code = if (words.size >= 2) words.take(2).joinToString("") { it.first().toString() } else words.firstOrNull().orEmpty().take(3)
        return code.uppercase()
    }

    /** First name only: "Babar Azam" -> "Babar". */
    private fun firstName(name: String): String = name.trim().split(Regex("\\s+")).firstOrNull().orEmpty()

    private fun ordinal(n: Int): String = when {
        n % 100 in 11..13 -> "${n}th"
        n % 10 == 1 -> "${n}st"
        n % 10 == 2 -> "${n}nd"
        n % 10 == 3 -> "${n}rd"
        else -> "${n}th"
    }

    fun drawLiveBar(canvas: Canvas, s: OverlaySnapshot, w: Int, h: Int, prefs: BroadcastPrefs?) {
        val opacity = prefs?.overlayOpacity ?: 0.97f
        val navy = prefs?.overlayBgColor ?: 0xFF0A2D63.toInt()
        val blue = prefs?.overlayAccentColor ?: 0xFF1F73BF.toInt()
        val showThisOver = prefs?.showThisOver ?: true
        val sponsor = prefs?.customSponsorNote

        val wf = w.toFloat()
        val bh = wf * 0.034f
        val bottom = h * 0.94f
        val top = bottom - bh
        val capW = wf * 0.0105f
        val left = wf * 0.011f
        val right = wf - wf * 0.011f
        val x0 = left + capW
        val x1 = right - capW
        val span = x1 - x0
        fun at(f: Float) = x0 + span * f

        val size = bh * 0.52f
        val small = bh * 0.38f
        val base = top + bh * 0.69f

        // Thin light caps at both ends.
        lightBox(canvas, left, top, x0, bottom, opacity)
        lightBox(canvas, x1, top, right, bottom, opacity)

        // Batting team box and score.
        colourBox(canvas, at(0f), top, at(0.075f), bottom, navy, opacity)
        text(canvas, teamCode(s.battingTeam), (at(0f) + at(0.075f)) / 2f, base, size, Color.WHITE, true, Paint.Align.CENTER, at(0.075f) - at(0f) - bh * 0.3f)
        lightBox(canvas, at(0.075f), top, at(0.153f), bottom, opacity)
        text(canvas, "${s.runs}-${s.wickets}", (at(0.075f) + at(0.153f)) / 2f, base, size, DARK_TEXT, true, Paint.Align.CENTER, at(0.153f) - at(0.075f) - bh * 0.3f)

        val result = s.resultText
        var hasTag = false
        if (result != null) {
            colourBox(canvas, at(0.153f), top, at(1f), bottom, blue, opacity)
            text(canvas, result, (at(0.153f) + at(1f)) / 2f, base, size, Color.WHITE, true, Paint.Align.CENTER, at(1f) - at(0.153f) - bh)
        } else {
            // Innings and overs, then the target or run rate.
            colourBox(canvas, at(0.153f), top, at(0.283f), bottom, blue, opacity)
            text(canvas, "${ordinal(s.inningsNumber)} Inns (${s.overs})", (at(0.153f) + at(0.283f)) / 2f, base, size, Color.WHITE, true, Paint.Align.CENTER, at(0.283f) - at(0.153f) - bh * 0.4f)
            divider(canvas, at(0.283f), top + bh * 0.12f, bottom - bh * 0.12f)
            colourBox(canvas, at(0.283f), top, at(0.408f), bottom, blue, opacity)
            val info = s.target?.let { "Target $it" } ?: s.runRateText?.let { "RR $it" }.orEmpty()
            text(canvas, info, (at(0.283f) + at(0.408f)) / 2f, base, size, Color.WHITE, true, Paint.Align.CENTER, at(0.408f) - at(0.283f) - bh * 0.4f)

            // The two batters on a light box. The one on strike has a slash before the name.
            lightBox(canvas, at(0.408f), top, at(0.773f), bottom, opacity)
            val mid = (at(0.408f) + at(0.773f)) / 2f
            val batters = s.shownBatters
            batters.forEachIndexed { i, b -> GhostText.draw(b.previous) {
                val halfLeft = if (i == 0) at(0.408f) else mid
                val halfRight = if (i == 0) mid else at(0.773f)
                var x = halfLeft + bh * 0.45f
                if (b.onStrike) {
                    val slash = Path().apply {
                        moveTo(x, base)
                        lineTo(x + bh * 0.14f, base)
                        lineTo(x + bh * 0.40f, base - size * 0.78f)
                        lineTo(x + bh * 0.26f, base - size * 0.78f)
                        close()
                    }
                    canvas.drawPath(slash, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = navy })
                    x += bh * 0.55f
                }
                val room = halfRight - x - bh * 0.3f
                val nameW = text(canvas, firstName(b.name), x, base, size, DARK_TEXT, true, maxWidth = room * 0.58f)
                x += nameW + bh * 0.25f
                val runsW = text(canvas, b.runs.toString(), x, base, size, DARK_TEXT, true)
                x += runsW + bh * 0.18f
                text(canvas, "(${b.balls})", x, base, small, MUTED_DARK, false)
            } }

            // Bowling team box and the bowler's figures.
            colourBox(canvas, at(0.773f), top, at(0.848f), bottom, navy, opacity)
            text(canvas, teamCode(s.bowlingTeam), (at(0.773f) + at(0.848f)) / 2f, base, size, Color.WHITE, true, Paint.Align.CENTER, at(0.848f) - at(0.773f) - bh * 0.3f)
            colourBox(canvas, at(0.848f), top, at(1f), bottom, blue, opacity)
            s.shownBowler?.let { b -> GhostText.draw(b.previous) {
                var x = at(0.848f) + bh * 0.4f
                val room = at(1f) - x - bh * 0.3f
                val nameW = text(canvas, firstName(b.name), x, base, size, Color.WHITE, true, maxWidth = room * 0.45f)
                x += nameW + bh * 0.25f
                val figW = text(canvas, "${b.wickets}-${b.runs}", x, base, size, Color.WHITE, true)
                x += figW + bh * 0.18f
                text(canvas, "(${b.overs})", x, base, small, 0xCCFFFFFF.toInt(), false)
            } }

            // Free hit tag over the batters.
            if (s.isFreeHit) {
                hasTag = true
                val tagH = bh * 0.62f
                val tagW = span * 0.11f
                val cx = mid
                val tag = RectF(cx - tagW / 2f, top - tagH, cx + tagW / 2f, top)
                canvas.drawRoundRect(tag, tagH * 0.3f, tagH * 0.3f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = OverlayRenderer.AMBER })
                text(canvas, "FREE HIT", cx, tag.bottom - tagH * 0.27f, tagH * 0.62f, DARK_TEXT, true, Paint.Align.CENTER, tagW * 0.9f)
            }
        }

        // This over: a small strip of ball chips above the bowler box.
        var lift = if (hasTag) bh * 0.62f else 0f
        if (showThisOver && result == null && s.thisOver.isNotEmpty()) {
            val r = bh * 0.30f
            val step = r * 2.5f
            val chips = s.thisOver.takeLast(8)
            val stripH = r * 2.6f
            val stripW = chips.size * step + r * 0.5f
            val strip = RectF(x1 - stripW, top - stripH, x1, top)
            canvas.drawRoundRect(strip, stripH * 0.3f, stripH * 0.3f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = OverlayRenderer.translucent(navy, 0.92f) })
            chips.forEachIndexed { i, label ->
                OverlayRenderer.drawBallChip(canvas, strip.left + r * 1.1f + i * step, strip.centerY(), r * 0.9f, label)
            }
            lift = maxOf(lift, stripH)
        }

        // Sponsor note sits above everything else.
        if (!sponsor.isNullOrBlank()) {
            val noteH = bh * 0.62f
            val bottomY = top - lift - (if (lift > 0f) 4f else 0f)
            val rect = RectF(left, bottomY - noteH, right, bottomY)
            canvas.drawRoundRect(rect, noteH * 0.3f, noteH * 0.3f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = OverlayRenderer.translucent(blue, 0.92f) })
            text(canvas, sponsor, rect.centerX(), rect.bottom - noteH * 0.27f, noteH * 0.60f, Color.WHITE, true, Paint.Align.CENTER, rect.width() * 0.95f)
        }
    }
}
