package com.localcricket.app.broadcast

import android.graphics.Bitmap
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
 * The "World Cup" look: white rounded pills, navy and pink boxes, like a big-tournament TV broadcast.
 * It is a fixed design (its colours are not taken from the settings), and it draws the score bar and
 * all the cards. Only drawing lives here.
 *
 * The cards are drawn in a 1920 x 1080 "reference" space and scaled to the picture size.
 */
internal object WorldCupOverlay {

    // Theme colours, set from the settings at the start of each draw (defaults match the built-in preset).
    private var navy: Int = 0xFF1E2A78.toInt()
    private var navyTop: Int = 0xFF2C3A9A.toInt()
    private var navyDark: Int = 0xFF111A5C.toInt()
    private var pink: Int = 0xFFE8355F.toInt()
    private var pinkTop: Int = 0xFFF0476E.toInt()
    private var pinkDark: Int = 0xFFA81F57.toInt()

    private fun mix(a: Int, b: Int, t: Float): Int {
        fun ch(x: Int, y: Int) = (x + (y - x) * t).toInt().coerceIn(0, 255)
        return Color.argb(255, ch(Color.red(a), Color.red(b)), ch(Color.green(a), Color.green(b)), ch(Color.blue(a), Color.blue(b)))
    }

    private fun setTheme(navyBase: Int, pinkBase: Int) {
        navy = navyBase; navyTop = mix(navyBase, Color.WHITE, 0.12f); navyDark = mix(navyBase, Color.BLACK, 0.40f)
        pink = pinkBase; pinkTop = mix(pinkBase, Color.WHITE, 0.10f); pinkDark = mix(pinkBase, Color.BLACK, 0.28f)
    }
    private const val WHITE_TOP = 0xFFFFFFFF.toInt()
    private const val WHITE_BOTTOM = 0xFFDDE2EC.toInt()
    private const val INK = 0xFF1B2352.toInt()
    private const val MUTED = 0xFF6B7788.toInt()
    private const val GREY_NAME = 0xFF8A8F9C.toInt()
    private const val BLUE_BADGE = 0xFF2A6FD6.toInt()
    private const val GREEN = 0xFF1FA34A.toInt()

    // ---- Small helpers ----------------------------------------------------------------------

