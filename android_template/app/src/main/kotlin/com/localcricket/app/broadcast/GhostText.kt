package com.localcricket.app.broadcast

import android.graphics.BlurMaskFilter
import android.text.TextPaint

/**
 * Draws the "previous" batter or bowler as soft, blurred text, like TV score graphics do while the
 * next player has not been picked yet. Wrap the drawing of one row in [draw]; every text paint made
 * inside it comes out blurred and a little faded.
 */
internal object GhostText {
    private val flag = ThreadLocal<Boolean>()

    private val active: Boolean get() = flag.get() == true

    fun <T> draw(blurred: Boolean, block: () -> T): T {
        val before = flag.get()
        flag.set(blurred)
        try {
            return block()
        } finally {
            flag.set(before)
        }
    }

    /** Called by each overlay when it makes a text paint. Does nothing outside [draw]. */
    fun style(paint: TextPaint) {
        if (!active) return
        // A light blur only: the name must stay easy to read, just softer than the live players.
        paint.maskFilter = BlurMaskFilter(maxOf(1f, paint.textSize * 0.05f), BlurMaskFilter.Blur.NORMAL)
        paint.alpha = (paint.alpha * 0.92f).toInt()
    }
}
