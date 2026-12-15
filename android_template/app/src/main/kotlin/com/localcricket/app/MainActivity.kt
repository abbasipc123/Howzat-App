package com.localcricket.app

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Rect
import android.view.View
import android.view.WindowManager
import com.localcricket.app.broadcast.BroadcastController
import com.localcricket.app.broadcast.BroadcastPrefs
import com.localcricket.app.broadcast.BroadcastState
import com.localcricket.app.broadcast.ConfigResult
import com.localcricket.app.broadcast.OverlayLayout
import com.localcricket.app.broadcast.OverlayMode
import com.localcricket.app.broadcast.OverlayRenderer
import com.localcricket.app.broadcast.OverlaySnapshot
import com.localcricket.app.broadcast.RootEncoderEngine
import com.localcricket.app.broadcast.StreamConfig
import com.localcricket.app.broadcast.StreamQuality
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.ByteArrayOutputStream
import java.io.File

/**
 * Connects the Flutter screens to the broadcast code of the original app.
 * The controller, engine, settings and every overlay drawing live in the broadcast package.
 */
class MainActivity : FlutterActivity() {
    private lateinit var broadcast: BroadcastController
    private lateinit var prefs: BroadcastPrefs
    private var events: EventChannel.EventSink? = null
    private val logoPaths = HashMap<String, String>()
    private var lastLogos: Map<*, *>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        prefs = BroadcastPrefs(this)
        broadcast = BroadcastController(RootEncoderEngine(applicationContext), prefs)
        broadcast.setQuality(prefs.quality)
        broadcast.logoProvider = { team -> logoPaths[team]?.let { BitmapFactory.decodeFile(it) } }
        broadcast.onChanged = { publishState() }

