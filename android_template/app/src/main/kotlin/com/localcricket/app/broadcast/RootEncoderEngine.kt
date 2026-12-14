package com.localcricket.app.broadcast

import android.content.Context
import android.graphics.Bitmap
import android.util.Log
import android.view.SurfaceHolder
import android.view.View
import com.pedro.common.ConnectChecker
import com.pedro.encoder.input.gl.render.filters.`object`.ImageObjectFilterRender
import com.pedro.encoder.input.video.CameraHelper
import com.pedro.library.rtmp.RtmpCamera2
import com.pedro.library.view.OpenGlView

/**
 * The only class that talks to RootEncoder (RtmpCamera2 over an OpenGlView).
 *
 * Preview and stream share one camera. When the broadcast screen is closed during a live
 * stream, the picture moves to a hidden renderer so the stream keeps going, and moves back
 * when the screen returns. RootEncoder cannot be tested without a phone, so this class is
 * kept small and does nothing clever.
 */
class RootEncoderEngine(context: Context) : StreamEngine {

    private val appContext = context.applicationContext
    override var listener: StreamEngine.Listener? = null

    private var camera: RtmpCamera2? = null
    private var view: OpenGlView? = null
    private var surfaceReady = false
    private var wantedPreview: StreamQuality? = null
    private var streaming = false
    private var headless = false

    private var filter: ImageObjectFilterRender? = null
    private var shownBar = false
    private var surfaceWasLost = false
    private var bar: Bitmap? = null
    private var barStreamHeight = 0
    private var barPosition = "bottom"

    private val connectChecker = object : ConnectChecker {
        override fun onConnectionStarted(url: String) {}
        override fun onConnectionSuccess() { listener?.onConnected() }
        override fun onConnectionFailed(reason: String) { listener?.onFailed(reason) }
        override fun onDisconnect() { listener?.onDisconnected() }
        override fun onAuthError() { listener?.onAuthFailed() }
        override fun onAuthSuccess() {}
    }

