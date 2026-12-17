package com.localcricket.app.broadcast

import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.Matrix
import android.graphics.Shader
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
import android.graphics.Typeface
import android.text.TextPaint
import android.text.TextUtils
import kotlin.math.roundToInt

/**
 * Draws the live score bar as a picture. The streaming code lays this picture over the video.
 *
 * The picture is as wide as the video and sits along the bottom edge. It is redrawn only when
 * the score changes, so it costs almost nothing while the stream is running.
 */
enum class OverlayMode { LIVE_SCORE, FULL_SCORECARD, BATTING_SCORECARD, BOWLING_SCORECARD, INNINGS_SUMMARY }

object OverlayRenderer {

    /** The picture is this fraction of the video width tall (about 166 px on a 1280 px wide video). The bar itself sits inside it. */
    private const val HEIGHT_RATIO = 0.13f

    fun barHeightFor(streamWidth: Int): Int = (streamWidth * HEIGHT_RATIO).roundToInt().coerceAtLeast(40)

    // ---- Text (plain functions so they can be unit tested without a screen) -------------------

    /** Shows only the batter's first name; the star marks the batter on strike. */
    fun batterText(b: BatterLine): String {
        val firstName = b.name.trim().split(Regex("\\s+")).firstOrNull().orEmpty().ifBlank { "Batter" }
        return "$firstName${if (b.onStrike) "*" else ""}  ${b.runs} (${b.balls})"
    }

    /** "Bumrah  1.2-0-8-1" - overs, maidens, runs, wickets. */
    fun bowlerText(b: BowlerLine): String = "${b.name}  ${b.overs}-${b.maidens}-${b.runs}-${b.wickets}"

    /** "(5.3/20)" or "(5.3)" when the match has no over limit. */
    fun oversText(s: OverlaySnapshot): String =
        if (s.oversLimit > 0) "(${s.overs}/${s.oversLimit})" else "(${s.overs})"

    /** The line under the bowler: free hit, then the chase, then the target. */
    fun noteText(s: OverlaySnapshot): String? = when {
        s.isFreeHit -> "FREE HIT"
        else -> null
    }

    // ---- Drawing ------------------------------------------------------------------------------

    private const val BACKGROUND = 0xE6101826.toInt()
    private const val ACCENT = 0xFF22C55E.toInt()
    internal const val FOUR_GREEN = 0xFF4CAF50.toInt()
    internal const val AMBER = 0xFFFBBF24.toInt()
    private const val DIVIDER = 0x33FFFFFF
    private const val CARD_WHITE = 0xFFFFFFFF.toInt()
    private const val CARD_MUTED = 0xFFD7DCE8.toInt()
    private const val BAR_DIVIDER = 0x33FFFFFF
    private const val HEADER_TEXT = 0xFF111827.toInt()

    fun render(
        snapshot: OverlaySnapshot,
        streamWidth: Int,
        mode: OverlayMode = OverlayMode.LIVE_SCORE,
        battingLogo: Bitmap? = null,
        bowlingLogo: Bitmap? = null,
        prefs: BroadcastPrefs? = null,
        prevMode: OverlayMode? = null,
        transitionProgress: Float = 1.0f
    ): Bitmap {
        val w = streamWidth.coerceAtLeast(320)

        if (prevMode == null || prevMode == mode || transitionProgress >= 1.0f) {
            return renderSingle(snapshot, w, mode, battingLogo, bowlingLogo, prefs)
        }

        val prevBmp = renderSingle(snapshot, w, prevMode, battingLogo, bowlingLogo, prefs)
        val currBmp = renderSingle(snapshot, w, mode, battingLogo, bowlingLogo, prefs)
        return composeTransition(prevBmp, currBmp, prevMode, mode, transitionProgress, w)
    }

    /** Starts fast and slows down: used for things moving in. */
    private fun easeOut(x: Float): Float {
        val r = 1f - x.coerceIn(0f, 1f)
        return 1f - r * r * r
    }

    /** Starts slowly and speeds up: used for things moving away. */
    private fun easeIn(x: Float): Float {
        val c = x.coerceIn(0f, 1f)
        return c * c * c
    }

