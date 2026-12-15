package com.localcricket.app.broadcast

/** Why a broadcast stopped working. Each one has a message the scorer can understand. */
enum class BroadcastError(val message: String) {
    PERMISSION("Camera and microphone permission are needed to go live."),
    CONFIG("The stream settings are not valid."),
    ENCODER("This phone could not start the video or audio encoder."),
    CONNECTION("Could not connect to the streaming server. Check your internet."),
    AUTH("The server refused the stream key. Check the key and that live streaming is enabled."),
    LOST("The connection was lost.")
}

/** Where the broadcast is right now. Scoring does not depend on any of these. */
sealed interface BroadcastState {
    data object Idle : BroadcastState
    data object Preparing : BroadcastState
    data object Connecting : BroadcastState
    data object Live : BroadcastState
    data object Stopping : BroadcastState
    data class Failed(val error: BroadcastError, val detail: String? = null) : BroadcastState
}

/** Things that happen to the broadcast. */
sealed interface BroadcastEvent {
    data object StartRequested : BroadcastEvent
    data object Prepared : BroadcastEvent
    data object Connected : BroadcastEvent
    data class Failed(val error: BroadcastError, val detail: String? = null) : BroadcastEvent
    data object StopRequested : BroadcastEvent
    data object Stopped : BroadcastEvent
    data object Dismissed : BroadcastEvent
}

/**
 * The only place that decides which state comes next. An event that makes no sense in the
 * current state is ignored, so a late callback from the network can never put the screen
 * into a wrong state.
 */
object BroadcastReducer {
    fun reduce(state: BroadcastState, event: BroadcastEvent): BroadcastState = when (event) {
        BroadcastEvent.StartRequested ->
            if (state is BroadcastState.Idle || state is BroadcastState.Failed) BroadcastState.Preparing else state

        BroadcastEvent.Prepared ->
            if (state is BroadcastState.Preparing) BroadcastState.Connecting else state

        BroadcastEvent.Connected ->
            if (state is BroadcastState.Connecting) BroadcastState.Live else state

        is BroadcastEvent.Failed -> when (state) {
            BroadcastState.Idle, BroadcastState.Stopping, is BroadcastState.Failed -> state
            else -> BroadcastState.Failed(event.error, event.detail)
        }

        // Stopping while idle or failed is harmless: stay as we are.
        BroadcastEvent.StopRequested -> when (state) {
            BroadcastState.Preparing, BroadcastState.Connecting, BroadcastState.Live -> BroadcastState.Stopping
            else -> state
        }

        BroadcastEvent.Stopped ->
            if (state is BroadcastState.Stopping) BroadcastState.Idle else state

        BroadcastEvent.Dismissed ->
            if (state is BroadcastState.Failed) BroadcastState.Idle else state
    }

    /** True while the camera and encoder are in use. */
    fun isActive(state: BroadcastState): Boolean =
        state is BroadcastState.Preparing || state is BroadcastState.Connecting ||
            state is BroadcastState.Live || state is BroadcastState.Stopping
}