    override fun createPreviewView(context: Context): View {
        val v = OpenGlView(context)
        view = v
        surfaceReady = false
        // If a stream was kept alive without a screen, the camera already exists. It is moved
        // onto this view in surfaceChanged below, once the view has a surface to draw on.
        if (camera == null) camera = RtmpCamera2(v, connectChecker)
        v.holder.addCallback(object : SurfaceHolder.Callback {
            override fun surfaceCreated(holder: SurfaceHolder) {}

            override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
                if (view !== v) return
                surfaceReady = true
                if (headless) {
                    headless = false
                    runCatching { camera?.replaceView(v) }
                    attachFilter()
                }
                startPreviewIfWanted()
                // The app came back (Home, screen off and on): the picture surface is new and the
                // renderer behind it started again without our filter. Attach a fresh one a moment
                // after the camera is running, then the bar is put on it below.
                if (surfaceWasLost) {
                    surfaceWasLost = false
                    v.postDelayed({ if (view === v && !headless) attachFilter() }, REATTACH_DELAY_MS)
                }
                // A new camera starts its renderer a moment after the surface appears and wipes any
                // picture set before that. Put the score bar on again once it is running.
                for (delay in REAPPLY_DELAYS_MS) v.postDelayed({ if (view === v) applyBar() }, delay)
            }

            // RootEncoder's own view shuts its renderer down when its surface goes. If a stream
            // is running, hand the picture to the hidden renderer right away.
            override fun surfaceDestroyed(holder: SurfaceHolder) {
                if (view !== v) return
                surfaceReady = false
                surfaceWasLost = true
                if (streaming) goHeadless() else runCatching { camera?.stopPreview() }
            }
        })
        if (!headless) attachFilter()
        return v
    }

    override fun detachPreview() {
        if (streaming) {
            goHeadless()
        } else {
            runCatching { camera?.stopPreview() }
            camera = null
            filter = null
        }
        view = null
        surfaceReady = false
    }

    /** Moves the picture to a hidden renderer so a running stream survives losing its screen. */
    private fun goHeadless() {
        val cam = camera ?: return
        if (headless) return
        headless = true
        runCatching { cam.replaceView(appContext) }
        attachFilter()
    }

    override fun startPreview(quality: StreamQuality) {
        wantedPreview = quality
        startPreviewIfWanted()
    }

    private fun startPreviewIfWanted() {
        val cam = camera ?: return
        val q = wantedPreview ?: return
        if (!surfaceReady || cam.isOnPreview) return
        runCatching { cam.startPreview(CameraHelper.Facing.BACK, q.width, q.height, q.fps, rotation()) }
    }

    override fun prepare(quality: StreamQuality): Boolean {
        val cam = camera ?: return false
        return try {
            val video = cam.prepareVideo(quality.width, quality.height, quality.fps, quality.videoBitrateKbps * 1000, rotation())
            val audio = cam.prepareAudio(AUDIO_BITRATE, AUDIO_SAMPLE_RATE, true)
            video && audio
        } catch (_: Exception) {
            false
        }
    }

    override fun connect(url: String) {
        val cam = camera ?: run { listener?.onFailed("No camera"); return }
        streaming = true
        cam.getStreamClient().setReTries(MAX_RETRIES)
        cam.startStream(url)
    }

    override fun retry(reason: String, delayMs: Long): Boolean {
        val cam = camera ?: return false
        return try { cam.getStreamClient().reTry(delayMs, reason) } catch (_: Exception) { false }
    }

    override fun stop() {
        val cam = camera
        if (cam != null && streaming) runCatching { cam.stopStream() }
        streaming = false
        if (headless) {
            // Nobody is looking at the screen any more, so the camera can be let go too.
            runCatching { cam?.stopCamera() }
            camera = null
            filter = null
            headless = false
        }
    }

    override fun switchCamera() {
        runCatching { camera?.switchCamera() }
    }

    override fun setOverlay(bar: Bitmap?, streamHeight: Int, position: String) {
        this.bar = bar
        this.barStreamHeight = streamHeight
        this.barPosition = if (position == "top") "top" else "bottom"
        applyBar()
    }

    override fun release() {
        stop()
        runCatching { camera?.stopPreview() }
        camera = null
        filter = null
        view = null
        surfaceReady = false
        wantedPreview = null
    }

    // ---- Overlay ----------------------------------------------------------------------------

    /** Each renderer gets its own fresh filter, so no old graphics state is carried over. */
    private fun attachFilter() {
        val cam = camera ?: return
        val f = ImageObjectFilterRender()
        filter = f
        shownBar = false
        runCatching { cam.glInterface.setFilter(f) }.onFailure { Log.w(TAG, "setFilter failed", it) }
        applyBar()
    }

    /**
     * The filter is attached once and never removed. Removing it (clearFilters) right after
     * attaching it could leave the bar permanently invisible, so "no bar" is shown as a
     * fully transparent picture instead.
     */
    private fun applyBar() {
        val f = filter ?: return
        val picture = bar
        if (picture == null) {
            if (shownBar) {
                runCatching {
                    f.setImage(Bitmap.createBitmap(2, 2, Bitmap.Config.ARGB_8888))
                    f.setScale(1f, 1f)
                    f.setPosition(0f, 0f)
                }
                shownBar = false
            }
            return
        }
        if (barStreamHeight <= 0) return
        runCatching {
            // The filter recycles (destroys) any picture it was given when it is replaced or set
            // again, so it gets its own copy. Our own [bar] must stay usable for the next camera.
            val copy = picture.copy(Bitmap.Config.ARGB_8888, false) ?: return
            f.setImage(copy)
            val percent = picture.height * 100f / barStreamHeight
            f.setScale(100f, percent)
            f.setPosition(0f, if (barPosition == "top") 0f else 100f - percent)
            shownBar = true
        }.onFailure { Log.w(TAG, "overlay failed", it) }
    }

    /** The broadcast screen is locked to landscape, which is rotation 0 for RootEncoder. */
    private fun rotation(): Int = 0

    private companion object {
        const val AUDIO_BITRATE = 128 * 1000
        const val AUDIO_SAMPLE_RATE = 44100
        const val MAX_RETRIES = 5
        const val TAG = "LCOverlay"
        const val REATTACH_DELAY_MS = 300L
        val REAPPLY_DELAYS_MS = longArrayOf(500L, 1500L)
    }
}