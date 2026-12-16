package com.localcricket.app.broadcast

/** Video quality choices. 720p at 30 frames a second is a safe default for most phones. */
enum class StreamQuality(val label: String, val width: Int, val height: Int, val fps: Int, val videoBitrateKbps: Int) {
    P480("480p · saves data", 854, 480, 30, 1200),
    P720("720p · recommended", 1280, 720, 30, 2500),
    P1080("1080p · needs a strong phone", 1920, 1080, 30, 4500)
}

/** Where the stream goes. Each platform has its own default server address. */
enum class StreamPlatform(val label: String, val defaultServer: String?) {
    YOUTUBE("YouTube", StreamConfig.YOUTUBE_RTMPS),
    FACEBOOK("Facebook", StreamConfig.FACEBOOK_RTMPS),
    CUSTOM("Other (RTMP)", null)
}

/** What [StreamConfig.validate] returns: either a usable config or a plain-English reason. */
sealed interface ConfigResult {
    data class Valid(val config: StreamConfig) : ConfigResult
    data class Invalid(val reason: String) : ConfigResult
}

/**
 * Where to stream to: the server address plus the secret stream key.
 *
 * This is a normal class (not a data class) on purpose: a data class prints every field in
 * toString(), which would put the stream key into logs. Here toString() hides the key.
 */
class StreamConfig private constructor(
    val serverUrl: String,
    private val streamKey: String
) {
    /** The full address to connect to: server + "/" + key. Only pass this to the streaming library. */
    fun fullUrl(): String = "$serverUrl/$streamKey"

    /** Safe to show on screen or write to a log, e.g. "rtmps://a.rtmps.youtube.com:443/live2/••••abcd". */
    fun redacted(): String = "$serverUrl/${maskKey(streamKey)}"


    /** Removes this config's stream key from [text], so the text can be shown or logged. */
    fun scrub(text: String): String = Companion.scrub(text, streamKey)

    override fun toString(): String = "StreamConfig(${redacted()})"

    companion object {
        /** YouTube's secure ingest address. The user can change it in the app. */
        const val YOUTUBE_RTMPS = "rtmps://a.rtmps.youtube.com:443/live2"
        const val YOUTUBE_RTMP = "rtmp://a.rtmp.youtube.com/live2"

        /** Facebook only accepts the secure address. Its stream keys are single-use. */
        const val FACEBOOK_RTMPS = "rtmps://live-api-s.facebook.com:443/rtmp"

        fun validate(serverUrl: String, streamKey: String): ConfigResult {
            val server = serverUrl.trim().trimEnd('/')
            val key = streamKey.trim()

            if (!(server.startsWith("rtmp://") || server.startsWith("rtmps://"))) {
                return ConfigResult.Invalid("The server address must start with rtmp:// or rtmps://")
            }
            val host = server.substringAfter("://").substringBefore("/").substringBefore(":")
            if (host.isBlank() || host.any { it.isWhitespace() } || !host.contains('.')) {
                return ConfigResult.Invalid("The server address does not look right.")
            }
            if (server.any { it.isWhitespace() }) {
                return ConfigResult.Invalid("The server address cannot contain spaces.")
            }
            if (key.isEmpty()) return ConfigResult.Invalid("Enter your stream key.")
            if (key.any { it.isWhitespace() || it == '/' }) {
                return ConfigResult.Invalid("The stream key cannot contain spaces or slashes. Copy it again from the streaming site.")
            }
            if (key.length < 8) return ConfigResult.Invalid("That stream key is too short. Copy the whole key from the streaming site.")
            return ConfigResult.Valid(StreamConfig(server, key))
        }

        /** "abcd-efgh-ijkl" -> "••••ijkl". Short keys are fully hidden. */
        fun maskKey(key: String): String =
            if (key.length <= 8) "••••" else "••••" + key.takeLast(4)

        /** Removes the stream key from any text before it is logged or shown. */
        fun scrub(text: String, key: String?): String {
            if (key.isNullOrBlank()) return text
            return text.replace(key, maskKey(key))
        }
    }
}