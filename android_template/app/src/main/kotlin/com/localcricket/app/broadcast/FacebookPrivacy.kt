package com.localcricket.app.broadcast

/** Who can watch a match streamed to a personal profile. (Pages are always public.) */
enum class FacebookPrivacy(val label: String, val apiValue: String) {
    FRIENDS("Friends", "ALL_FRIENDS"),
    EVERYONE("Public", "EVERYONE"),
    ONLY_ME("Only me", "SELF")
}