        val messenger = flutterEngine.dartExecutor.binaryMessenger
        EventChannel(messenger, "howzat/broadcast_events").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
                events = sink
                publishState()
            }

            override fun onCancel(arguments: Any?) {
                events = null
            }
        })
        MethodChannel(messenger, "howzat/broadcast").setMethodCallHandler { call, result ->
            try {
                handle(call, result)
            } catch (e: Exception) {
                result.error("BROADCAST_ERROR", e.message ?: "Broadcast operation failed.", null)
            }
        }
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "howzat/broadcast_preview", BroadcastPreviewFactory(broadcast)
        )
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startPreview" -> broadcast.startPreview()
            "switchCamera" -> broadcast.switchCamera()
            "start" -> {
                val server = call.argument<String>("server").orEmpty()
                val key = call.argument<String>("key").orEmpty()
                when (val checked = StreamConfig.validate(server, key)) {
                    is ConfigResult.Invalid -> {
                        result.success(checked.reason)
                        return
                    }
                    is ConfigResult.Valid -> broadcast.start(checked.config)
                }
            }
            "stop" -> broadcast.stop()
            "dismissError" -> broadcast.dismissError()
            "clearNotice" -> broadcast.clearNotice()
            "setQuality" -> {
                val quality = StreamQuality.entries.firstOrNull { it.name == call.argument<String>("name") }
                if (quality != null) {
                    broadcast.setQuality(quality)
                    prefs.quality = quality
                }
            }
            "setOverlayMode" -> OverlayMode.entries.firstOrNull { it.name == call.argument<String>("name") }
                ?.let(broadcast::changeOverlayMode)
            "updateSnapshot" -> {
                val logos = call.argument<Map<*, *>>("logos").orEmpty()
                if (logos != lastLogos) {
                    lastLogos = logos
                    logoPaths.clear()
                    logos.forEach { (team, path) -> if (team is String && path is String) logoPaths[team] = path }
                    broadcast.refreshOverlay()
                }
                broadcast.updateOverlay(call.argument<Map<*, *>>("snapshot")?.let(OverlaySnapshot::fromMap))
            }

            // ---- Graphics settings and presets ------------------------------------------------
            "getSettings" -> {
                result.success(settings())
                return
            }
            "loadPreset" -> {
                val slot = call.argument<Int>("slot") ?: 0
                if (prefs.isPresetAvailable(slot) && prefs.loadAnyPreset(slot)) {
                    prefs.activePresetSlot = slot
                    broadcast.refreshOverlay()
                } else {
                    // An empty user slot can still be chosen in the customizer, to save into.
                    prefs.activePresetSlot = slot
                }
                result.success(settings())
                return
            }
            "applyLayout" -> {
                OverlayLayout.entries.firstOrNull { it.name == call.argument<String>("name") }?.let {
                    prefs.overlayLayout = it
                    prefs.applyLayoutColours(it)
                }
                broadcast.refreshOverlay()
                result.success(settings())
                return
            }
            "applyGraphics" -> {
                prefs.applyGraphicsSettings(call.argument<Map<*, *>>("values").orEmpty())
                broadcast.refreshOverlay()
                result.success(settings())
                return
            }
            "savePreset" -> {
                prefs.applyGraphicsSettings(call.argument<Map<*, *>>("values").orEmpty())
                prefs.savePreset(call.argument<Int>("slot") ?: 1)
                broadcast.refreshOverlay()
                result.success(settings())
                return
            }
            "renderPreview" -> {
                result.success(renderPreview(call))
                return
            }
            else -> {
                result.notImplemented()
                return
            }
        }
        result.success(null)
    }

    private fun settings(): Map<String, Any?> = mapOf(
        "values" to prefs.exportGraphicsSettings(),
        "activePresetSlot" to prefs.activePresetSlot,
        "savedSlots" to (1..3).filter { prefs.isPresetSaved(it) },
        "serverUrl" to prefs.serverUrl,
        "platform" to prefs.platform.name,
        "quality" to broadcast.quality.name
    )

    /** A 1280x720 picture of the overlay over black (or the uploaded ground), for the customizer. */
    private fun renderPreview(call: MethodCall): ByteArray? {
        val snapshot = call.argument<Map<*, *>>("snapshot")?.let(OverlaySnapshot::fromMap) ?: return null
        prefs.applyGraphicsSettings(call.argument<Map<*, *>>("values").orEmpty())
        val mode = OverlayMode.entries.firstOrNull { it.name == call.argument<String>("mode") } ?: OverlayMode.LIVE_SCORE
        val previous = OverlayMode.entries.firstOrNull { it.name == call.argument<String>("previousMode") }
        val progress = (call.argument<Double>("progress") ?: 1.0).toFloat()

        val w = 1280
        val h = 720
        val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(out)
        val ground = call.argument<String>("ground")?.takeIf { File(it).canRead() }?.let { BitmapFactory.decodeFile(it) }
        if (ground != null) canvas.drawBitmap(ground, null, Rect(0, 0, w, h), null) else canvas.drawColor(Color.BLACK)

        if (mode == OverlayMode.LIVE_SCORE && (previous == null || previous == OverlayMode.LIVE_SCORE || progress >= 1f)) {
            val bar = OverlayRenderer.render(snapshot, w, OverlayMode.LIVE_SCORE, null, null, prefs)
            canvas.drawBitmap(bar, (w - bar.width) / 2f, (h - bar.height).toFloat(), null)
        } else {
            val panel = OverlayRenderer.render(snapshot, w, mode, null, null, prefs, previous, progress)
            canvas.drawBitmap(panel, null, Rect(0, 0, w, h), null)
        }
        val bytes = ByteArrayOutputStream()
        out.compress(Bitmap.CompressFormat.PNG, 100, bytes)
        return bytes.toByteArray()
    }

    private fun publishState() {
        // Keep the screen awake while live, on every screen, so the camera is not taken away.
        if (broadcast.isActive) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

        val state = broadcast.state
        val failed = state as? BroadcastState.Failed
        events?.success(
            mapOf(
                "state" to when (state) {
                    BroadcastState.Idle -> "idle"
                    BroadcastState.Preparing -> "preparing"
                    BroadcastState.Connecting -> "connecting"
                    BroadcastState.Live -> "live"
                    BroadcastState.Stopping -> "stopping"
                    is BroadcastState.Failed -> "failed"
                },
                "error" to failed?.error?.message,
                "detail" to failed?.detail,
                "reconnecting" to broadcast.reconnecting,
                "liveSince" to broadcast.liveSinceMillis,
                "notice" to broadcast.notice,
                "quality" to broadcast.quality.name,
                "overlayMode" to broadcast.overlayMode.name
            )
        )
    }

    override fun onStop() {
        super.onStop()
        if (::broadcast.isInitialized) broadcast.onAppStopped()
    }

    override fun onDestroy() {
        if (::broadcast.isInitialized) {
            broadcast.onChanged = null
            broadcast.release()
        }
        super.onDestroy()
    }
}

private class BroadcastPreviewFactory(
    private val controller: BroadcastController
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    /** Only the newest preview may detach the camera; an older one can be disposed late. */
    private var newest: Any? = null

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val view: View = controller.createPreviewView(context)
        newest = view
        return object : PlatformView {
            override fun getView(): View = view
            override fun dispose() {
                if (newest === view) {
                    newest = null
                    controller.detachPreview()
                }
            }
        }
    }
}
