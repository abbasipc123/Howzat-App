package com.localcricket.app.broadcast

/** One batter as shown on the score bar. */
data class BatterLine(
    val name: String, val runs: Int, val balls: Int, val onStrike: Boolean,
    /** True for the batter who just got out: shown blurred until the next batter is chosen. */
    val previous: Boolean = false
)

/** The bowler as shown on the score bar. */
data class BowlerLine(
    val name: String, val overs: String, val maidens: Int, val runs: Int, val wickets: Int,
    /** True for the last over's bowler: shown blurred until the next bowler is chosen. */
    val previous: Boolean = false
)

data class ScorecardBattingRow(
    val name: String, val dismissal: String, val runs: Int, val balls: Int,
    val fours: Int, val sixes: Int, val notOut: Boolean,
    val strikeRate: String = "-"
)
data class ScorecardBowlingRow(
    val name: String, val overs: String, val maidens: Int, val runs: Int,
    val wickets: Int, val economy: String
)
data class InningsCardData(
    val team: String, val runs: Int, val wickets: Int, val overs: String,
    val extras: Int, val batting: List<ScorecardBattingRow>,
    val bowling: List<ScorecardBowlingRow>, val yetToBat: List<String>,
    /** Team score when each wicket fell, in order (used by the Broadcast Pro cards). */
    val fallOfWickets: List<Int> = emptyList()
)

/**
 * Everything the live score graphic needs, copied out of a match at one moment.
 *
 * This is a plain read-only copy. The broadcast code never changes the match,
 * so a camera or network problem can never touch scoring or saving.
 */
data class OverlaySnapshot(
    val battingTeam: String,
    val bowlingTeam: String,
    val inningsNumber: Int,
    val runs: Int,
    val wickets: Int,
    val overs: String,
    val oversLimit: Int,
    val striker: BatterLine?,
    val nonStriker: BatterLine?,
    val bowler: BowlerLine?,
    val target: Int?,
    /** Example: "Need 12 from 14 balls". Null in the first innings or when the chase is over. */
    val chaseText: String?,
    val isFreeHit: Boolean,
    /** Example: "Lions won by 7 runs". Null while the match is still going. */
    val resultText: String?,
    /** Ball-by-ball chips for the current over, in delivery order. */
    val thisOver: List<String> = emptyList(),
    /** Full match scorecard, formatted as compact overlay rows. */
    val scorecardLines: List<String> = emptyList(),
    /** Short innings-end summary for the current innings. */
    val inningsSummary: List<String> = emptyList(),
    val battingCard: InningsCardData? = null,
    val bowlingCard: InningsCardData? = null,
    val summaryCards: List<InningsCardData> = emptyList(),
    /** "Require 81" and "from 20.1 overs" for the middle of the live bar. Null in the first innings. */
    val requireRuns: String? = null,
    val requireFrom: String? = null,
    /** "7.20" - runs per over so far. */
    val runRateText: String? = null,
    /** The batter who just got out, until a new batter is chosen. Null otherwise. */
    val previousBatter: BatterLine? = null,
    /** True when the empty batting slot is the striker's (so the previous batter belongs there). */
    val previousBatterWasStriker: Boolean = true,
    /** The bowler of the last over, until the next bowler is chosen. Null otherwise. */
    val previousBowler: BowlerLine? = null
) {
    /** What the bars draw: the real player, or the blurred previous one while the slot is empty. */
    val shownStriker: BatterLine? get() = striker ?: previousBatter?.takeIf { previousBatterWasStriker }
    val shownNonStriker: BatterLine? get() = nonStriker ?: previousBatter?.takeIf { !previousBatterWasStriker }
    val shownBatters: List<BatterLine> get() = listOfNotNull(shownStriker, shownNonStriker)
    val shownBowler: BowlerLine? get() = bowler ?: previousBowler

    /** "45/2" */
    val scoreText: String get() = "$runs/$wickets"

    companion object {
        /** Builds the snapshot from the map sent by lib/broadcast/overlay_snapshot.dart. */
        fun fromMap(m: Map<*, *>): OverlaySnapshot {
            fun Map<*, *>.str(k: String) = this[k] as? String ?: ""
            fun Map<*, *>.num(k: String) = (this[k] as? Number)?.toInt() ?: 0
            fun Map<*, *>.flag(k: String) = this[k] as? Boolean ?: false
            fun Map<*, *>.maps(k: String) = (this[k] as? List<*>).orEmpty().filterIsInstance<Map<*, *>>()
            fun Map<*, *>.strings(k: String) = (this[k] as? List<*>).orEmpty().filterIsInstance<String>()

            fun batter(v: Any?): BatterLine? = (v as? Map<*, *>)?.let {
                BatterLine(it.str("name"), it.num("runs"), it.num("balls"), it.flag("onStrike"), it.flag("previous"))
            }
            fun bowler(v: Any?): BowlerLine? = (v as? Map<*, *>)?.let {
                BowlerLine(it.str("name"), it.str("overs"), it.num("maidens"), it.num("runs"), it.num("wickets"), it.flag("previous"))
            }
            fun card(c: Map<*, *>) = InningsCardData(
                team = c.str("team"), runs = c.num("runs"), wickets = c.num("wickets"), overs = c.str("overs"),
                extras = c.num("extras"),
                batting = c.maps("batting").map {
                    ScorecardBattingRow(it.str("name"), it.str("dismissal"), it.num("runs"), it.num("balls"),
                        it.num("fours"), it.num("sixes"), it.flag("notOut"), it.str("strikeRate"))
                },
                bowling = c.maps("bowling").map {
                    ScorecardBowlingRow(it.str("name"), it.str("overs"), it.num("maidens"), it.num("runs"),
                        it.num("wickets"), it.str("economy"))
                },
                yetToBat = c.strings("yetToBat"),
                fallOfWickets = (c["fallOfWickets"] as? List<*>).orEmpty().filterIsInstance<Number>().map { it.toInt() }
            )

            return OverlaySnapshot(
                battingTeam = m.str("battingTeam"),
                bowlingTeam = m.str("bowlingTeam"),
                inningsNumber = m.num("inningsNumber"),
                runs = m.num("runs"),
                wickets = m.num("wickets"),
                overs = m.str("overs"),
                oversLimit = m.num("oversLimit"),
                striker = batter(m["striker"]),
                nonStriker = batter(m["nonStriker"]),
                bowler = bowler(m["bowler"]),
                target = (m["target"] as? Number)?.toInt(),
                chaseText = m["chaseText"] as? String,
                isFreeHit = m.flag("isFreeHit"),
                resultText = m["resultText"] as? String,
                thisOver = m.strings("thisOver"),
                scorecardLines = m.strings("scorecardLines"),
                inningsSummary = m.strings("inningsSummary"),
                battingCard = (m["battingCard"] as? Map<*, *>)?.let(::card),
                bowlingCard = (m["bowlingCard"] as? Map<*, *>)?.let(::card),
                summaryCards = m.maps("summaryCards").map(::card),
                requireRuns = m["requireRuns"] as? String,
                requireFrom = m["requireFrom"] as? String,
                runRateText = m["runRateText"] as? String,
                previousBatter = batter(m["previousBatter"]),
                previousBatterWasStriker = m.flag("previousBatterWasStriker"),
                previousBowler = bowler(m["previousBowler"])
            )
        }
    }
}
