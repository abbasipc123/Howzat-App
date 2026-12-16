package com.localcricket.app.broadcast

import android.content.Context

/** The overall look of the on-screen graphics. Colours still come from the other settings. */
enum class OverlayLayout(val label: String) {
    CLASSIC("Classic"),
    BROADCAST_PRO("Fox Sports"),
    /** Only the live score bar is different; the cards are drawn as in Classic. */
    BROADCAST_BLUE("Sky Sports"),
    /** A fixed tournament-TV look: draws the score bar and every card. Its colours are built in. */
    WORLD_CUP("World Cup")
}

/**
 * Settings for broadcast streaming and overlay/scorecard customization with preset slots.
 */
class BroadcastPrefs(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("broadcast_settings", Context.MODE_PRIVATE)

    var serverUrl: String
        get() = prefs.getString(SERVER, null) ?: StreamConfig.YOUTUBE_RTMPS
        set(value) { prefs.edit().putString(SERVER, value).apply() }

    var platform: StreamPlatform
        get() = StreamPlatform.entries.firstOrNull { it.name == prefs.getString(PLATFORM, null) } ?: StreamPlatform.YOUTUBE
        set(value) { prefs.edit().putString(PLATFORM, value.name).apply() }

    var quality: StreamQuality
        get() = StreamQuality.entries.firstOrNull { it.name == prefs.getString(QUALITY, null) } ?: StreamQuality.P720
        set(value) { prefs.edit().putString(QUALITY, value.name).apply() }

    var rememberKey: Boolean
        get() = prefs.getBoolean(REMEMBER, true)
        set(value) { prefs.edit().putBoolean(REMEMBER, value).apply() }

    /** The Facebook profile or Page used last time, so the next match is one tap. */
    var facebookDestinationId: String
        get() = prefs.getString(FB_DESTINATION, null) ?: ""
        set(value) { prefs.edit().putString(FB_DESTINATION, value).apply() }

    var facebookPrivacy: FacebookPrivacy
        get() = FacebookPrivacy.entries.firstOrNull { it.name == prefs.getString(FB_PRIVACY, null) } ?: FacebookPrivacy.FRIENDS
        set(value) { prefs.edit().putString(FB_PRIVACY, value.name).apply() }

    // ---- Scorebar Customization Settings ------------------------------------

    var overlayAccentColor: Int
        get() = prefs.getInt(OVERLAY_ACCENT, 0xFF22C55E.toInt())
        set(value) { prefs.edit().putInt(OVERLAY_ACCENT, value).apply() }

    var overlayBgColor: Int
        get() = prefs.getInt(OVERLAY_BG, 0xFF0B1630.toInt())
        set(value) { prefs.edit().putInt(OVERLAY_BG, value).apply() }

    var overlayOpacity: Float
        get() = prefs.getFloat(OVERLAY_OPACITY, 0.80f)
        set(value) { prefs.edit().putFloat(OVERLAY_OPACITY, value).apply() }

    var showLogos: Boolean
        get() = prefs.getBoolean(SHOW_LOGOS, true)
        set(value) { prefs.edit().putBoolean(SHOW_LOGOS, value).apply() }

    var showThisOver: Boolean
        get() = prefs.getBoolean(SHOW_THIS_OVER, true)
        set(value) { prefs.edit().putBoolean(SHOW_THIS_OVER, value).apply() }

    var customSponsorNote: String
        get() = prefs.getString(SPONSOR_NOTE, "") ?: ""
        set(value) { prefs.edit().putString(SPONSOR_NOTE, value).apply() }

    // ---- Scorecard Customization Settings -----------------------------------

    var scorecardBgColor: Int
        get() = prefs.getInt(SCORER_BG, 0xFF111A35.toInt())
        set(value) { prefs.edit().putInt(SCORER_BG, value).apply() }

    var scorecardOpacity: Float
        get() = prefs.getFloat(SCORER_OPACITY, 0.80f)
        set(value) { prefs.edit().putFloat(SCORER_OPACITY, value).apply() }

    var scorecardHeaderColor: Int
        get() = prefs.getInt(SCORER_HEADER_COLOR, 0xFFE9EBF0.toInt())
        set(value) { prefs.edit().putInt(SCORER_HEADER_COLOR, value).apply() }

    var showYetToBat: Boolean
        get() = prefs.getBoolean(SHOW_YET_TO_BAT, true)
        set(value) { prefs.edit().putBoolean(SHOW_YET_TO_BAT, value).apply() }

    var showCardFooter: Boolean
        get() = prefs.getBoolean(SHOW_CARD_FOOTER, true)
        set(value) { prefs.edit().putBoolean(SHOW_CARD_FOOTER, value).apply() }

    var scorecardCompactRows: Boolean
        get() = prefs.getBoolean(SCORER_COMPACT, false)
        set(value) { prefs.edit().putBoolean(SCORER_COMPACT, value).apply() }

    /** Which scoreboard design is drawn. */
    var overlayLayout: OverlayLayout
        get() = OverlayLayout.entries.firstOrNull { it.name == prefs.getString(OVERLAY_LAYOUT, null) } ?: OverlayLayout.CLASSIC
        set(value) { prefs.edit().putString(OVERLAY_LAYOUT, value.name).apply() }

    /** The colours a design is meant to be seen in. Picking a design in the customizer starts from these. */
    fun applyLayoutColours(layout: OverlayLayout) {
        when (layout) {
            OverlayLayout.CLASSIC -> {
                overlayAccentColor = 0xFF22C55E.toInt()
                overlayBgColor = 0xFF0B1630.toInt()
                overlayOpacity = 0.80f
                scorecardBgColor = 0xFF111A35.toInt()
                scorecardOpacity = 0.80f
                scorecardHeaderColor = 0xFFE9EBF0.toInt()
            }
            OverlayLayout.BROADCAST_PRO -> {
                overlayAccentColor = 0xFF2DE37A.toInt()
                overlayBgColor = 0xFF111315.toInt()
                overlayOpacity = 0.94f
                scorecardBgColor = 0xFF25292C.toInt()
                scorecardOpacity = 0.96f
                scorecardHeaderColor = 0xFFC3CAD0.toInt()
            }
            OverlayLayout.BROADCAST_BLUE -> {
                // Accent is the mid blue of the bar and the background is its navy ends.
                overlayAccentColor = 0xFF1F73BF.toInt()
                overlayBgColor = 0xFF0A2D63.toInt()
                overlayOpacity = 0.97f
                scorecardBgColor = 0xFF111A35.toInt()
                scorecardOpacity = 0.80f
                scorecardHeaderColor = 0xFFE9EBF0.toInt()
            }
            OverlayLayout.WORLD_CUP -> {
                // Accent = pink boxes, background = navy boxes; the card colours work the same way.
                overlayAccentColor = 0xFFE8355F.toInt()
                overlayBgColor = 0xFF1E2A78.toInt()
                overlayOpacity = 1.0f
                scorecardBgColor = 0xFF1E2A78.toInt()
                scorecardOpacity = 1.0f
                scorecardHeaderColor = 0xFFE8355F.toInt()
            }
        }
    }

    /** Export graphics-only settings for a remote scorer command (never stream credentials). */
    fun exportGraphicsSettings(): Map<String, Any> = mapOf(
        "layout" to overlayLayout.name, "accent" to overlayAccentColor, "background" to overlayBgColor,
        "opacity" to overlayOpacity.toDouble(), "logos" to showLogos, "thisOver" to showThisOver,
        "sponsor" to customSponsorNote, "cardBackground" to scorecardBgColor,
        "cardOpacity" to scorecardOpacity.toDouble(), "cardHeader" to scorecardHeaderColor,
        "yetToBat" to showYetToBat, "cardFooter" to showCardFooter, "compactRows" to scorecardCompactRows
    )

    /** Apply a graphics-only payload received from the invited scorer. */
    fun applyGraphicsSettings(values: Map<*, *>) {
        overlayLayout = OverlayLayout.entries.firstOrNull { it.name == values["layout"] as? String } ?: overlayLayout
        (values["accent"] as? Number)?.let { overlayAccentColor = it.toInt() }
        (values["background"] as? Number)?.let { overlayBgColor = it.toInt() }
        (values["opacity"] as? Number)?.let { overlayOpacity = it.toFloat().coerceIn(0f, 1f) }
        (values["logos"] as? Boolean)?.let { showLogos = it }
        (values["thisOver"] as? Boolean)?.let { showThisOver = it }
        (values["sponsor"] as? String)?.let { customSponsorNote = it.take(100) }
        (values["cardBackground"] as? Number)?.let { scorecardBgColor = it.toInt() }
        (values["cardOpacity"] as? Number)?.let { scorecardOpacity = it.toFloat().coerceIn(0f, 1f) }
        (values["cardHeader"] as? Number)?.let { scorecardHeaderColor = it.toInt() }
        (values["yetToBat"] as? Boolean)?.let { showYetToBat = it }
        (values["cardFooter"] as? Boolean)?.let { showCardFooter = it }
        (values["compactRows"] as? Boolean)?.let { scorecardCompactRows = it }
    }

    fun loadDefaultPreset() {
        overlayLayout = OverlayLayout.CLASSIC
        overlayAccentColor = 0xFF22C55E.toInt()
        overlayBgColor = 0xFF0B1630.toInt()
        overlayOpacity = 0.80f
        showLogos = true
        showThisOver = true
        customSponsorNote = ""
        scorecardBgColor = 0xFF111A35.toInt()
        scorecardOpacity = 0.80f
        scorecardHeaderColor = 0xFFE9EBF0.toInt()
        showYetToBat = true
        showCardFooter = true
        scorecardCompactRows = false
    }

    fun loadPreset(slot: Int): Boolean { // slot 1, 2, 3
        val prefix = "preset_${slot}_"
        if (!prefs.getBoolean("${prefix}saved", false)) return false
        overlayLayout = OverlayLayout.entries.firstOrNull { it.name == prefs.getString("${prefix}layout", null) } ?: OverlayLayout.CLASSIC
        overlayAccentColor = prefs.getInt("${prefix}accent", overlayAccentColor)
        overlayBgColor = prefs.getInt("${prefix}bg", overlayBgColor)
        overlayOpacity = prefs.getFloat("${prefix}opacity", overlayOpacity)
        showLogos = prefs.getBoolean("${prefix}logos", showLogos)
        showThisOver = prefs.getBoolean("${prefix}this_over", showThisOver)
        customSponsorNote = prefs.getString("${prefix}sponsor", customSponsorNote) ?: ""
        scorecardBgColor = prefs.getInt("${prefix}scorer_bg", scorecardBgColor)
        scorecardOpacity = prefs.getFloat("${prefix}scorer_opacity", scorecardOpacity)
        scorecardHeaderColor = prefs.getInt("${prefix}scorer_header", scorecardHeaderColor)
        showYetToBat = prefs.getBoolean("${prefix}yet_to_bat", showYetToBat)
        showCardFooter = prefs.getBoolean("${prefix}card_footer", showCardFooter)
        scorecardCompactRows = prefs.getBoolean("${prefix}compact", scorecardCompactRows)
        return true
    }

    fun savePreset(slot: Int) { // slot 1, 2, 3
        val prefix = "preset_${slot}_"
        prefs.edit()
            .putBoolean("${prefix}saved", true)
            .putString("${prefix}layout", overlayLayout.name)
            .putInt("${prefix}accent", overlayAccentColor)
            .putInt("${prefix}bg", overlayBgColor)
            .putFloat("${prefix}opacity", overlayOpacity)
            .putBoolean("${prefix}logos", showLogos)
            .putBoolean("${prefix}this_over", showThisOver)
            .putString("${prefix}sponsor", customSponsorNote)
            .putInt("${prefix}scorer_bg", scorecardBgColor)
            .putFloat("${prefix}scorer_opacity", scorecardOpacity)
            .putInt("${prefix}scorer_header", scorecardHeaderColor)
            .putBoolean("${prefix}yet_to_bat", showYetToBat)
            .putBoolean("${prefix}card_footer", showCardFooter)
            .putBoolean("${prefix}compact", scorecardCompactRows)
            .apply()
    }

    /** The preset last chosen (0 = Default, 1-3 = saved presets). Only a label; the colours themselves are the other settings. */
    var activePresetSlot: Int
        get() = prefs.getInt(ACTIVE_PRESET, 0)
        set(value) { prefs.edit().putInt(ACTIVE_PRESET, value).apply() }

    /** The design a built-in (read-only) preset slot uses, or null for Default and the user's own slots. */
    fun builtInLayout(slot: Int): OverlayLayout? = when (slot) {
        PRO_SLOT -> OverlayLayout.BROADCAST_PRO
        BLUE_SLOT -> OverlayLayout.BROADCAST_BLUE
        WORLD_CUP_SLOT -> OverlayLayout.WORLD_CUP
        else -> null
    }

    /** A built-in look: its design and colours, with every on-screen element switched on. */
    fun loadBuiltInPreset(layout: OverlayLayout) {
        overlayLayout = layout
        applyLayoutColours(layout)
        showLogos = true
        showThisOver = true
        customSponsorNote = ""
        showYetToBat = true
        showCardFooter = true
        scorecardCompactRows = false
    }

    /** Loads Default (0), a saved preset (1-3) or a built-in one ([PRO_SLOT], [BLUE_SLOT]). */
    fun loadAnyPreset(slot: Int): Boolean {
        if (slot == 0) { loadDefaultPreset(); return true }
        val builtIn = builtInLayout(slot)
        if (builtIn != null) { loadBuiltInPreset(builtIn); return true }
        return loadPreset(slot)
    }

    fun presetName(slot: Int): String = when {
        slot == 0 -> "Default"
        builtInLayout(slot) != null -> builtInLayout(slot)!!.label
        else -> "Preset $slot"
    }

    /** True for a preset that can be loaded: Default, a built-in one, or a saved slot. */
    fun isPresetAvailable(slot: Int): Boolean = slot == 0 || builtInLayout(slot) != null || isPresetSaved(slot)

    fun isPresetSaved(slot: Int): Boolean = prefs.getBoolean("preset_${slot}_saved", false)

    companion object {
        /** Slot number of the built-in, read-only Broadcast Pro preset. */
        const val PRO_SLOT = 4

        /** Slot number of the built-in, read-only Broadcast Blue preset. */
        const val BLUE_SLOT = 5

        /** Slot number of the built-in, read-only World Cup preset. */
        const val WORLD_CUP_SLOT = 6

        /** Built-in presets, in the order they are listed after Default. */
        val BUILT_IN_SLOTS = listOf(PRO_SLOT, BLUE_SLOT, WORLD_CUP_SLOT)
        private const val ACTIVE_PRESET = "active_preset"
        private const val OVERLAY_LAYOUT = "overlay_layout"
        private const val SERVER = "server_url"
        private const val QUALITY = "quality"
        private const val PLATFORM = "platform"
        private const val REMEMBER = "remember_key"
        private const val FB_DESTINATION = "facebook_destination"
        private const val FB_PRIVACY = "facebook_privacy"
        private const val OVERLAY_ACCENT = "overlay_accent"
        private const val OVERLAY_BG = "overlay_bg"
        private const val OVERLAY_OPACITY = "overlay_opacity"
        private const val SHOW_LOGOS = "show_logos"
        private const val SHOW_THIS_OVER = "show_this_over"
        private const val SPONSOR_NOTE = "sponsor_note"
        private const val SCORER_BG = "scorer_bg"
        private const val SCORER_OPACITY = "scorer_opacity"
        private const val SCORER_HEADER_COLOR = "scorer_header_color"
        private const val SHOW_YET_TO_BAT = "show_yet_to_bat"
        private const val SHOW_CARD_FOOTER = "show_card_footer"
        private const val SCORER_COMPACT = "scorer_compact"
    }
}