    /**
     * One frame of the move from one graphic to another. The two graphics are drawn once by the
     * caller and passed in, so a frame only moves and fades them. That is what keeps the
     * animation smooth. Pass the previous frame as [reuse] to avoid making a new picture each time.
     */
    fun composeTransition(
        prevBmp: Bitmap,
        currBmp: Bitmap,
        prevMode: OverlayMode,
        mode: OverlayMode,
        progress: Float,
        streamWidth: Int,
        reuse: Bitmap? = null
    ): Bitmap {
        val w = streamWidth.coerceAtLeast(320)
        val fullH = (w * 9f / 16f).roundToInt().coerceAtLeast(360)
        val t = progress.coerceIn(0f, 1f)
        // Distances were tuned for a 1280 px wide video; scale them for other sizes.
        val k = w / 1280f

        val out = if (reuse != null && reuse.isMutable && !reuse.isRecycled && reuse.width == w && reuse.height == fullH) {
            reuse.apply { eraseColor(0) }
        } else {
            Bitmap.createBitmap(w, fullH, Bitmap.Config.ARGB_8888)
        }
        val canvas = Canvas(out)
        val paint = Paint(Paint.FILTER_BITMAP_FLAG)

        val liveBarH = barHeightFor(w).toFloat()
        val liveBarY = fullH.toFloat() - liveBarH

        fun drawFaded(bmp: Bitmap, x: Float, y: Float, alpha: Float) {
            val a = (alpha.coerceIn(0f, 1f) * 255).toInt()
            if (a <= 0) return
            paint.alpha = a
            canvas.drawBitmap(bmp, x, y, paint)
        }

        if (prevMode == OverlayMode.LIVE_SCORE && mode != OverlayMode.LIVE_SCORE) {
            // OPENING A SCORECARD: the score bar drops away, then the card rises in.
            val tOut = (t / 0.45f).coerceIn(0f, 1f)
            drawFaded(prevBmp, (w - prevBmp.width) / 2f, liveBarY + easeIn(tOut) * 40f * k, 1f - tOut)
            val tIn = ((t - 0.25f) / 0.75f).coerceIn(0f, 1f)
            drawFaded(currBmp, 0f, (1f - easeOut(tIn)) * 50f * k, tIn)
        } else if (prevMode != OverlayMode.LIVE_SCORE && mode == OverlayMode.LIVE_SCORE) {
            // CLOSING A SCORECARD: the card drops away, then the score bar rises in.
            val tOut = (t / 0.5f).coerceIn(0f, 1f)
            drawFaded(prevBmp, 0f, easeIn(tOut) * 50f * k, 1f - tOut)
            val tIn = ((t - 0.35f) / 0.65f).coerceIn(0f, 1f)
            drawFaded(currBmp, (w - currBmp.width) / 2f, liveBarY + (1f - easeOut(tIn)) * 40f * k, tIn)
        } else {
            // SWITCHING BETWEEN CARDS: the old one slides left, the new one slides in from the right.
            val tOut = (t / 0.5f).coerceIn(0f, 1f)
            drawFaded(prevBmp, -easeIn(tOut) * 90f * k, 0f, 1f - tOut)
            val tIn = ((t - 0.3f) / 0.7f).coerceIn(0f, 1f)
            drawFaded(currBmp, (1f - easeOut(tIn)) * 90f * k, 0f, tIn)
        }

        return out
    }

    fun renderSingle(
        snapshot: OverlaySnapshot,
        streamWidth: Int,
        mode: OverlayMode = OverlayMode.LIVE_SCORE,
        battingLogo: Bitmap? = null,
        bowlingLogo: Bitmap? = null,
        prefs: BroadcastPrefs? = null
    ): Bitmap {
        val w = streamWidth.coerceAtLeast(320)
        val h = when (mode) {
            OverlayMode.LIVE_SCORE -> barHeightFor(w)
            OverlayMode.FULL_SCORECARD, OverlayMode.BATTING_SCORECARD, OverlayMode.BOWLING_SCORECARD, OverlayMode.INNINGS_SUMMARY -> (w * 9f / 16f).roundToInt().coerceAtLeast(360)
        }
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)

        val activeBattingLogo = if (prefs?.showLogos == false) null else battingLogo
        val activeBowlingLogo = if (prefs?.showLogos == false) null else bowlingLogo

        if (prefs?.overlayLayout == OverlayLayout.BROADCAST_PRO) {
            if (mode == OverlayMode.LIVE_SCORE) ProOverlay.drawLiveBar(canvas, snapshot, w, h, activeBattingLogo, activeBowlingLogo, prefs)
            else ProOverlay.drawPanel(canvas, snapshot, w, h, mode, activeBattingLogo, activeBowlingLogo, prefs)
            return bitmap
        }

        if (prefs?.overlayLayout == OverlayLayout.WORLD_CUP) {
            if (mode == OverlayMode.LIVE_SCORE) WorldCupOverlay.drawLiveBar(canvas, snapshot, w, h, activeBattingLogo, activeBowlingLogo, prefs)
            else WorldCupOverlay.drawPanel(canvas, snapshot, w, h, mode, activeBattingLogo, activeBowlingLogo, prefs)
            return bitmap
        }

