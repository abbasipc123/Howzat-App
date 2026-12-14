package com.localcricket.app.broadcast

import android.content.Context
import android.graphics.Bitmap
import android.view.View

/**
 * Everything the broadcast code needs from a streaming library, and nothing more.
 *
 * The rest of the app only knows this interface. If RootEncoder is ever replaced or upgraded,
 * only [RootEncoderEngine] has to change.
 *
 * All [Listener] calls arrive on the main thread.
 */
interface StreamEngine {
    var listener: Listener?

    interface Listener {
        /** The server accepted the stream. Video is now going out. */
        fun onConnected()

        /** Connecting failed, or the connection dropped. [reason] is the library's own text. */
        fun onFailed(reason: String)

        /** The server refused the stream key. */
        fun onAuthFailed()

        /** The connection is closed (after [stop], or after a failure was cleaned up). */
        fun onDisconnected()
    }

    /** A camera preview the screen can show. Creating it does not open the camera yet. */
    fun createPreviewView(context: Context): View

    /** The screen is going away. A running stream carries on without a preview. */
    fun detachPreview()

    /** Opens the camera behind the preview as soon as the preview is ready. */
    fun startPreview(quality: StreamQuality)

    /** Sets up the video and audio encoders. False if this phone cannot do it. */
    fun prepare(quality: StreamQuality): Boolean

    /** Starts sending to [url]. The result arrives through [Listener]. */
    fun connect(url: String)

    /** Asks the library to reconnect by itself. False means it will not, so the caller gives up. */
    fun retry(reason: String, delayMs: Long): Boolean

    /** Stops sending. Safe to call at any time, any number of times. */
    fun stop()

    fun switchCamera()

    /** The score graphic, placed at the top or bottom of the video. Null removes it. */
    fun setOverlay(bar: Bitmap?, streamHeight: Int, position: String)

    /** Frees the camera and encoders for good. */
    fun release()
}