    private fun paint(size: Float, color: Int, bold: Boolean): TextPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        textSize = size
        this.color = color
        typeface = if (bold) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
        GhostText.style(this)
    }

    /** One line of text. It shrinks a little to fit [maxWidth], then is cut with "…". Returns the width drawn. */
    private fun text(
        canvas: Canvas, s: String, x: Float, baseline: Float, size: Float, color: Int,
        bold: Boolean = true, align: Paint.Align = Paint.Align.LEFT, maxWidth: Float = 0f
    ): Float {
        if (s.isEmpty()) return 0f
        val p = paint(size, color, bold)
        var shown = s
        if (maxWidth > 0f) {
            val minSize = size * 0.55f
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

    private fun gradient(canvas: Canvas, r: RectF, radius: Float, top: Int, bottom: Int, horizontal: Boolean = false) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = if (horizontal) LinearGradient(r.left, 0f, r.right, 0f, top, bottom, Shader.TileMode.CLAMP)
            else LinearGradient(0f, r.top, 0f, r.bottom, top, bottom, Shader.TileMode.CLAMP)
        }
        if (radius > 0f) canvas.drawRoundRect(r, radius, radius, p) else canvas.drawRect(r, p)
    }

    private fun whitePill(canvas: Canvas, r: RectF, radius: Float = r.height() / 2f): Unit = gradient(canvas, r, radius, WHITE_TOP, WHITE_BOTTOM)
    private fun navyBox(canvas: Canvas, r: RectF, radius: Float = r.height() / 2f): Unit = gradient(canvas, r, radius, navyTop, navyDark)
    private fun pinkBox(canvas: Canvas, r: RectF, radius: Float = 0f): Unit = gradient(canvas, r, radius, pinkTop, pinkDark)

    private fun fill(color: Int): Paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }

    /** "BABAR AZAM" -> "BABAR": the first word only. */
    private fun firstName(name: String): String =
        name.trim().split(Regex("\\s+")).firstOrNull().orEmpty().uppercase()

    // ---- Live score bar ---------------------------------------------------------------------

    fun drawLiveBar(canvas: Canvas, s: OverlaySnapshot, w: Int, h: Int, battingLogo: Bitmap?, bowlingLogo: Bitmap?, prefs: BroadcastPrefs?): Unit = synchronized(this) {
        setTheme(prefs?.overlayBgColor ?: 0xFF1E2A78.toInt(), prefs?.overlayAccentColor ?: 0xFFE8355F.toInt())
        val layer = canvas.saveLayerAlpha(0f, 0f, w.toFloat(), h.toFloat(), ((prefs?.overlayOpacity ?: 1f).coerceIn(0.1f, 1f) * 255).toInt())
        drawLiveBarInner(canvas, s, w, h, battingLogo, bowlingLogo, prefs)
        canvas.restoreToCount(layer)
    }

    private fun drawLiveBarInner(canvas: Canvas, s: OverlaySnapshot, w: Int, h: Int, battingLogo: Bitmap?, bowlingLogo: Bitmap?, prefs: BroadcastPrefs?) {
        val sponsor = prefs?.customSponsorNote
        val showThisOver = prefs?.showThisOver ?: true
        val wf = w.toFloat()
        val bh = wf * 0.052f
        val bottom = h * 0.95f
        val top = bottom - bh
        fun x(f: Float) = wf * f
        val r = bh / 2f

        // Team logos in white boxes at both ends.
        val endW = bh * 1.25f
        val leftBox = RectF(x(0.012f), top, x(0.012f) + endW, bottom)
        val rightBox = RectF(x(0.988f) - endW, top, x(0.988f), bottom)
        whitePill(canvas, leftBox, r * 0.35f)
        whitePill(canvas, rightBox, r * 0.35f)
        OverlayRenderer.drawBadge(canvas, leftBox.centerX(), leftBox.centerY(), bh * 0.36f, s.battingTeam, battingLogo)
        OverlayRenderer.drawBadge(canvas, rightBox.centerX(), rightBox.centerY(), bh * 0.36f, s.bowlingTeam, bowlingLogo)

        // Batters pill.
        val batL = leftBox.right + bh * 0.12f
        val batR = x(0.372f)
        val batters = RectF(batL, top, batR, bottom)
        whitePill(canvas, batters, r)

        // Centre pill: teams, score, overs, and what is needed.
        val midL = x(0.378f)
        val midR = x(0.622f)
        val mid = RectF(midL, top, midR, bottom)
        navyBox(canvas, mid, r)

        // Bowler pill.
        val bowlL = x(0.628f)
        val bowlR = rightBox.left - bh * 0.12f
        val bowler = RectF(bowlL, top, bowlR, bottom)
        whitePill(canvas, bowler, r)

        val size = bh * 0.34f
        val small = bh * 0.25f
        val result = s.resultText

        // Batters: two rows.
        val rowY = listOf(top + bh * 0.46f, top + bh * 0.84f)
        s.shownBatters.take(2).forEachIndexed { i, b -> GhostText.draw(b.previous) {
            val y = rowY[i]
            if (b.onStrike) {
                val tx = batL + r * 0.75f
                val tri = Path().apply {
                    moveTo(tx, y - size * 0.72f); lineTo(tx + size * 0.5f, y - size * 0.36f); lineTo(tx, y); close()
                }
                canvas.drawPath(tri, fill(pink))
            }
            val nameX = batL + r * 0.75f + size * 0.8f
            val ballsR = batR - r * 0.9f
            val runsR = ballsR - small * 3.2f
            text(canvas, firstName(b.name), nameX, y, size, INK, true, maxWidth = runsR - size * 2.4f - nameX)
            text(canvas, b.runs.toString(), runsR, y, size, INK, true, Paint.Align.RIGHT)
            text(canvas, b.balls.toString(), ballsR, y, small, MUTED, false, Paint.Align.RIGHT)
        } }

        // Centre: "NZ v ENG  [187-4]  (43.2)" over the chase line.
        val line1 = top + bh * 0.50f
        val cx = mid.centerX()
        if (result != null) {
            text(canvas, result.uppercase(), cx, top + bh * 0.62f, size, Color.WHITE, true, Paint.Align.CENTER, mid.width() - bh * 0.9f)
        } else {
            val teams = "${teamCode(s.battingTeam)} v ${teamCode(s.bowlingTeam)}"
            val scoreText = "${s.runs}-${s.wickets}"
            val tp = paint(small * 1.05f, Color.WHITE, true)
            val sp = paint(size * 1.1f, Color.WHITE, true)
            val teamsW = tp.measureText(teams)
            val scoreBoxW = sp.measureText(scoreText) + bh * 0.4f
            val badgeD = bh * 0.40f
            val gap = bh * 0.14f
            val total = teamsW + gap + scoreBoxW + gap + badgeD
            var cursor = cx - total / 2f
            canvas.drawText(teams, cursor, top + bh * 0.13f + (bh * 0.45f) / 2f + tp.textSize * 0.36f, tp)
            cursor += teamsW + gap
            val sb = RectF(cursor, top + bh * 0.13f, cursor + scoreBoxW, top + bh * 0.58f)
            pinkBox(canvas, sb, bh * 0.1f)
            canvas.drawText(scoreText, sb.centerX() - sp.measureText(scoreText) / 2f, sb.centerY() + size * 0.40f, sp)
            cursor += scoreBoxW + gap
            val bc = RectF(cursor, sb.centerY() - badgeD / 2f, cursor + badgeD, sb.centerY() + badgeD / 2f)
            canvas.drawOval(bc, fill(BLUE_BADGE))
            text(canvas, s.overs, bc.centerX(), bc.centerY() + small * 0.28f, small * 0.62f, Color.WHITE, true, Paint.Align.CENTER, badgeD * 1.0f)

            val chase = s.chaseText?.uppercase()?.replace(Regex("^NEED (\\d+) FROM"), "NEED $1 RUNS FROM")
            val line2 = chase ?: s.target?.let { "TARGET $it" } ?: s.runRateText?.let { "RUN RATE $it" }.orEmpty()
            text(canvas, line2, cx, top + bh * 0.88f, small, Color.WHITE, true, Paint.Align.CENTER, mid.width() - bh * 0.7f)
        }

        // Bowler: name and figures on the first row, this over on the second.
        if (result == null) s.shownBowler?.let { b ->
            val y1 = top + bh * 0.46f
            val left = bowlL + r * 0.8f
            val right = bowlR - r * 0.8f
            GhostText.draw(b.previous) {
                val oversW = text(canvas, b.overs, right, y1, small, MUTED, false, Paint.Align.RIGHT)
                val figW = text(canvas, "${b.wickets}-${b.runs}", right - oversW - small * 0.6f, y1, size, INK, true, Paint.Align.RIGHT)
                text(canvas, firstName(b.name), left, y1, size, INK, true, maxWidth = right - oversW - figW - small * 0.6f - size - left)
            }
            if (showThisOver && s.thisOver.isNotEmpty()) {
                val cr = bh * 0.125f
                val step = cr * 2.55f
                val fit = ((right - left) / step).toInt().coerceIn(1, 8)
                s.thisOver.takeLast(fit).forEachIndexed { i, label ->
                    chip(canvas, left + cr + i * step, top + bh * 0.76f, cr, label)
                }
            }
        }

        var lift = 0f
        if (s.isFreeHit && result == null) {
            val tagH = bh * 0.55f
            val tagW = mid.width() * 0.4f
            val tag = RectF(cx - tagW / 2f, top - tagH, cx + tagW / 2f, top)
            canvas.drawRoundRect(tag, tagH * 0.3f, tagH * 0.3f, fill(OverlayRenderer.AMBER))
            text(canvas, "FREE HIT", cx, tag.bottom - tagH * 0.25f, tagH * 0.62f, INK, true, Paint.Align.CENTER, tagW * 0.9f)
            lift = tagH
        }

        if (!sponsor.isNullOrBlank()) {
            val noteH = bh * 0.55f
            val bottomY = top - lift - 4f
            val rect = RectF(leftBox.left, bottomY - noteH, rightBox.right, bottomY)
            canvas.drawRoundRect(rect, noteH * 0.3f, noteH * 0.3f, fill(OverlayRenderer.translucent(navy, 0.92f)))
            text(canvas, sponsor, rect.centerX(), rect.bottom - noteH * 0.27f, noteH * 0.60f, Color.WHITE, true, Paint.Align.CENTER, rect.width() * 0.95f)
        }
    }

    /** A ball of this over on a light pill: ring for most, solid navy for a boundary, red for a wicket. */
    private fun chip(canvas: Canvas, cx: Float, cy: Float, r: Float, label: String) {
        val ring = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeWidth = r * 0.28f; color = navy }
        when (label) {
            "•" -> { canvas.drawCircle(cx, cy, r * 0.86f, ring) }
            "W" -> { canvas.drawCircle(cx, cy, r, fill(OverlayRenderer.WICKET_RED)); text(canvas, "W", cx, cy + r * 0.36f, r * 1.1f, Color.WHITE, true, Paint.Align.CENTER) }
            "4", "6" -> { canvas.drawCircle(cx, cy, r, fill(navy)); text(canvas, label, cx, cy + r * 0.36f, r * 1.2f, Color.WHITE, true, Paint.Align.CENTER) }
            else -> { canvas.drawCircle(cx, cy, r * 0.86f, ring); text(canvas, label, cx, cy + r * 0.34f, r * 1.0f, INK, true, Paint.Align.CENTER, r * 1.6f) }
        }
    }

    /** "IND", or "IU" for "Islamabad United". */
    private fun teamCode(name: String): String = BlueStripOverlay.teamCode(name)

    // ---- Cards ------------------------------------------------------------------------------

    fun drawPanel(
        canvas: Canvas, s: OverlaySnapshot, w: Int, h: Int, mode: OverlayMode,
        battingLogo: Bitmap?, bowlingLogo: Bitmap?, prefs: BroadcastPrefs?
    ): Unit = synchronized(this) {
        setTheme(prefs?.scorecardBgColor ?: 0xFF1E2A78.toInt(), prefs?.scorecardHeaderColor?.takeIf { it != 0xFFE9EBF0.toInt() } ?: 0xFFE8355F.toInt())
        val layer = canvas.saveLayerAlpha(0f, 0f, w.toFloat(), h.toFloat(), ((prefs?.scorecardOpacity ?: 1f).coerceIn(0.1f, 1f) * 255).toInt())
        drawPanelInner(canvas, s, w, h, mode, battingLogo, bowlingLogo, prefs)
        canvas.restoreToCount(layer)
    }

    private fun drawPanelInner(
        canvas: Canvas, s: OverlaySnapshot, w: Int, h: Int, mode: OverlayMode,
        battingLogo: Bitmap?, bowlingLogo: Bitmap?, prefs: BroadcastPrefs?
    ) {
        val sc = w / 1920f
        canvas.save()
        canvas.scale(sc, sc)
        when (mode) {
            OverlayMode.INNINGS_SUMMARY -> drawSummary(canvas, s, battingLogo, bowlingLogo)
            OverlayMode.BOWLING_SCORECARD -> drawCard(canvas, s, bowling = true, battingLogo, bowlingLogo, prefs)
            else -> drawCard(canvas, s, bowling = false, battingLogo, bowlingLogo, prefs)
        }
        canvas.restore()
    }

    /** The two navy pills across the top. */
    private fun topPills(canvas: Canvas, left: String, right: String) {
        val l = RectF(600f, 160f, 870f, 210f)
        val r = RectF(1050f, 160f, 1320f, 210f)
        navyBox(canvas, l); navyBox(canvas, r)
        text(canvas, left, l.centerX(), l.centerY() + 11f, 32f, Color.WHITE, true, Paint.Align.CENTER, l.width() - 30f)
        text(canvas, right, r.centerX(), r.centerY() + 11f, 32f, Color.WHITE, true, Paint.Align.CENTER, r.width() - 30f)
    }

    /** White team strip: batting team (bat icon) on the left, bowling team (ball icon) on the right. */
    private fun teamStrip(canvas: Canvas, batTeam: String, bowlTeam: String, batLogo: Bitmap?, bowlLogo: Bitmap?) {
        whitePill(canvas, RectF(330f, 230f, 1590f, 310f), 40f)
        OverlayRenderer.drawBadge(canvas, 395f, 270f, 30f, batTeam, batLogo)
        OverlayRenderer.drawBadge(canvas, 1525f, 270f, 30f, bowlTeam, bowlLogo)
        text(canvas, batTeam.uppercase(), 855f, 290f, 56f, GREY_NAME, true, Paint.Align.RIGHT, 400f)
        // Bat icon on black.
        canvas.drawCircle(915f, 270f, 38f, fill(Color.BLACK))
        val bat = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE; strokeWidth = 11f; strokeCap = Paint.Cap.ROUND }
        canvas.drawLine(900f, 286f, 927f, 256f, bat)
        canvas.drawLine(927f, 256f, 933f, 250f, Paint(bat).apply { strokeWidth = 5f })
        // Ball icon on blue.
        canvas.drawCircle(1005f, 270f, 38f, fill(navy))
        val seam = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE; style = Paint.Style.STROKE; strokeWidth = 4f }
        canvas.drawCircle(1005f, 270f, 24f, seam)
        canvas.drawLine(992f, 290f, 1018f, 250f, seam)
        val arrow = Path().apply { moveTo(1050f, 255f); lineTo(1060f, 270f); lineTo(1050f, 285f); close() }
        canvas.drawPath(arrow, fill(pink))
        text(canvas, bowlTeam.uppercase(), 1072f, 290f, 56f, navy, true, maxWidth = 400f)
    }

    /** One white table row with a soft shine; not-out / highlighted rows are solid colour. */
    private fun row(canvas: Canvas, r: RectF, highlight: Boolean) {
        if (highlight) pinkBoxHorizontal(canvas, r) else gradient(canvas, r, 0f, 0xFFFFFFFF.toInt(), 0xFFE6E9F1.toInt())
        canvas.drawLine(r.left, r.bottom, r.right, r.bottom, Paint().apply { color = 0x33000000; strokeWidth = 1.5f })
    }

    private fun pinkBoxHorizontal(canvas: Canvas, r: RectF): Unit = gradient(canvas, r, 0f, navy, pinkDark, horizontal = true)

    private fun footer(canvas: Canvas, card: InningsCardData, sponsor: String?) {
        val brand = RectF(335f, 888f, 685f, 965f)
        navyBox(canvas, brand, 38f)
        text(canvas, sponsor?.takeIf { it.isNotBlank() } ?: "LOCAL CRICKET", brand.centerX(), brand.centerY() + 12f, 34f, Color.WHITE, true, Paint.Align.CENTER, brand.width() - 40f)
        val mid = RectF(695f, 888f, 1325f, 965f)
        whitePill(canvas, mid, 38f)
        text(canvas, "EXTRAS", 780f, mid.centerY() + 12f, 32f, INK, false)
        text(canvas, card.extras.toString(), 925f, mid.centerY() + 12f, 34f, navy, true)
        text(canvas, "OVERS", 1030f, mid.centerY() + 12f, 32f, INK, false)
        text(canvas, card.overs, 1160f, mid.centerY() + 12f, 34f, navy, true)
        val score = RectF(1337f, 888f, 1585f, 965f)
        whitePill(canvas, score, 38f)
        text(canvas, "${card.runs}-${card.wickets}", score.centerX(), score.centerY() + 20f, 58f, navy, true, Paint.Align.CENTER, score.width() - 30f)
    }

    private fun drawCard(canvas: Canvas, s: OverlaySnapshot, bowling: Boolean, battingLogo: Bitmap?, bowlingLogo: Bitmap?, prefs: BroadcastPrefs?) {
        val card = (if (bowling) s.bowlingCard else s.battingCard) ?: return
        val opponent = if (card.team == s.battingTeam) s.bowlingTeam else s.battingTeam
        val batLogo = if (card.team == s.battingTeam) battingLogo else bowlingLogo
        val bowlLogo = if (card.team == s.battingTeam) bowlingLogo else battingLogo

        topPills(canvas, "INNINGS ${s.inningsNumber}", if (bowling) "BOWLING" else "BATTING")
        teamStrip(canvas, card.team, opponent, batLogo, bowlLogo)

        val left = 378f
        val right = 1543f
        val headTop = 325f
        val headBottom = 373f
        val rowsTop = 375f

        if (bowling) {
            val hasFow = card.fallOfWickets.isNotEmpty()
            val rowsBottom = if (hasFow) 775f else 850f
            val colRight = listOf(910f, 1070f, 1228f, 1385f, 1543f)
            val colLeft = listOf(755f, 913f, 1071f, 1229f, 1386f)
            pinkBox(canvas, RectF(left, headTop, 755f, headBottom))
            listOf("OVERS", "MAIDENS", "RUNS", "WICKETS", "ECONOMY").forEachIndexed { i, t ->
                val cell = RectF(colLeft[i], headTop, colRight[i], headBottom)
                gradient(canvas, cell, 0f, navyTop, navyDark)
                text(canvas, t, cell.centerX(), cell.centerY() + 11f, 29f, Color.WHITE, true, Paint.Align.CENTER, cell.width() - 10f)
            }
            val rows = card.bowling.take(8)
            val rowH = minOf(50f, (rowsBottom - rowsTop) / maxOf(rows.size, 6))
            rows.forEachIndexed { i, b ->
                val r = RectF(left, rowsTop + i * rowH, right, rowsTop + (i + 1) * rowH)
                row(canvas, r, false)
                val base = r.centerY() + rowH * 0.22f
                text(canvas, b.name.uppercase(), left + 20f, base, rowH * 0.62f, INK, true, maxWidth = 340f)
                listOf(b.overs, b.maidens.toString(), b.runs.toString(), b.wickets.toString(), b.economy).forEachIndexed { c, v ->
                    text(canvas, v, (colLeft[c] + colRight[c]) / 2f, base, rowH * 0.64f, INK, c == 3, Paint.Align.CENTER)
                }
            }
            for (i in rows.size until maxOf(rows.size, 6)) row(canvas, RectF(left, rowsTop + i * rowH, right, rowsTop + (i + 1) * rowH), false)
            if (hasFow) {
                val fowTop = 775f
                navyBox(canvas, RectF(left, fowTop, 755f, fowTop + 48f), 0f)
                text(canvas, "FALL OF WICKETS", left + 20f, fowTop + 33f, 28f, Color.WHITE, true)
                val cellW = (right - 755f) / 10f
                for (i in 0 until 10) {
                    val cell = RectF(755f + i * cellW, fowTop, 755f + (i + 1) * cellW, fowTop + 48f)
                    if (i < 5) gradient(canvas, cell, 0f, navyTop, navyDark) else pinkBox(canvas, cell)
                    text(canvas, (i + 1).toString(), cell.centerX(), cell.centerY() + 10f, 27f, Color.WHITE, true, Paint.Align.CENTER)
                    val value = RectF(cell.left, fowTop + 50f, cell.right, fowTop + 98f)
                    row(canvas, value, false)
                    card.fallOfWickets.getOrNull(i)?.let { text(canvas, it.toString(), value.centerX(), value.centerY() + 11f, 32f, INK, true, Paint.Align.CENTER, cellW - 6f) }
                }
                row(canvas, RectF(left, fowTop + 50f, 755f, fowTop + 98f), false)
            }
        } else {
            val rowsBottom = 850f
            val runsR = 1330f
            val ballsR = 1500f
            pinkBox(canvas, RectF(left, headTop, 755f, headBottom))
            gradient(canvas, RectF(755f, headTop, 1543f, headBottom), 0f, navyTop, navyDark)
            text(canvas, "RUNS", runsR, headBottom - 13f, 28f, Color.WHITE, true, Paint.Align.RIGHT)
            text(canvas, "BALLS", ballsR, headBottom - 13f, 28f, Color.WHITE, true, Paint.Align.RIGHT)
            val rows = card.batting.take(11)
            val yet = if (prefs?.showYetToBat != false) card.yetToBat.take(11 - rows.size) else emptyList()
            val count = maxOf(rows.size + yet.size, 8)
            val rowH = minOf(50f, (rowsBottom - rowsTop) / count)
            for (i in 0 until count) {
                val r = RectF(left, rowsTop + i * rowH, right, rowsTop + (i + 1) * rowH)
                val b = rows.getOrNull(i)
                val notOut = b?.notOut == true
                row(canvas, r, notOut)
                val base = r.centerY() + rowH * 0.22f
                val ink = if (notOut) Color.WHITE else INK
                if (b != null) {
                    text(canvas, b.name.uppercase(), left + 20f, base, rowH * 0.62f, ink, true, maxWidth = 350f)
                    text(canvas, if (notOut) "NOT OUT" else b.dismissal.uppercase(), 760f, base, rowH * 0.56f, ink, false, maxWidth = 450f)
                    text(canvas, b.runs.toString(), runsR, base, rowH * 0.66f, ink, true, Paint.Align.RIGHT)
                    text(canvas, b.balls.toString(), ballsR, base, rowH * 0.60f, if (notOut) Color.WHITE else MUTED, false, Paint.Align.RIGHT)
                } else {
                    yet.getOrNull(i - rows.size)?.let { text(canvas, it.uppercase(), left + 20f, base, rowH * 0.62f, INK, true, maxWidth = 350f) }
                }
            }
        }
        if (prefs?.showCardFooter != false) footer(canvas, card, prefs?.customSponsorNote)
    }

    // ---- Match summary ----------------------------------------------------------------------

    private fun drawSummary(canvas: Canvas, s: OverlaySnapshot, battingLogo: Bitmap?, bowlingLogo: Bitmap?) {
        val cards = s.summaryCards.take(2)
        if (cards.isEmpty()) return
        topPills(canvas, "MATCH SUMMARY", if (s.oversLimit > 0) "${s.oversLimit} OVERS" else "LIVE")

        fun logoFor(team: String) = when (team) { s.battingTeam -> battingLogo; s.bowlingTeam -> bowlingLogo; else -> null }
        val teamL = cards[0].team
        val teamR = cards.getOrNull(1)?.team ?: if (teamL == s.battingTeam) s.bowlingTeam else s.battingTeam
        whitePill(canvas, RectF(330f, 230f, 1590f, 310f), 40f)
        OverlayRenderer.drawBadge(canvas, 915f, 270f, 32f, teamL, logoFor(teamL))
        OverlayRenderer.drawBadge(canvas, 1005f, 270f, 32f, teamR, logoFor(teamR))
        text(canvas, teamL.uppercase(), 880f - 60f, 290f, 56f, INK, true, Paint.Align.RIGHT, 480f)
        text(canvas, teamR.uppercase(), 1005f + 62f, 290f, 56f, INK, true, maxWidth = 480f)

        val panes = listOf(RectF(330f, 0f, 950f, 0f), RectF(970f, 0f, 1590f, 0f))
        panes.forEachIndexed { index, pane ->
            val card = cards.getOrNull(index)
            val l = pane.left
            val r = pane.right
            val score = RectF(l, 330f, r, 400f)
            pinkBox(canvas, score, 8f)
            text(canvas, card?.let { "${it.runs}-${it.wickets}" } ?: "-", score.centerX(), score.centerY() + 22f, 64f, Color.WHITE, true, Paint.Align.CENTER)

            val batters = card?.batting?.sortedByDescending { it.runs }.orEmpty()
            for (i in 0 until 4) {
                val rr = RectF(l, 408f + i * 56f, r, 408f + (i + 1) * 56f)
                row(canvas, rr, false)
                batters.getOrNull(i)?.let {
                    val base = rr.centerY() + 14f
                    text(canvas, it.name.uppercase(), l + 18f, base, 34f, INK, true, maxWidth = 330f)
                    text(canvas, "${it.runs}${if (it.notOut) "*" else ""}", r - 150f, base, 36f, INK, true, Paint.Align.RIGHT)
                    text(canvas, it.balls.toString(), r - 25f, base, 30f, MUTED, false, Paint.Align.RIGHT)
                }
            }
            val band = RectF(l, 640f, r, 690f)
            gradient(canvas, band, 0f, navyTop, navyDark)
            canvas.drawCircle(l + 32f, band.centerY(), 17f, fill(GREEN))
            text(canvas, "OVERS ${card?.overs ?: "-"}", band.centerX(), band.centerY() + 12f, 34f, Color.WHITE, true, Paint.Align.CENTER)

            val bowlers = card?.bowling?.sortedWith(compareByDescending<ScorecardBowlingRow> { it.wickets }.thenBy { it.runs }).orEmpty()
            for (i in 0 until 3) {
                val rr = RectF(l, 698f + i * 56f, r, 698f + (i + 1) * 56f)
                row(canvas, rr, false)
                bowlers.getOrNull(i)?.let {
                    val base = rr.centerY() + 14f
                    text(canvas, it.name.uppercase(), l + 18f, base, 34f, INK, true, maxWidth = 330f)
                    text(canvas, "${it.wickets}-${it.runs}", r - 150f, base, 36f, INK, true, Paint.Align.RIGHT)
                    text(canvas, it.overs, r - 25f, base, 30f, MUTED, false, Paint.Align.RIGHT)
                }
            }
        }

        val banner = s.resultText ?: s.chaseText
        if (banner != null) {
            val b = RectF(330f, 895f, 1590f, 970f)
            whitePill(canvas, b, 37f)
            text(canvas, banner.uppercase(), b.centerX(), b.centerY() + 15f, 44f, navy, true, Paint.Align.CENTER, b.width() - 80f)
        }
    }
}