        if (prefs?.overlayLayout == OverlayLayout.BROADCAST_BLUE && mode == OverlayMode.LIVE_SCORE) {
            BlueStripOverlay.drawLiveBar(canvas, snapshot, w, h, prefs)
            return bitmap
        }

        if (mode != OverlayMode.LIVE_SCORE) {
            renderInformationPanel(canvas, snapshot, w, h, mode, prefs)
            return bitmap
        }

        renderLiveBar(canvas, snapshot, w, h, activeBattingLogo, activeBowlingLogo, prefs)
        return bitmap
    }

    // ---- Live score bar (broadcast style) ---------------------------------------------------

    internal const val PANEL_DARK = 0xFF0B1630.toInt()
    private const val PANEL_MID = 0xFF132250.toInt()
    private const val PANEL_SCORE = 0xFF1D3F9E.toInt()
    private const val PANEL_LIGHT = 0xFFEEF1F7.toInt()
    internal const val WICKET_RED = 0xFFDC2626.toInt()
    private const val SOFT_WHITE = 0xCCFFFFFF.toInt()
    private const val CREST_BLACK = 0xFF000000.toInt()

    /** How solid the bar's backgrounds are (text and logos stay fully solid). 1 = opaque. */
    private const val BAR_OPACITY = 0.78f

    internal fun translucent(color: Int, opacity: Float = BAR_OPACITY): Int =
        (color and 0x00FFFFFF) or ((opacity.coerceIn(0.1f, 1f) * 255).toInt() shl 24)

    private fun renderLiveBar(
        canvas: Canvas,
        s: OverlaySnapshot,
        w: Int,
        h: Int,
        battingLogo: Bitmap?,
        bowlingLogo: Bitmap?,
        prefs: BroadcastPrefs? = null
    ) {
        val opacity = prefs?.overlayOpacity ?: BAR_OPACITY
        val darkBg = prefs?.overlayBgColor ?: PANEL_DARK
        val accentColor = prefs?.overlayAccentColor ?: ACCENT
        val showThisOver = prefs?.showThisOver ?: true
        val sponsor = prefs?.customSponsorNote

        // Sits close to the bottom edge of the picture, like a broadcast score bug.
        // Same height as the Fox Sports bar (0.6 of the picture height), so the two presets match.
        val box = RectF(w * 0.03f, h * 0.385f, w * 0.97f, h * 0.985f)
        val bw = box.width()
        val bh = box.height()
        val radius = bh * 0.16f
        val padX = bh * 0.14f
        // Slightly bigger than before relative to the bar, so the text stays easy to read on the shorter bar.
        val size = bh * 0.27f

        fun fill(left: Float, right: Float, color: Int) =
            canvas.drawRect(left, box.top, right, box.bottom, Paint().apply { this.color = translucent(color, opacity) })

        val layer = canvas.saveLayer(0f, 0f, w.toFloat(), h.toFloat(), null)

        val crestW = bw * 0.075f
        val leftCrest = box.left
        val rightCrest = box.right - crestW
        fill(leftCrest, leftCrest + crestW, CREST_BLACK)
        fill(rightCrest, box.right, CREST_BLACK)
        val badgeR = minOf(crestW * 0.44f, bh * 0.38f)
        drawBadge(canvas, leftCrest + crestW / 2, box.centerY(), badgeR, s.battingTeam, battingLogo)
        drawBadge(canvas, rightCrest + crestW / 2, box.centerY(), badgeR, s.bowlingTeam, bowlingLogo)

        val scoreW = bw * 0.14f
        val result = s.resultText
        val x1 = leftCrest + crestW
        if (result != null) {
            // Match over: score, then the result across everything else.
            drawScorePanel(canvas, s, x1, x1 + scoreW, box, bh)
            fill(x1 + scoreW, rightCrest, darkBg)
            drawFitted(canvas, result, x1 + scoreW + padX * 1.5f, box.top + bh * 0.62f, rightCrest - x1 - scoreW - padX * 3f,
                size = bh * 0.30f, color = AMBER, bold = true)
        } else {
            val batW = bw * 0.28f
            val midW = bw * 0.20f
            val x2 = x1 + batW
            val x3 = x2 + midW
            val x4 = x3 + scoreW
            fill(x1, x2, darkBg)
            fill(x2, x3, darkBg)
            fill(x4, rightCrest, darkBg)
            canvas.drawLine(x2, box.top + bh * 0.15f, x2, box.bottom - bh * 0.15f, Paint().apply { color = BAR_DIVIDER; strokeWidth = 2f })

            // Batters: strike marker, name, runs (balls).
            s.shownBatters.forEachIndexed { row, b -> GhostText.draw(b.previous) {
                val y = box.top + bh * (0.42f + 0.38f * row)
                val markerW = size * 0.55f
                if (b.onStrike) {
                    val tri = Path().apply {
                        moveTo(x1 + padX, y - size * 0.72f)
                        lineTo(x1 + padX + markerW, y - size * 0.36f)
                        lineTo(x1 + padX, y)
                        close()
                    }
                    canvas.drawPath(tri, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE })
                }
                val right = x2 - padX
                val ballsText = "(${b.balls})"
                val ballsP = paint(size * 0.78f, SOFT_WHITE, false)
                canvas.drawText(ballsText, right - ballsP.measureText(ballsText), y, ballsP)
                val runsRight = right - ballsP.measureText(ballsText) - size * 0.25f
                drawRight(canvas, b.runs.toString(), runsRight, y, size, Color.WHITE, true)
                val nameX = x1 + padX + markerW + size * 0.35f
                val firstName = b.name.trim().split(Regex("\\s+")).firstOrNull().orEmpty().ifBlank { "Batter" }
                drawFitted(canvas, firstName, nameX, y, runsRight - size * 1.2f - nameX, size, Color.WHITE, b.onStrike)
            } }

            // Middle: what is needed, or the run rate in the first innings.
            val cx = (x2 + x3) / 2
            val need = s.requireRuns
            val line1 = need ?: "RUN RATE"
            val line2 = if (need != null) s.requireFrom.orEmpty() else (s.runRateText ?: "")
            drawCentered(canvas, line1, cx, box.top + bh * 0.42f, midW - padX * 2, size,
                if (need != null) Color.WHITE else SOFT_WHITE, need != null)
            drawCentered(canvas, line2, cx, box.top + bh * 0.80f, midW - padX * 2, if (need != null) size * 0.88f else size,
                if (need != null) SOFT_WHITE else Color.WHITE, need == null)

            drawScorePanel(canvas, s, x3, x4, box, bh)

            // Bowler figures and this over.
            val bowlerRight = rightCrest - padX
            s.shownBowler?.let { b -> GhostText.draw(b.previous) {
                val fig = "${b.wickets}-${b.runs} (${b.overs})"
                val figP = paint(size * 0.76f, SOFT_WHITE, true)
                val lineY = box.top + bh * 0.42f
                canvas.drawText(fig, bowlerRight - figP.measureText(fig), lineY, figP)
                val firstName = b.name.trim().substringBefore(' ')
                drawFitted(canvas, firstName, x4 + padX, lineY, bowlerRight - figP.measureText(fig) - size * 0.5f - (x4 + padX), size, Color.WHITE, true)
            } }
            if (showThisOver) {
                val chipR = bh * 0.12f
                val step = chipR * 2.55f
                val room = bowlerRight - (x4 + padX)
                val fit = (room / step).toInt().coerceIn(1, 8)
                val balls = s.thisOver.takeLast(fit)
                balls.forEachIndexed { i, label ->
                    drawBallChip(canvas, x4 + padX + chipR + i * step, box.top + bh * 0.72f, chipR, label)
                }
            }
        }

        // Soft rounded outline: everything outside the rounded rectangle is cleared (anti-aliased).
        val mask = Paint(Paint.ANTI_ALIAS_FLAG).apply { xfermode = PorterDuffXfermode(PorterDuff.Mode.CLEAR) }
        val outside = Path().apply {
            fillType = Path.FillType.INVERSE_EVEN_ODD
            addRoundRect(box, radius, radius, Path.Direction.CW)
        }
        canvas.drawPath(outside, mask)
        canvas.restoreToCount(layer)

        if (!sponsor.isNullOrBlank()) {
            val noteH = h * 0.16f
            val noteBg = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = translucent(accentColor, 0.9f) }
            val noteRect = RectF(box.left, box.top - noteH - 4f, box.right, box.top - 4f)
            canvas.drawRoundRect(noteRect, noteH * 0.3f, noteH * 0.3f, noteBg)
            drawCentered(canvas, sponsor, box.centerX(), noteRect.bottom - noteH * 0.28f, box.width() * 0.95f, noteH * 0.60f, Color.WHITE, true)
        }

        // Free hit tag sits on top of the bar, above the middle panel.
        if (s.isFreeHit && s.resultText == null) {
            val tagH = h * 0.15f
            val tagW = bw * 0.14f
            val cx = box.left + crestW + bw * 0.28f + bw * 0.10f
            val tag = RectF(cx - tagW / 2, box.top - tagH, cx + tagW / 2, box.top)
            canvas.drawRoundRect(tag, tagH * 0.3f, tagH * 0.3f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = AMBER })
            drawCentered(canvas, "FREE HIT", cx, tag.bottom - tagH * 0.27f, tagW * 0.9f, tagH * 0.62f, HEADER_TEXT, true)
        }
    }

    /** The bright score box: "130-5" over the target (chase) or the overs bowled. */
    private fun drawScorePanel(canvas: Canvas, s: OverlaySnapshot, left: Float, right: Float, box: RectF, bh: Float) {
        canvas.drawRect(left, box.top, right, box.bottom, Paint().apply { color = translucent(PANEL_SCORE) })
        val cx = (left + right) / 2
        drawCentered(canvas, "${s.runs}-${s.wickets}", cx, box.top + bh * 0.52f, right - left - bh * 0.2f, bh * 0.36f, Color.WHITE, true)
        val sub = s.target?.let { "Target: $it" } ?: oversText(s)
        drawCentered(canvas, sub, cx, box.top + bh * 0.82f, right - left - bh * 0.2f, bh * 0.19f, SOFT_WHITE, false)
    }

    /** The team's logo in a circle, or a round badge with initials when the team has no logo. */
    internal fun drawBadge(canvas: Canvas, cx: Float, cy: Float, r: Float, team: String, logo: Bitmap?) {
        if (logo != null && !logo.isRecycled && logo.width > 0 && logo.height > 0) {
            val scale = 2f * r / minOf(logo.width, logo.height)
            val matrix = Matrix().apply {
                setScale(scale, scale)
                postTranslate(cx - logo.width * scale / 2f, cy - logo.height * scale / 2f)
            }
            val shader = BitmapShader(logo, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply { setLocalMatrix(matrix) }
            canvas.drawCircle(cx, cy, r, Paint(Paint.ANTI_ALIAS_FLAG).apply { this.shader = shader; isFilterBitmap = true })
            return
        }
        canvas.drawCircle(cx, cy, r, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFF1F2937.toInt() })
        val words = team.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }
        val initials = (if (words.size >= 2) words.take(3).joinToString("") { it.first().toString() } else team.trim().take(3)).uppercase()
        drawCentered(canvas, initials, cx, cy + r * 0.30f, r * 1.55f, r * 0.85f, Color.WHITE, true)
    }

    /** One delivery of this over: white disc with the runs, red for a wicket, ring for a dot ball. */
    internal fun drawBallChip(canvas: Canvas, cx: Float, cy: Float, r: Float, label: String) {
        val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG)
        when (label) {
            "•" -> {
                fillPaint.style = Paint.Style.STROKE
                fillPaint.strokeWidth = r * 0.22f
                fillPaint.color = Color.WHITE
                canvas.drawCircle(cx, cy, r * 0.89f, fillPaint)
                fillPaint.style = Paint.Style.FILL
                canvas.drawCircle(cx, cy, r * 0.28f, fillPaint)
            }
            else -> {
                val (bg, fg) = when (label) {
                    "W" -> WICKET_RED to Color.WHITE
                    "4" -> FOUR_GREEN to Color.WHITE
                    "6" -> AMBER to PANEL_DARK
                    else -> Color.WHITE to PANEL_DARK
                }
                fillPaint.color = bg
                canvas.drawCircle(cx, cy, r, fillPaint)
                drawCentered(canvas, label, cx, cy + r * 0.36f, r * 1.7f, r * 1.1f, fg, true)
            }
        }
    }

    /** Like [drawFitted] but centred on [cx]. */
    private fun drawCentered(canvas: Canvas, text: String, cx: Float, baseline: Float, maxWidth: Float,
                             size: Float, color: Int, bold: Boolean) {
        if (maxWidth <= 0f || text.isEmpty()) return
        val p = paint(size, color, bold)
        val minSize = size * 0.5f
        while (p.measureText(text) > maxWidth && p.textSize > minSize) p.textSize -= 1f
        val shown = TextUtils.ellipsize(text, p, maxWidth, TextUtils.TruncateAt.END).toString()
        canvas.drawText(shown, cx - p.measureText(shown) / 2, baseline, p)
    }

    private fun darkenColor(color: Int, factor: Float = 0.55f): Int {
        val a = Color.alpha(color)
        val r = (Color.red(color) * factor).toInt()
        val g = (Color.green(color) * factor).toInt()
        val b = (Color.blue(color) * factor).toInt()
        return Color.argb(a, r, g, b)
    }

    private fun renderInformationPanel(
        canvas: Canvas,
        snapshot: OverlaySnapshot,
        width: Int,
        height: Int,
        mode: OverlayMode,
        prefs: BroadcastPrefs? = null
    ) {
        val navy = prefs?.scorecardBgColor ?: 0xFF111A35.toInt()
        val opacity = prefs?.scorecardOpacity ?: 0.80f
        val darker = darkenColor(navy, 0.55f)
        val line = 0x44FFFFFF
        val white = Color.WHITE
        val muted = CARD_MUTED
        // The card is a slightly smaller panel with a little camera picture showing on all four sides.
        // Everything below is drawn at full size and scaled down, so the text shrinks with the panel.
        val inset = 0.10f
        val keep = 1f - 2f * inset
        canvas.save()
        canvas.translate(width * inset, height * inset)
        canvas.scale(keep, keep)
        val corner = height * 0.02f
        canvas.clipPath(Path().apply { addRoundRect(RectF(0f, 0f, width.toFloat(), height.toFloat()), corner, corner, Path.Direction.CW) })

        val gradient = LinearGradient(
            0f, 0f, width.toFloat(), height.toFloat(),
            intArrayOf(translucent(navy, opacity), translucent(darker, opacity), translucent(navy, opacity)),
            floatArrayOf(0f, 0.5f, 1f), Shader.TileMode.CLAMP
        )
        val bg = Paint(Paint.ANTI_ALIAS_FLAG).apply { shader = gradient }
        canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), bg)

        val pad = width * 0.045f
        val titleSize = height * 0.052f
        val subtitleSize = height * 0.027f
        val title = when (mode) {
            OverlayMode.BOWLING_SCORECARD -> "BOWLING SCORECARD"
            OverlayMode.INNINGS_SUMMARY -> "MATCH SUMMARY"
            else -> "BATTING SCORECARD"
        }
        canvas.drawText(title, pad, pad + titleSize, paint(titleSize, white, true))
        if (mode == OverlayMode.INNINGS_SUMMARY) {
            canvas.drawText("MATCH OVERVIEW", pad, pad + titleSize + subtitleSize * 1.25f, paint(subtitleSize, muted, false))
        }

        when (mode) {
            OverlayMode.BOWLING_SCORECARD -> drawBowlingCard(canvas, snapshot.bowlingCard, width, height, pad, titleSize, line, prefs)
            OverlayMode.INNINGS_SUMMARY -> drawMatchSummary(canvas, snapshot, width, height, pad, titleSize, line, prefs)
            else -> drawBattingCard(canvas, snapshot.battingCard, width, height, pad, titleSize, line, prefs)
        }
        canvas.restore()
    }

    /** Header labels sit on the light band, so they are dark. [rightAligned] lines them up with right-aligned numbers. */
    private fun drawTableHeader(canvas: Canvas, labels: List<String>, xs: List<Float>, y: Float, size: Float, rightAligned: List<Boolean> = emptyList()) {
        val p = paint(size, HEADER_TEXT, true)
        labels.forEachIndexed { i, label ->
            val x = if (rightAligned.getOrElse(i) { false }) xs[i] - p.measureText(label) else xs[i]
            canvas.drawText(label, x, y, p)
        }
    }

    private fun drawBattingCard(canvas: Canvas, card: InningsCardData?, w: Int, h: Int, pad: Float, title: Float, line: Int, prefs: BroadcastPrefs? = null) {
        if (card == null) return
        val top = pad + title * 1.6f
        val headerH = h * 0.075f
        val rows = card.batting.take(11)
        // Rows stop above the "Yet to bat" line, or above the footer when everyone has batted.
        val hasYetToBat = prefs?.showYetToBat != false && card.yetToBat.isNotEmpty()
        val bottom = when {
            hasYetToBat -> h - pad * 0.6f - h * 0.065f - h * 0.03f
            prefs?.showCardFooter != false -> h - pad * 0.6f - h * 0.05f
            else -> h - pad * 0.5f
        }
        // Normal row height, shrunk only when all 11 batters need to fit (so the last one is not cut off).
        val baseRowH = if (prefs?.scorecardCompactRows == true) h * 0.053f else h * 0.067f
        val rowH = minOf(baseRowH, (bottom - top - headerH) / rows.size.coerceAtLeast(1))
        val headerColor = prefs?.scorecardHeaderColor ?: 0xFFE9EBF0.toInt()
        val nameX = pad
        val dismissalX = w * 0.34f
        val runsR = w * 0.62f
        val ballsR = w * 0.69f
        val foursR = w * 0.76f
        val sixesR = w * 0.84f
        val srR = w - pad
        val small = h * 0.026f
        val xs = listOf(nameX, dismissalX, runsR, ballsR, foursR, sixesR, srR)
        val header = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = headerColor }
        canvas.drawRect(0f, top, w.toFloat(), top + headerH, header)
        drawTableHeader(canvas, listOf("BATTER", "DISMISSAL", "R", "B", "4s", "6s", "SR"), xs, top + headerH * 0.70f, small,
            listOf(false, false, true, true, true, true, true))
        rows.forEachIndexed { i, r ->
            val y = top + headerH + i * rowH
            if (r.notOut) {
                val highlight = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = headerColor }
                canvas.drawRect(0f, y + rowH * 0.05f, w.toFloat(), y + rowH * 0.95f, highlight)
            } else {
                canvas.drawLine(pad, y + rowH, w - pad, y + rowH, Paint().apply { color = line; strokeWidth = 1f })
            }
            val color = if (r.notOut) 0xFF101827.toInt() else Color.WHITE
            val rp = paint(h * 0.031f, color, r.notOut)
            canvas.drawText(r.name.take(22), nameX, y + rowH * 0.70f, rp)
            drawFitted(canvas, r.dismissal, dismissalX, y + rowH * 0.70f, w * 0.24f, h * 0.028f, color, false)
            drawRight(canvas, r.runs.toString(), runsR, y + rowH * 0.70f, h * 0.032f, color, true)
            drawRight(canvas, r.balls.toString(), ballsR, y + rowH * 0.70f, h * 0.030f, color, false)
            drawRight(canvas, r.fours.toString(), foursR, y + rowH * 0.70f, h * 0.030f, color, false)
            drawRight(canvas, r.sixes.toString(), sixesR, y + rowH * 0.70f, h * 0.030f, color, false)
            drawRight(canvas, r.strikeRate, srR, y + rowH * 0.70f, h * 0.030f, color, false)
        }
        if (prefs?.showCardFooter != false) {
            drawCardFooter(canvas, card, w, h, pad)
        }
        if (prefs?.showYetToBat != false && card.yetToBat.isNotEmpty()) {
            drawFitted(canvas, "Yet to bat: ${card.yetToBat.joinToString(", ")}", pad, h - pad * 0.6f - h * 0.065f, w - pad * 2, h * 0.025f, CARD_MUTED, false)
        }
    }

    /** "EXTRAS 0" on the left and "TOTAL 50/2" on the right, along the bottom of the batting and bowling cards. */
    private fun drawCardFooter(canvas: Canvas, card: InningsCardData, w: Int, h: Int, pad: Float) {
        val y = h - pad * 0.6f
        canvas.drawText("EXTRAS  ${card.extras}", pad, y, paint(h * 0.031f, CARD_WHITE, true))
        drawRight(canvas, "TOTAL  ${card.runs}/${card.wickets}", w - pad, y, h * 0.042f, CARD_WHITE, true)
    }

    private fun drawBowlingCard(canvas: Canvas, card: InningsCardData?, w: Int, h: Int, pad: Float, title: Float, line: Int, prefs: BroadcastPrefs? = null) {
        if (card == null) return
        val top = pad + title * 1.6f
        val headerH = h * 0.075f
        val bowlers = card.bowling.take(11)
        val rowH = if (prefs?.scorecardCompactRows == true) minOf(h * 0.065f, (h * 0.86f - top - headerH) / bowlers.size.coerceAtLeast(1)) else minOf(h * 0.082f, (h * 0.86f - top - headerH) / bowlers.size.coerceAtLeast(1))
        val headerColor = prefs?.scorecardHeaderColor ?: 0xFFE9EBF0.toInt()
        // Right edge of each number column. ECON is the widest, so it gets the last slot to itself.
        val edges = listOf(w * 0.60f, w * 0.68f, w * 0.76f, w * 0.84f, w - pad)
        val xs = listOf(pad) + edges
        val header = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = headerColor }
        canvas.drawRect(0f, top, w.toFloat(), top + headerH, header)
        drawTableHeader(canvas, listOf("BOWLER", "O", "M", "R", "W", "ECON"), xs, top + headerH * 0.70f, h * 0.027f,
            listOf(false, true, true, true, true, true))
        bowlers.forEachIndexed { i, r ->
            val y = top + headerH + i * rowH
            canvas.drawLine(pad, y + rowH, w - pad, y + rowH, Paint().apply { color = line; strokeWidth = 1f })
            val baseline = y + rowH * 0.70f
            drawFitted(canvas, r.name, xs[0], baseline, edges[0] - pad - w * 0.07f, h * 0.033f, Color.WHITE, false)
            listOf(r.overs, r.maidens.toString(), r.runs.toString(), r.wickets.toString(), r.economy).forEachIndexed { j, v ->
                drawRight(canvas, v, edges[j], baseline, h * 0.032f, Color.WHITE, j == 3)
            }
        }
        if (prefs?.showCardFooter != false) {
            drawCardFooter(canvas, card, w, h, pad)
        }
    }

    private fun drawMatchSummary(canvas: Canvas, snapshot: OverlaySnapshot, w: Int, h: Int, pad: Float, title: Float, line: Int, prefs: BroadcastPrefs? = null) {
        val cards = snapshot.summaryCards.take(2)
        if (cards.isEmpty()) return
        val footer = snapshot.resultText ?: snapshot.chaseText
        val footerH = if (footer != null) h * 0.09f else 0f
        val gap = h * 0.03f
        val contentTop = pad + title * 2.25f
        val contentBottom = h - pad * 0.6f - footerH
        // Always sized for two innings, so the first innings (one card) uses the same text size and row
        // spacing as the second instead of stretching a single card over the whole height.
        val slots = 2
        val sectionH = (contentBottom - contentTop - gap * (slots - 1)) / slots
        val rows = 3 // best three batters and best three bowlers per team
        val headerColor = prefs?.scorecardHeaderColor ?: 0xFFE9EBF0.toInt()
        cards.forEachIndexed { index, card ->
            val top = contentTop + index * (sectionH + gap)
            val headerH = sectionH * 0.24f
            val band = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = headerColor }
            canvas.drawRect(0f, top, w.toFloat(), top + headerH, band)
            val hp = headerH * 0.58f
            canvas.drawText(card.team, pad, top + headerH * 0.72f, paint(hp, HEADER_TEXT, true))
            drawRight(canvas, "${card.runs}/${card.wickets}  ·  ${card.overs} overs", w - pad, top + headerH * 0.72f, hp, HEADER_TEXT, true)
            val bodyTop = top + headerH
            val bodyRow = (sectionH - headerH) / rows
            // Text keeps the size it had when four rows were shown, so the card looks the same, just roomier.
            val textSize = (sectionH - headerH) / 4f * 0.60f
            val rightX = w * 0.53f
            val valueX = w * 0.48f
            val batters = card.batting.sortedByDescending { it.runs }
            val bowlers = card.bowling.sortedWith(compareByDescending<ScorecardBowlingRow> { it.wickets }.thenBy { it.runs })
            for (i in 0 until rows) {
                val y = bodyTop + (i + 0.72f) * bodyRow
                batters.getOrNull(i)?.let {
                    drawFitted(canvas, it.name, pad, y, w * 0.29f, textSize, Color.WHITE, false)
                    drawRight(canvas, "${it.runs}", valueX, y, textSize, Color.WHITE, true)
                }
                bowlers.getOrNull(i)?.let {
                    drawFitted(canvas, it.name, rightX, y, w * 0.30f, textSize, Color.WHITE, false)
                    drawRight(canvas, "${it.wickets}-${it.runs}", w - pad, y, textSize, Color.WHITE, true)
                }
            }
        }
        footer?.let { drawFitted(canvas, it, pad, h - pad * 0.6f - footerH * 0.2f, w - pad * 2, h * 0.045f, AMBER, true) }
    }

    private fun drawRight(canvas: Canvas, text: String, right: Float, baseline: Float, size: Float, color: Int, bold: Boolean) {
        val p = paint(size, color, bold)
        canvas.drawText(text, right - p.measureText(text), baseline, p)
    }

    private fun paint(size: Float, color: Int, bold: Boolean) = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        this.textSize = size
        this.color = color
        typeface = if (bold) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
        GhostText.style(this)
    }

    /** Draws one line of text that must fit [maxWidth]: it shrinks a little first, then cuts with "…". */
    private fun drawFitted(canvas: Canvas, text: String, x: Float, baseline: Float, maxWidth: Float,
                           size: Float, color: Int, bold: Boolean) {
        if (maxWidth <= 0f) return
        val p = paint(size, color, bold)
        val minSize = size * 0.65f
        while (p.measureText(text) > maxWidth && p.textSize > minSize) p.textSize -= 1f
        val shown = TextUtils.ellipsize(text, p, maxWidth, TextUtils.TruncateAt.END).toString()
        canvas.drawText(shown, x, baseline, p)
    }
}