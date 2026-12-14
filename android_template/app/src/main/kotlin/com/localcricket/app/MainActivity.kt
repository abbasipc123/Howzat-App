package com.localcricket.app

import android.graphics.BitmapFactory
import android.util.Base64
import android.content.Context
import android.view.View
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import com.localcricket.app.broadcast.ConfigResult
import com.localcricket.app.broadcast.RootEncoderEngine
import com.localcricket.app.broadcast.StreamEngine
import com.localcricket.app.broadcast.StreamQuality

class MainActivity : FlutterActivity() {
    private lateinit var engine: RootEncoderEngine
    private var eventSink: EventChannel.EventSink? = null
    @Volatile private var activeStreamKey: String = ""

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        engine = RootEncoderEngine(applicationContext)
        engine.listener = object : StreamEngine.Listener {
            override fun onConnected() { runOnUiThread { window.addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON); eventSink?.success(mapOf("status" to "connected")) } }
            override fun onFailed(reason: String) { runOnUiThread { window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON); eventSink?.success(mapOf("status" to "failed", "message" to reason.replace(activeStreamKey, "••••").take(180))); activeStreamKey = "" } }
            override fun onAuthFailed() { runOnUiThread { window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON); eventSink?.success(mapOf("status" to "authFailed", "message" to "The streaming server rejected the stream key.")) } }
            override fun onDisconnected() { runOnUiThread { window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON); activeStreamKey = ""; eventSink?.success(mapOf("status" to "disconnected")) } }
        }
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "howzat/broadcast_events")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { eventSink = events }
                override fun onCancel(arguments: Any?) { eventSink = null }
            })
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "howzat/broadcast")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "startPreview" -> {
                            engine.startPreview(quality(call.argument<String>("quality")))
                            result.success(true)
                        }
                        "startStream" -> {
                            val server = call.argument<String>("serverUrl") ?: ""
                            val key = call.argument<String>("streamKey") ?: ""
                            val q = quality(call.argument<String>("quality"))
                            activeStreamKey = key
                            when (val checked = com.localcricket.app.broadcast.StreamConfig.validate(server, key)) {
                                is ConfigResult.Invalid -> result.error("INVALID_CONFIG", checked.reason, null)
                                is ConfigResult.Valid -> {
                                    if (!engine.prepare(q)) result.error("ENCODER_UNAVAILABLE", "This phone could not prepare the selected video/audio quality.", null)
                                    else { engine.connect(checked.config.fullUrl()); result.success(true) }
                                }
                            }
                        }
                        "stopStream" -> { engine.stop(); activeStreamKey = ""; window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON); result.success(true) }
                        "switchCamera" -> { engine.switchCamera(); result.success(true) }
                        "setOverlay" -> {
                            val encoded = call.argument<String>("png")
                            val height = call.argument<Int>("streamHeight") ?: 720
                            val bitmap = encoded?.let { BitmapFactory.decodeByteArray(Base64.decode(it, Base64.DEFAULT), 0, Base64.decode(it, Base64.DEFAULT).size) }
                            engine.setOverlay(bitmap, height, call.argument<String>("position") ?: "bottom")
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("BROADCAST_ERROR", e.message ?: "Broadcast operation failed.", null)
                }
            }
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "howzat/broadcast_preview", BroadcastPreviewFactory(engine)
        )
    }

    override fun onDestroy() {
        if (::engine.isInitialized) engine.release()
        super.onDestroy()
    }

    private fun quality(value: String?): StreamQuality = when (value) {
        "480p" -> StreamQuality.P480
        "1080p" -> StreamQuality.P1080
        else -> StreamQuality.P720
    }
}

private class BroadcastPreviewFactory(
    private val engine: RootEncoderEngine
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView = BroadcastPreview(context, engine)
}

private class BroadcastPreview(context: Context, private val engine: RootEncoderEngine) : PlatformView {
    private val preview: View = engine.createPreviewView(context)
    override fun getView(): View = preview
    override fun dispose() { engine.detachPreview() }
}
