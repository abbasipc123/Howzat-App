package com.localcricket.app.broadcast

import android.os.Handler
import android.os.Looper
import android.view.Choreographer
import kotlin.jvm.JvmName
import kotlin.properties.Delegates

/** Runs [block] after a delay and returns a function that cancels it. */
typealias Scheduler = (delayMs: Long, block: () -> Unit) -> (() -> Unit)

/** The normal scheduler: the app's main thread. Tests pass their own. */
fun mainThreadScheduler(): Scheduler {
    val handler = Handler(Looper.getMainLooper())
    return { delayMs, block ->
        val runnable = Runnable { block() }
        handler.postDelayed(runnable, delayMs)
        val cancel: () -> Unit = { handler.removeCallbacks(runnable) }
        cancel
    }
}

/**
 * Runs the broadcast. The screen asks it to start and stop and reads its state; it never touches
 * scoring. Whatever goes wrong here ends up as a [BroadcastState.Failed] message and nothing else.
 *
 * Everything here runs on the main thread.
 */
class BroadcastController(
    private val engine: StreamEngine,
    private val broadcastPrefs: BroadcastPrefs? = null,
    private val schedule: Scheduler = mainThreadScheduler(),
    private val clock: () -> Long = { System.currentTimeMillis() }
) : StreamEngine.Listener {

    var state: BroadcastState by observed(BroadcastState.Idle)
        private set

    /** True while the library is trying to get the connection back. The state stays Connecting or Live. */
    var reconnecting: Boolean by observed(false)
        private set

    var quality: StreamQuality by observed(StreamQuality.P720)
        private set

    /** When the stream first went live, in clock milliseconds. Null when not live. */
    var liveSinceMillis: Long? by observed<Long?>(null)
        private set

    /** A short message for the scorer, e.g. why the stream stopped by itself. Cleared by the screen. */
    var notice: String? by observed<String?>(null)
        private set

    /** Called after any of the properties above changes, so the Flutter screens can redraw. */
    var onChanged: (() -> Unit)? = null

    private fun <T> observed(initial: T) = Delegates.observable(initial) { _, old, new ->
        if (old != new) onChanged?.invoke()
    }

    val isActive: Boolean get() = BroadcastReducer.isActive(state)

    private var config: StreamConfig? = null
    private var lastSnapshot: OverlaySnapshot? = null

    /** Looks up a team's saved logo by team name. Set by the app; null or a null result means "no logo". */
    var logoProvider: ((String) -> android.graphics.Bitmap?)? = null
    var overlayMode: OverlayMode by observed(OverlayMode.LIVE_SCORE)
        private set
    private var prevOverlayMode: OverlayMode? = null
    private var transitionProgress: Float = 1.0f

    // Moving between graphics: both pictures are drawn once, then each screen frame only moves them.
    private var frameCallback: Choreographer.FrameCallback? = null
    private var transitionStartNanos = 0L
    private var staticBitmap: android.graphics.Bitmap? = null
    private var staticMode: OverlayMode? = null
    private var transitionFrom: android.graphics.Bitmap? = null
    private var transitionTo: android.graphics.Bitmap? = null
    private var frameBuffer: android.graphics.Bitmap? = null
    private val logoCache = HashMap<String, android.graphics.Bitmap?>()
    private val isAnimating: Boolean get() = frameCallback != null
    private var cancelConnectTimeout: (() -> Unit)? = null
    private var cancelStopFallback: (() -> Unit)? = null

    init {
        engine.listener = this
    }

    // ---- What the screen calls ---------------------------------------------------------------

    fun createPreviewView(context: android.content.Context) = engine.createPreviewView(context)

    fun detachPreview() = engine.detachPreview()

    fun startPreview() = engine.startPreview(quality)

    fun switchCamera() = engine.switchCamera()

    fun clearNotice() { notice = null }

    /** Redraws the graphics with the current look settings (after a scoreboard preset is chosen). */
    fun refreshOverlay() {
        invalidateOverlayCaches()
        renderOverlay()
    }

    fun changeOverlayMode(mode: OverlayMode) {
        if (overlayMode == mode) return
        // Changed again while moving: what was moving in becomes the picture that moves out.
        if (isAnimating) {
            staticBitmap = transitionTo
            staticMode = overlayMode
        }
        stopTransitionFrames()
        prevOverlayMode = overlayMode
        overlayMode = mode
        startModeTransitionAnimation()
    }

    private fun startModeTransitionAnimation() {
        val snapshot = lastSnapshot
        val from = prevOverlayMode
        if (snapshot == null || from == null) {
            finishTransition()
            return
        }
        val prepared = try {
            prepareTransitionPictures(snapshot, from)
            true
        } catch (_: Exception) {
            false
        }
        if (!prepared) {
            finishTransition()
            return
        }
        transitionProgress = 0f
        transitionStartNanos = 0L
        val choreographer = Choreographer.getInstance()
        val callback = object : Choreographer.FrameCallback {
            override fun doFrame(frameTimeNanos: Long) {
                if (frameCallback !== this) return
                // Time, not frame count, decides how far along we are, so a slow frame never
                // makes the whole move take longer.
                if (transitionStartNanos == 0L) transitionStartNanos = frameTimeNanos
                val elapsedMs = (frameTimeNanos - transitionStartNanos) / 1_000_000f
                transitionProgress = (elapsedMs / TRANSITION_MS).coerceIn(0f, 1f)
                if (transitionProgress >= 1f) {
                    finishTransition()
                } else {
                    renderOverlay()
                    choreographer.postFrameCallback(this)
                }
            }
        }
        frameCallback = callback
        choreographer.postFrameCallback(callback)
    }

    private fun finishTransition() {
        stopTransitionFrames()
        prevOverlayMode = null
        transitionProgress = 1f
        // The finished picture is already drawn; show it without drawing it again.
        transitionTo?.let {
            staticBitmap = it
            staticMode = overlayMode
        }
        transitionFrom = null
        transitionTo = null
        renderOverlay()
    }

    private fun stopTransitionFrames() {
        frameCallback?.let { Choreographer.getInstance().removeFrameCallback(it) }
        frameCallback = null
    }

    private fun invalidateOverlayCaches() {
        staticBitmap = null
        staticMode = null
        transitionFrom = null
        transitionTo = null
        logoCache.clear()
    }

    /** Quality can only change while nothing is running. */
    @JvmName("setStreamQuality")
    fun setQuality(newQuality: StreamQuality) {
        if (isActive || newQuality == quality) return
        quality = newQuality
        engine.startPreview(newQuality)
        invalidateOverlayCaches()
        renderOverlay()
    }

    /** Called whenever the score changes. Does nothing for a snapshot identical to the last one. */
    fun updateOverlay(snapshot: OverlaySnapshot?) {
        if (snapshot == lastSnapshot) return
        lastSnapshot = snapshot
        invalidateOverlayCaches()
        renderOverlay()
    }

    fun start(newConfig: StreamConfig) {
        if (state != BroadcastState.Idle && state !is BroadcastState.Failed) return
        config = newConfig
        notice = null
        dispatch(BroadcastEvent.StartRequested)

        if (!prepareWithFallback()) {
            fail(BroadcastError.ENCODER, null)
            return
        }
        dispatch(BroadcastEvent.Prepared)
        renderOverlay()
        engine.connect(newConfig.fullUrl())
        armConnectTimeout()
    }

    fun stop() {
        if (!isActive || state == BroadcastState.Stopping) return
        dispatch(BroadcastEvent.StopRequested)
        cancelTimers()
        reconnecting = false
        liveSinceMillis = null
        // The library normally confirms with onDisconnected. If it never does, do not stay stuck.
        cancelStopFallback = schedule(STOP_FALLBACK_MS) { dispatch(BroadcastEvent.Stopped) }
        engine.stop()
    }

    fun dismissError() = dispatch(BroadcastEvent.Dismissed)

    /** The app left the screen. Android takes the camera away from background apps, so end cleanly. */
    fun onAppStopped() {
        if (isActive && state != BroadcastState.Stopping) {
            notice = "The broadcast stopped because the app was sent to the background."
            stop()
        }
    }

    fun release() {
        stopTransitionFrames()
        cancelTimers()
        cancelStopFallback?.invoke()
        cancelStopFallback = null
        engine.release()
        state = BroadcastState.Idle
        reconnecting = false
        liveSinceMillis = null
    }

    // ---- What the engine calls ---------------------------------------------------------------

    override fun onConnected() {
        cancelConnectTimeout?.invoke()
        cancelConnectTimeout = null
        reconnecting = false
        if (state == BroadcastState.Connecting) {
            dispatch(BroadcastEvent.Connected)
            if (state == BroadcastState.Live) liveSinceMillis = clock()
        }
    }

    override fun onFailed(reason: String) {
        // Late messages after we stopped or already failed are ignored.
        if (state != BroadcastState.Connecting && state != BroadcastState.Live) return
        cancelConnectTimeout?.invoke()
        cancelConnectTimeout = null
        if (engine.retry(reason, RETRY_DELAY_MS)) {
            reconnecting = true
            if (state == BroadcastState.Connecting) armConnectTimeout()
        } else {
            val error = if (state == BroadcastState.Live) BroadcastError.LOST else BroadcastError.CONNECTION
            fail(error, reason)
        }
    }

    override fun onAuthFailed() {
        if (state != BroadcastState.Connecting && state != BroadcastState.Live) return
        fail(BroadcastError.AUTH, null)
    }

    override fun onDisconnected() {
        cancelStopFallback?.invoke()
        cancelStopFallback = null
        dispatch(BroadcastEvent.Stopped)
    }

    // ---- Inside ------------------------------------------------------------------------------

    private fun dispatch(event: BroadcastEvent) {
        state = BroadcastReducer.reduce(state, event)
    }

    private fun fail(error: BroadcastError, detail: String?) {
        cancelTimers()
        reconnecting = false
        liveSinceMillis = null
        val safeDetail = detail?.let { config?.scrub(it) ?: it }
        dispatch(BroadcastEvent.Failed(error, safeDetail))
        if (state is BroadcastState.Failed) engine.stop()
    }

    /** Tries the chosen quality, then each lower one, because some phones cannot encode 1080p. */
    private fun prepareWithFallback(): Boolean {
        val choices = StreamQuality.entries.filter { it.height <= quality.height }.sortedByDescending { it.height }
        for (choice in choices) {
            if (engine.prepare(choice)) {
                if (choice != quality) {
                    quality = choice
                    notice = "This phone could not use the chosen quality, so ${choice.label.substringBefore(" ·")} is being used."
                }
                return true
            }
        }
        return false
    }

    private fun armConnectTimeout() {
        cancelConnectTimeout?.invoke()
        cancelConnectTimeout = schedule(CONNECT_TIMEOUT_MS) {
            if (state == BroadcastState.Connecting) fail(BroadcastError.CONNECTION, "No answer from the server.")
        }
    }

    private fun cancelTimers() {
        cancelConnectTimeout?.invoke()
        cancelConnectTimeout = null
    }

    private fun renderOverlay() {
        val snapshot = lastSnapshot
        val bar = snapshot?.let {
            try {
                if (isAnimating) transitionFrame(it) else staticPicture(it)
            } catch (_: Exception) { null }
        }
        engine.setOverlay(bar, quality.height)
    }

    private fun logoFor(team: String): android.graphics.Bitmap? {
        if (logoCache.containsKey(team)) return logoCache[team]
        val found = runCatching { logoProvider?.invoke(team) }.getOrNull()
        logoCache[team] = found
        return found
    }

    /** The graphic for the current mode, drawn once and kept until the score or settings change. */
    private fun staticPicture(snapshot: OverlaySnapshot): android.graphics.Bitmap {
        staticBitmap?.let { if (staticMode == overlayMode && !it.isRecycled) return it }
        val picture = drawSingle(snapshot, overlayMode)
        staticBitmap = picture
        staticMode = overlayMode
        return picture
    }

    private fun drawSingle(snapshot: OverlaySnapshot, mode: OverlayMode): android.graphics.Bitmap =
        OverlayRenderer.renderSingle(
            snapshot = snapshot,
            streamWidth = quality.width,
            mode = mode,
            battingLogo = logoFor(snapshot.battingTeam),
            bowlingLogo = logoFor(snapshot.bowlingTeam),
            prefs = broadcastPrefs
        )

    /** Draws the leaving and the arriving graphic once, for the whole move. */
    private fun prepareTransitionPictures(snapshot: OverlaySnapshot, from: OverlayMode) {
        val leaving = staticBitmap?.takeIf { staticMode == from && !it.isRecycled } ?: drawSingle(snapshot, from)
        transitionFrom = leaving
        transitionTo = drawSingle(snapshot, overlayMode)
    }

    private fun transitionFrame(snapshot: OverlaySnapshot): android.graphics.Bitmap {
        val from = prevOverlayMode ?: return staticPicture(snapshot)
        if (transitionFrom == null || transitionTo == null) prepareTransitionPictures(snapshot, from)
        val frame = OverlayRenderer.composeTransition(
            prevBmp = transitionFrom!!,
            currBmp = transitionTo!!,
            prevMode = from,
            mode = overlayMode,
            progress = transitionProgress,
            streamWidth = quality.width,
            reuse = frameBuffer
        )
        frameBuffer = frame
        return frame
    }

    companion object {
        const val CONNECT_TIMEOUT_MS = 25_000L
        const val RETRY_DELAY_MS = 2_500L
        const val STOP_FALLBACK_MS = 3_000L

        /** How long a move between graphics takes. Lower is faster. */
        const val TRANSITION_MS = 420L
    }
}
