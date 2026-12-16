package com.localcricket.app.broadcast

/** "04:07" under an hour, "1:04:07" after. Never negative. */
fun elapsedText(millis: Long): String {
    val total = (millis / 1000).coerceAtLeast(0)
    val h = total / 3600
    val m = (total % 3600) / 60
    val s = total % 60
    return if (h > 0) "%d:%02d:%02d".format(h, m, s) else "%02d:%02d".format(m, s)
}

/** One short word for the status chip over the camera picture. */
fun statusLabel(state: BroadcastState, reconnecting: Boolean): String = when {
    reconnecting -> "RECONNECTING"
    state == BroadcastState.Live -> "LIVE"
    state == BroadcastState.Preparing || state == BroadcastState.Connecting -> "CONNECTING"
    state == BroadcastState.Stopping -> "STOPPING"
    state is BroadcastState.Failed -> "OFFLINE"
    else -> "PREVIEW"
}
