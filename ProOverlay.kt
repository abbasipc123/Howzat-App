package com.localcricket.app.broadcast

import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.text.TextPaint
import android.text.TextUtils

/**
 * The "Broadcast Pro" look: a full-width black score bar and dark cards with big team names.
 * Colours come from the same settings as the Classic look (accent, background, opacity).
 * Only drawing lives here, so a camera or network problem can never touch scoring.
 */
internal object ProOverlay {

    private val CONDENSED_BOLD: Typeface = Typeface.create("sans-serif-condensed", Typeface.BOLD)
    private val CONDENSED: Typeface = Typeface.create("sans-serif-condensed", Typeface.NORMAL)
    private const val MUTED = 0xFFC3CAD0.toInt()
    private const val ROW_FILL = 0x40000000
    private const val ROW_LINE = 0x26FFFFFF

    private fun paint(size: Float, color: Int, bold: Boolean) = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        textSize = size
        this.color = color
        typeface = if (bold) CONDENSED_BOLD else CONDENSED
        GhostText.style(this)
    }

    /** Dark text on a light accent, white text on a dark one. */
    private fun onColor(c: Int): Int {
        val lum = 0.299 * Color.red(c) + 0.587 * Color.green(c) + 0.114 * Color.blue(c)
        return if (lum > 150) 0xFF0B0F0C.toInt() else Color.WHITE
    }

    /** Draws one line of text. It shrinks a little to fit [maxWidth], then is cut with "…". */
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

    private fun fillPaint(color: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }

    // ---- Live score bar ---------------------------------------------------------------------

    fun drawLiveBar(
        canvas: Canvas, s: OverlaySnapshot, w: Int, h: Int,
        battingLogo: Bitmap?, bowlingLogo: Bitmap?, prefs: BroadcastPrefs?
    ) {
        val opacity = prefs?.overlayOpacity ?: 0.94f
        val bg = prefs?.overlayBgColor ?: 0xFF111315.toInt()
        val accent = prefs?.overlayAccentColor ?: 0xFF2DE37A.toInt()
        val showThisOver = prefs?.showThisOver ?: true
        val sponsor = prefs?.customSponsorNote

        val wf = w.toFloat()
        val top = h * 0.40f
        val bh = h - top
        fun y(f: Float) = top + bh * f
        fun x(f: Float) = wf * f

        canvas.drawRect(0f, top, wf, h.toFloat(), fillPaint(OverlayRenderer.translucent(bg, opacity)))

        // Team crests at both ends.
        val badgeR = bh * 0.34f
        OverlayRenderer.drawBadge(canvas, x(0.0635f), y(0.5f), badgeR, s.battingTeam, battingLogo)
        OverlayRenderer.drawBadge(canvas, x(0.936f), y(0.5f), badgeR, s.bowlingTeam, bowlingLogo)

        // Batting team, score, and overs (or the target in a chase).
        text(canvas, s.battingTeam.uppercase(), x(0.108f), y(0.30f), bh * 0.19f, Color.WHITE, true, maxWidth = x(0.088f))
        text(canvas, "${s.runs}-${s.wickets}", x(0.108f), y(0.74f), bh * 0.43f, accent, true, maxWidth = x(0.088f))
        val label = if (s.target != null) "TARGET" else "OVERS"
        val value = s.target?.toString() ?: s.overs
        text(canvas, label, x(0.205f), y(0.46f), bh * 0.165f, MUTED, false, maxWidth = x(0.07f))
        text(canvas, value, x(0.205f), y(0.74f), bh * 0.24f, Color.WHITE, true, maxWidth = x(0.07f))

        val result = s.resultText
        if (result != null) {
            text(canvas, result, x(0.585f), y(0.62f), bh * 0.30f, OverlayRenderer.AMBER, true, Paint.Align.CENTER, x(0.60f))
        } else {
            // The two batters. The one on strike is the filled pill.
            val pillTop = y(0.10f)
            val pillBottom = y(0.48f)
            val other = s.shownNonStriker
            val on = s.shownStriker
            if (on != null && other != null) {
                drawPill(canvas, RectF(x(0.278f), pillTop, x(0.508f), pillBottom), other, false, accent)
                drawPill(canvas, RectF(x(0.500f), pillTop, x(0.724f), pillBottom), on, true, accent)
            } else if (on != null) {
                drawPill(canvas, RectF(x(0.500f), pillTop, x(0.724f), pillBottom), on, true, accent)
            } else if (other != null) {
                drawPill(canvas, RectF(x(0.278f), pillTop, x(0.508f), pillBottom), other, false, accent)
            }

            // One line under the pills: free hit, the chase, or the run rate.
            val info = when {
                s.isFreeHit -> "FREE HIT"
                s.requireRuns != null -> "${s.requireRuns} ${s.requireFrom.orEmpty()}".trim().uppercase()
                s.runRateText != null -> "RUN RATE  ${s.runRateText}"
                else -> ""
            }
            text(
                canvas, info, x(0.501f), y(0.86f), bh * 0.16f,
                if (s.isFreeHit) OverlayRenderer.AMBER else MUTED, s.isFreeHit, Paint.Align.CENTER, x(0.44f)
            )

            // Bowling team, bowler figures, and this over.
            val colLeft = x(0.739f)
            val colRight = x(0.905f)
            text(canvas, s.bowlingTeam.uppercase(), colLeft, y(0.30f), bh * 0.19f, Color.WHITE, true, maxWidth = colRight - colLeft)
            s.shownBowler?.let { b -> GhostText.draw(b.previous) {
                text(canvas, b.name.uppercase(), colLeft, y(0.62f), bh * 0.24f, accent, true, maxWidth = x(0.09f))
                text(canvas, "${b.wickets}-${b.runs}  ${b.overs}", colRight, y(0.62f), bh * 0.20f, accent, true, Paint.Align.RIGHT)
            } }
            if (showThisOver) {
                val r = bh * 0.085f
                val step = r * 2.7f
                val fit = ((colRight - colLeft) / step).toInt().coerceIn(1, 8)
                s.thisOver.takeLast(fit).forEachIndexed { i, labelText ->
                    OverlayRenderer.drawBallChip(canvas, colLeft + r + i * step, y(0.82f), r, labelText)
                }
            }
        }

        if (!sponsor.isNullOrBlank()) {
            val noteH = bh * 0.30f
            val rect = RectF(0f, top - noteH, wf, top)
            canvas.drawRect(rect, fillPaint(OverlayRenderer.translucent(accent, 0.92f)))
            text(canvas, sponsor, wf / 2f, rect.bottom - noteH * 0.27f, noteH * 0.60f, onColor(accent), true, Paint.Align.CENTER, wf * 0.95f)
        }
    }

    private fun drawPill(canvas: Canvas, r: RectF, b: BatterLine, striker: Boolean, accent: Int) {
        val ph = r.height()
        val rad = ph / 2f
        if (striker) {
            canvas.drawRoundRect(r, rad, rad, fillPaint(accent))
        } else {
            canvas.drawRoundRect(r, rad, rad, fillPaint(0xAA000000.toInt()))
            canvas.drawRoundRect(r, rad, rad, Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = ph * 0.05f
                color = Color.WHITE
            })
        }
        val fg = if (striker) onColor(accent) else Color.WHITE
        val cy = r.centerY()
        var nameX = r.left + ph * 0.55f
        if (striker) {
            val tri = Path().apply {
                moveTo(r.left + ph * 0.42f, cy - ph * 0.14f)
                lineTo(r.left + ph * 0.58f, cy)
                lineTo(r.left + ph * 0.42f, cy + ph * 0.14f)
                close()
            }
            canvas.drawPath(tri, fillPaint(fg))
            nameX = r.left + ph * 0.85f
        }
        GhostText.draw(b.previous) {
        val ballsRight = r.right - (if (striker) ph * 0.5f else ph * 0.9f)
        val ballsSize = ph * 0.40f
        val runsSize = ph * 0.58f
        val ballsText = b.balls.toString()
        val runsText = b.runs.toString()
        val ballsW = paint(ballsSize, fg, false).measureText(ballsText)
        val runsW = paint(runsSize, fg, true).measureText(runsText)
        text(canvas, ballsText, ballsRight, cy + ballsSize * 0.35f, ballsSize, fg, false, Paint.Align.RIGHT)
        val runsRight = ballsRight - ballsW - ph * 0.18f
        text(canvas, runsText, runsRight, cy + runsSize * 0.35f, runsSize, fg, true, Paint.Align.RIGHT)
        val nameSize = ph * 0.52f
        text(canvas, b.name.uppercase(), nameX, cy + nameSize * 0.35f, nameSize, fg, true, maxWidth = runsRight - runsW - ph * 0.3f - nameX)
        }
    }

    // ---- Cards (batting, bowling, summary) --------------------------------------------------

    fun drawPanel(
        canvas: Canvas, s: OverlaySnapshot, w: Int, h: Int, mode: OverlayMode,
        battingLogo: Bitmap?, bowlingLogo: Bitmap?, prefs: BroadcastPrefs?
    ) {
        val bg = prefs?.scorecardBgColor ?: 0xFF25292C.toInt()
        val opacity = prefs?.scorecardOpacity ?: 0.96f
        val accent = prefs?.overlayAccentColor ?: 0xFF2DE37A.toInt()
        val wf = w.toFloat()
        val hf = h.toFloat()
        fun x(f: Float) = wf * f
        fun y(f: Float) = hf * f

        val panel = RectF(x(0.165f), y(0.063f), x(0.835f), y(0.937f))
        canvas.drawRoundRect(panel, hf * 0.008f, hf * 0.008f, fillPaint(OverlayRenderer.translucent(bg, opacity)))

        val left = x(0.1875f)
        val right = x(0.8125f)

        if (mode == OverlayMode.INNINGS_SUMMARY) {
            drawSummary(canvas, s, wf, hf, left, right, accent, prefs)
            return
        }

        val bowling = mode == OverlayMode.BOWLING_SCORECARD
        val card = (if (bowling) s.bowlingCard else s.battingCard) ?: return
        val team = if (bowling) s.bowlingTeam else s.battingTeam
        val opponent = if (bowling) s.battingTeam else s.bowlingTeam
        val logo = if (bowling) bowlingLogo else battingLogo

        // Header: crest, big team name in the accent colour, two small lines.
        val logoSize = y(0.12f)
        drawSquareBadge(canvas, x(0.186f), y(0.099f), logoSize, team, logo)
        val titleX = x(0.2786f)
        text(canvas, team.uppercase(), titleX, y(0.158f), hf * 0.068f, accent, true, maxWidth = panel.right - titleX - x(0.02f))
        text(canvas, if (bowling) "BOWLING FIGURES" else "BATTING SCORECARD", titleX, y(0.195f), hf * 0.0265f, Color.WHITE, false)
        text(canvas, "INNINGS ${s.inningsNumber}  ·  VS ${opponent.uppercase()}", titleX, y(0.2265f), hf * 0.0265f, Color.WHITE, false, maxWidth = panel.right - titleX - x(0.02f))

        // Fall of wickets belongs on the bowling card only.
        val hasFow = bowling && card.fallOfWickets.isNotEmpty()
        val rowsTop = y(0.287f)
        val rowsBottom = if (hasFow) y(0.735f) else y(0.84f)
        val rowCount = if (bowling) card.bowling.size else card.batting.size.coerceAtMost(11)
        val maxRow = if (prefs?.scorecardCompactRows == true) hf * 0.040f else hf * 0.048f
        val rowH = minOf(maxRow, (rowsBottom - rowsTop) / maxOf(rowCount, 1))
        val headSize = hf * 0.0225f
        // The built-in look has plain grey headings. Choosing a Table Header Tint puts that colour behind them.
        val tint = prefs?.scorecardHeaderColor ?: MUTED
        val tinted = tint != MUTED
        val headColor = if (tinted) onColor(tint) else MUTED
        val headY = y(0.272f)
        if (tinted) canvas.drawRect(left, y(0.2475f), right, y(0.2865f), fillPaint(tint))

        if (bowling) {
            val xs = listOf(0.457f, 0.531f, 0.605f, 0.680f, 0.755f).map { x(it) }
            listOf("OVERS", "MAIDENS", "RUNS", "WICKETS", "ECONOMY").forEachIndexed { i, t ->
                text(canvas, t, xs[i], headY, headSize, headColor, false, Paint.Align.CENTER)
            }
            card.bowling.forEachIndexed { i, r ->
                val top = rowsTop + i * rowH
                drawRowBackground(canvas, left, top, right, rowH)
                val base = top + rowH * 0.70f
                text(canvas, r.name.uppercase(), left + x(0.03f), base, rowH * 0.52f, Color.WHITE, false, maxWidth = x(0.20f))
                listOf(r.overs, r.maidens.toString(), r.runs.toString(), r.wickets.toString(), r.economy).forEachIndexed { c, v ->
                    text(canvas, v, xs[c], base, rowH * 0.58f, Color.WHITE, true, Paint.Align.CENTER)
                }
            }
        } else {
            // R, B, 4s, 6s and SR; SR is the rightmost column.
            val xs = listOf(0.545f, 0.610f, 0.665f, 0.715f, 0.775f).map { x(it) }
            listOf("RUNS", "BALLS", "4S", "6S", "SR").forEachIndexed { i, t ->
                text(canvas, t, xs[i], headY, headSize, headColor, false, Paint.Align.CENTER)
            }
            card.batting.take(11).forEachIndexed { i, r ->
                val top = rowsTop + i * rowH
                drawRowBackground(canvas, left, top, right, rowH)
                val base = top + rowH * 0.70f
                val nameColor = if (r.notOut) accent else Color.WHITE
                text(canvas, r.name.uppercase(), left + x(0.03f), base, rowH * 0.52f, nameColor, r.notOut, maxWidth = x(0.115f))
                text(canvas, r.dismissal, x(0.335f), base, rowH * 0.40f, MUTED, false, maxWidth = x(0.165f))
                val values = listOf(r.runs.toString(), r.balls.toString(), r.fours.toString(), r.sixes.toString(), r.strikeRate)
                values.forEachIndexed { c, v ->
                    text(canvas, v, xs[c], base, rowH * 0.58f, if (r.notOut) accent else Color.WHITE, true, Paint.Align.CENTER)
                }
            }
            if (prefs?.showYetToBat != false && card.yetToBat.isNotEmpty()) {
                val yy = rowsTop + rowCount * rowH + hf * 0.04f
                text(
                    canvas, "YET TO BAT: ${card.yetToBat.joinToString(", ")}".uppercase(), left + x(0.03f), yy,
                    hf * 0.024f, MUTED, false, maxWidth = right - left - x(0.06f)
                )
            }
        }

        if (hasFow) drawFallOfWickets(canvas, card.fallOfWickets, wf, hf, left, right, accent)
        if (prefs?.showCardFooter != false) drawFooter(canvas, card, wf, hf, left, right, accent)
    }

    private fun drawRowBackground(canvas: Canvas, left: Float, top: Float, right: Float, rowH: Float) {
        canvas.drawRect(left, top, right, top + rowH, fillPaint(ROW_FILL))
        canvas.drawRect(left, top + rowH - 1f, right, top + rowH, fillPaint(ROW_LINE))
    }

    /** "FALL OF WICKET" with the wicket numbers, and a strip of the team score at each wicket. */
    private fun drawFallOfWickets(canvas: Canvas, fow: List<Int>, wf: Float, hf: Float, left: Float, right: Float, accent: Int) {
        val xs = (0 until 10).map { wf * (0.361f + it * (0.405f / 9f)) }
        text(canvas, "FALL OF WICKET", left + wf * 0.03f, hf * 0.757f, hf * 0.0235f, MUTED, false)
        xs.forEachIndexed { i, cx -> text(canvas, (i + 1).toString(), cx, hf * 0.757f, hf * 0.025f, MUTED, false, Paint.Align.CENTER) }
        val strip = RectF(left, hf * 0.774f, right, hf * 0.822f)
        canvas.drawRect(strip, fillPaint(accent))
        val fg = onColor(accent)
        val base = strip.bottom - strip.height() * 0.24f
        text(canvas, "▶ SCORE", left + wf * 0.012f, base, hf * 0.026f, fg, true)
        xs.forEachIndexed { i, cx ->
            text(canvas, fow.getOrNull(i)?.toString() ?: "-", cx, base, hf * 0.034f, fg, true, Paint.Align.CENTER)
        }
    }

    /** "EXTRAS 8   OVERS 26" on the left and "TOTAL 9-136" on the right, all on one row. */
    private fun drawFooter(canvas: Canvas, card: InningsCardData, wf: Float, hf: Float, left: Float, right: Float, accent: Int) {
        val base = hf * 0.915f
        val labelSize = hf * 0.030f
        val valueSize = hf * 0.044f
        var cursor = left + wf * 0.03f
        listOf("EXTRAS" to card.extras.toString(), "OVERS" to card.overs).forEachIndexed { i, (label, value) ->
            if (i > 0) cursor += wf * 0.045f // space between Extras and Overs
            val labelW = text(canvas, label, cursor, base, labelSize, MUTED, false)
            cursor += labelW + hf * 0.012f
            val valueW = text(canvas, value, cursor, base, valueSize, Color.WHITE, true)
            cursor += valueW
        }
        val totalValue = "${card.runs}-${card.wickets}"
        val valueW = text(canvas, totalValue, right, base, hf * 0.072f, accent, true, Paint.Align.RIGHT)
        text(canvas, "TOTAL", right - valueW - hf * 0.012f, base, labelSize, MUTED, false, Paint.Align.RIGHT)
    }

    private fun drawSummary(canvas: Canvas, s: OverlaySnapshot, wf: Float, hf: Float, left: Float, right: Float, accent: Int, prefs: BroadcastPrefs?) {
        fun x(f: Float) = wf * f
        fun y(f: Float) = hf * f
        val cards = s.summaryCards.take(2)
        val titleX = x(0.1875f)
        text(canvas, "MATCH SUMMARY", titleX, y(0.158f), hf * 0.068f, accent, true, maxWidth = x(0.62f))
        val versus = if (cards.size == 2) "${cards[0].team.uppercase()} V ${cards[1].team.uppercase()}" else cards.firstOrNull()?.team?.uppercase().orEmpty()
        text(canvas, versus, titleX, y(0.195f), hf * 0.0265f, Color.WHITE, false, maxWidth = x(0.62f))
        val note = (s.resultText ?: s.chaseText).orEmpty()
        text(canvas, note.uppercase(), titleX, y(0.2265f), hf * 0.0265f, Color.WHITE, false, maxWidth = x(0.62f))

        val top = y(0.287f)
        val bottom = y(0.84f)
        val gap = hf * 0.025f
        val sectionH = (bottom - top - gap) / 2f
        val stripH = sectionH * 0.26f
        val mid = (left + right) / 2f
        cards.forEachIndexed { index, card ->
            val sTop = top + index * (sectionH + gap)
            val strip = RectF(left, sTop, right, sTop + stripH)
            canvas.drawRect(strip, fillPaint(accent))
            val fg = onColor(accent)
            val base = strip.bottom - stripH * 0.28f
            text(canvas, card.team.uppercase(), left + x(0.012f), base, stripH * 0.62f, fg, true, maxWidth = x(0.30f))
            text(canvas, "${card.runs}-${card.wickets}  (${card.overs} OV)", right - x(0.012f), base, stripH * 0.62f, fg, true, Paint.Align.RIGHT, x(0.30f))

            val rows = 3
            val rowH = (sectionH - stripH) / rows
            val batters = card.batting.sortedByDescending { it.runs }
            val bowlers = card.bowling.sortedWith(compareByDescending<ScorecardBowlingRow> { it.wickets }.thenBy { it.runs })
            for (i in 0 until rows) {
                val rTop = sTop + stripH + i * rowH
                drawRowBackground(canvas, left, rTop, right, rowH)
                val rBase = rTop + rowH * 0.68f
                val size = rowH * 0.50f
                batters.getOrNull(i)?.let {
                    text(canvas, it.name.uppercase(), left + x(0.012f), rBase, size, Color.WHITE, false, maxWidth = x(0.20f))
                    text(canvas, "${it.runs} (${it.balls})", mid - x(0.012f), rBase, size, Color.WHITE, true, Paint.Align.RIGHT)
                }
                bowlers.getOrNull(i)?.let {
                    text(canvas, it.name.uppercase(), mid + x(0.012f), rBase, size, Color.WHITE, false, maxWidth = x(0.20f))
                    text(canvas, "${it.wickets}-${it.runs}", right - x(0.012f), rBase, size, Color.WHITE, true, Paint.Align.RIGHT)
                }
            }
            canvas.drawRect(mid, sTop + stripH, mid + 1f, sTop + sectionH, fillPaint(ROW_LINE))
        }
    }

    /** The team's logo as a rounded square, or the team's initials when it has none. */
    private fun drawSquareBadge(canvas: Canvas, left: Float, top: Float, size: Float, team: String, logo: Bitmap?) {
        val rect = RectF(left, top, left + size, top + size)
        val radius = size * 0.08f
        if (logo != null && !logo.isRecycled && logo.width > 0 && logo.height > 0) {
            val scale = size / minOf(logo.width, logo.height)
            val matrix = Matrix().apply {
                setScale(scale, scale)
                postTranslate(left + size / 2f - logo.width * scale / 2f, top + size / 2f - logo.height * scale / 2f)
            }
            val shader = BitmapShader(logo, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply { setLocalMatrix(matrix) }
            canvas.drawRoundRect(rect, radius, radius, Paint(Paint.ANTI_ALIAS_FLAG).apply { this.shader = shader; isFilterBitmap = true })
            return
        }
        canvas.drawRoundRect(rect, radius, radius, fillPaint(0xFF3A4046.toInt()))
        val words = team.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }
        val initials = (if (words.size >= 2) words.take(3).joinToString("") { it.first().toString() } else team.trim().take(3)).uppercase()
        text(canvas, initials, rect.centerX(), rect.centerY() + size * 0.18f, size * 0.50f, Color.WHITE, true, Paint.Align.CENTER, size * 0.85f)
    }
}
