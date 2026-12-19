import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../data/stores.dart';
import '../domain/discover.dart';
import '../domain/match_details.dart';
import '../domain/models.dart' show Team;
import '../domain/session.dart';
import '../state/app_controller.dart';
import 'discover_screen.dart';
import 'profile_widgets.dart';

// =====================================================================================
// Helpers (ports of matchFormatLabel / matchDateAndTime / situationText)
// =====================================================================================

/// What a match card is showing. Upcoming and live cards are washed with the accent colour.
enum MatchCardStatus {
  upcoming('Upcoming'),
  live('Live'),
  completed('Completed');

  const MatchCardStatus(this.defaultLabel);
  final String defaultLabel;
}

/// "T20", "ODI", "T10", otherwise "12 ov". Null when the number of overs is unknown.
String? matchFormatLabel(int? oversPerInnings) => switch (oversPerInnings) {
      null => null,
      10 => 'T10',
      20 => 'T20',
      50 => 'ODI',
      final n => '$n ov',
    };

/// "Sat, 26 Apr 2025" and "10:00 AM" from a start time; both null when there is none.
(String?, String?) matchDateAndTime(int? startMillis) {
  if (startMillis == null) return (null, null);
  final d = DateTime.fromMillisecondsSinceEpoch(startMillis);
  return (DateFormat('EEE, d MMM yyyy').format(d), DateFormat('h:mm a').format(d));
}

String matchCardDate(int millis) => DateFormat('EEE, d MMM yyyy').format(DateTime.fromMillisecondsSinceEpoch(millis));

/// "Need 24 from 18 balls", "Target for the chase: 121" or the current run rate.
String matchSituationText(MatchSession session) {
  final state = session.currentState;
  final target = state.setup.target;
  if (session.status == MatchStatus.inningsBreak) return 'Target for the chase: ${state.totalRuns + 1}';
  if (target != null) {
    final need = (target - state.totalRuns).clamp(0, 1 << 30);
    final left = (state.rules.maxBallsPerInnings - state.legalBalls).clamp(0, 1 << 30);
    return 'Need $need from $left balls';
  }
  if (state.legalBalls == 0) return 'Waiting for the first ball';
  final rate = state.totalRuns * state.rules.ballsPerOver / state.legalBalls;
  return 'Run rate ${rate.toStringAsFixed(2)}';
}

/// "130/5 (18.2)" for the innings a team batted, or null when they have not batted.
String? matchScoreText(MatchSession? session, String teamName) {
  if (session == null) return null;
  final hit = session.innings.where((i) => i.setup.battingTeam.name.toLowerCase() == teamName.toLowerCase()).lastOrNull;
  return hit == null ? null : '${hit.state.totalRuns}/${hit.state.wickets} (${hit.state.oversText})';
}

/// "130/5 (18.2)" for the innings a given team batted, matched by the team's id in the match
/// (not its name, so two teams with the same name keep their own scores).
String? matchScoreTextFor(MatchSession? session, Team team) {
  if (session == null) return null;
  final hit = session.innings.where((i) => i.setup.battingTeam.id == team.id).lastOrNull;
  return hit == null ? null : '${hit.state.totalRuns}/${hit.state.wickets} (${hit.state.oversText})';
}

/// Parses "130/5 (18.2 ov)" into the score ("130/5") and the overs ("(18.2)").
(String?, String?) _parseScoreAndOvers(String? subtitle) {
  if (subtitle == null || subtitle.trim().isEmpty) return (null, null);
  final clean = subtitle.trim();
  final paren = clean.indexOf('(');
  if (paren > 0) {
    final score = clean.substring(0, paren).trim();
    final raw = clean.substring(paren + 1).replaceAll(')', '').replaceAll('ov', '').replaceAll('overs', '').trim();
    return (score, raw.isNotEmpty ? '($raw)' : null);
  }
  return (clean, null);
}

// =====================================================================================
// Palette of the original card
// =====================================================================================

class _CardColors {
  _CardColors(BuildContext context)
      : dark = context.isDark,
        cs = context.cs {
    cardBase = dark ? const Color(0xFF101513) : cs.surfaceContainerHighest;
    border = dark ? const Color(0xFF1F2825) : cs.outline;
    divider = dark ? const Color(0xFF1E2522) : cs.outlineVariant;
    muted = dark ? const Color(0xFF9CA3AF) : cs.onSurfaceVariant;
    text = dark ? Colors.white : cs.onSurface;
    pill = dark ? const Color(0xFF1E2421) : cs.surfaceContainerHighest;
    pillText = dark ? const Color(0xFFD1D5DB) : cs.onSurface;
    formatPill = dark ? const Color(0xFF1E2224) : cs.surfaceContainerHighest;
  }
  final bool dark;
  final ColorScheme cs;
  late final Color cardBase, border, divider, muted, text, pill, pillText, formatPill;
}

/// The soft accent wash laid over a match card: strongest in the top-left corner, fading out.
LinearGradient matchCardWash(BuildContext context, {bool active = true}) {
  final cs = context.cs;
  final dark = context.isDark;
  final List<Color> colors;
  if (dark && active) {
    colors = const [Color(0xFF1F291E), Color(0xFF141A17), Color(0xFF101513)];
  } else if (dark) {
    colors = const [Color(0xFF141A17), Color(0xFF101513)];
  } else if (active) {
    colors = [cs.primary.withOpacity(0.12), cs.surfaceContainerHighest, cs.surfaceContainerHighest];
  } else {
    colors = [cs.surfaceContainerHighest, cs.surfaceContainerHighest];
  }
  return LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors);
}

class _Pressable extends StatefulWidget {
  const _Pressable({required this.child, this.onTap, this.onLongPress});
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    if (widget.onTap == null && widget.onLongPress == null) return widget.child;
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(scale: _down ? 0.98 : 1, duration: const Duration(milliseconds: 90), child: widget.child),
    );
  }
}

// =====================================================================================
// The card
// =====================================================================================

/// The one match card used across the app (port of MatchCard.kt): a status pill, date, time
/// and format on top, followed by "Team A vs Team B" with logos and scores. The card has one
/// continuous surface; result/footer panels are intentionally omitted.
class MatchCardView extends StatelessWidget {
  const MatchCardView({
    super.key,
    required this.status,
    required this.teamA,
    required this.teamB,
    required this.logoA,
    required this.logoB,
    this.statusLabel,
    this.dateText,
    this.timeText,
    this.formatText,
    this.subtitleA,
    this.subtitleB,
    this.firstBattingTeamName,
    this.winnerA = false,
    this.winnerB = false,
    this.resultText,
    this.showLiveProgressText = true,
    this.compact = false,
    this.washActive,
    this.hasResumeScoring = false,
    this.footerVerticalPadding,
    this.onClick,
    this.onLongPress,
    this.footer,
    this.showFooter = false,
  });

  /// Draws [footer] under the teams (off by default).
  final bool showFooter;

  final MatchCardStatus status;
  final String teamA, teamB;
  final Widget logoA, logoB;
  final String? statusLabel, dateText, timeText, formatText, subtitleA, subtitleB;

  /// Team that batted first; used to keep score rows in innings order.
  final String? firstBattingTeamName;
  final bool winnerA, winnerB;
  final String? resultText;

  /// Hide the default live-progress line in contexts that use a button-only footer.
  final bool showLiveProgressText;
  final bool compact;
  final bool? washActive;
  final bool hasResumeScoring;
  final double? footerVerticalPadding;
  final VoidCallback? onClick;
  final VoidCallback? onLongPress;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final c = _CardColors(context);
    final tt = context.tt;
    final label = statusLabel ?? status.defaultLabel;
    final fb = firstBattingTeamName?.trim() ?? '';
    final swap = fb.isNotEmpty && fb.toLowerCase() == teamB.toLowerCase() && fb.toLowerCase() != teamA.toLowerCase();
    final dTeamA = swap ? teamB : teamA, dTeamB = swap ? teamA : teamB;
    final dLogoA = swap ? logoB : logoA, dLogoB = swap ? logoA : logoB;
    final dSubA = swap ? subtitleB : subtitleA, dSubB = swap ? subtitleA : subtitleB;
    final dWinA = swap ? winnerB : winnerA, dWinB = swap ? winnerA : winnerB;
    final wash = washActive ?? status != MatchCardStatus.completed;

    final dateString = [dateText, timeText].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    final gap = compact ? 8.0 : 12.0;

    Widget statusPill() {
      if (status == MatchCardStatus.live) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: const Color(0xFF38161A), borderRadius: BorderRadius.circular(99)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 6, height: 6, decoration: const BoxDecoration(color: Color(0xFFFF4D4D), shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text('Live', style: tt.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: const Color(0xFFFFA0A0))),
          ]),
        );
      }
      if (label.trim().isEmpty) return const SizedBox.shrink();
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: c.pill, borderRadius: BorderRadius.circular(99)),
        child: Text(label, style: tt.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: c.pillText)),
      );
    }

    Widget header() => Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Flexible(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              statusPill(),
              if (label.trim().isNotEmpty || status == MatchCardStatus.live) const SizedBox(width: 8),
              if (dateString.isNotEmpty) Flexible(child: Text(dateString, maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.labelMedium?.copyWith(color: c.muted))),
            ]),
          ),
          if (formatText != null)
            Container(
              margin: const EdgeInsets.only(left: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: c.formatPill, borderRadius: BorderRadius.circular(8)),
              child: Text(formatText!, style: tt.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: c.pillText)),
            ),
        ]);

    Widget teamRow(String name, String? subtitle, bool winner, Widget logo) {
      final (score, overs) = _parseScoreAndOvers(subtitle);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          SizedBox(width: 48, height: 48, child: Center(child: logo)),
          const SizedBox(width: 12),
          Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: c.text))),
          if (score == 'Yet to bat') ...[
            const SizedBox(width: 12),
            Text('Yet to bat', style: tt.bodySmall?.copyWith(color: c.muted)),
          ] else if (score != null) ...[
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(score, maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.headlineSmall?.copyWith(fontWeight: winner ? FontWeight.w800 : FontWeight.w700, color: winner ? c.cs.primary : c.text)),
              if (overs != null && overs.isNotEmpty) Text(overs, maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.bodySmall?.copyWith(color: c.muted)),
            ]),
          ],
        ]),
      );
    }

    final top = Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: compact ? 10 : 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        header(),
        SizedBox(height: gap),
        teamRow(dTeamA, dSubA, dWinA, dLogoA),
        SizedBox(height: gap),
        Padding(
          padding: const EdgeInsets.only(left: 14),
          child: Row(children: [
            Text('vs', style: tt.labelSmall?.copyWith(fontWeight: FontWeight.w700, color: c.dark ? const Color(0xFF6B7280) : c.cs.onSurfaceVariant)),
            const SizedBox(width: 10),
            Expanded(child: Container(height: 1, color: c.dark ? c.divider : c.cs.outlineVariant.withOpacity(0.65))),
          ]),
        ),
        SizedBox(height: gap),
        teamRow(dTeamB, dSubB, dWinB, dLogoB),
      ]),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: _Pressable(
        onTap: onClick,
        onLongPress: onLongPress,
        child: GlassSurface(
          radius: 26,
          child: showFooter && footer != null
              ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  top,
                  Material(type: MaterialType.transparency, child: Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 8), child: footer)),
                ])
              : top,
        ),
      ),
    );
  }
}

/// A card with exactly the same background as [MatchCardView]: used for tournament and club
/// cards so they match the match cards.
class MatchStyleCard extends StatelessWidget {
  const MatchStyleCard({super.key, required this.child, this.active = true, this.padding = 14, this.onTap});
  final Widget child;
  final bool active;
  final double padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: _Pressable(
        onTap: onTap,
        child: GlassSurface(radius: 26, child: Padding(padding: EdgeInsets.all(padding), child: child)),
      ),
    );
  }
}

// =====================================================================================
// Logos by team name (own logo first, then the logo the team's owner shared publicly)
// =====================================================================================

class TeamLogoByName extends StatefulWidget {
  /// [code] is the team's id. When it is known the logo is found by that id (so renaming a team or
  /// two teams sharing a name never mixes logos up); the name is only used for older matches without one.
  const TeamLogoByName({super.key, required this.name, this.code = '', this.size = 46});
  final String name;
  final String code;
  final double size;

  /// Public logos already looked up, keyed by team id (or lower-case name when there is no id).
  /// A null value means "none found".
  static final Map<String, String?> _shared = {};
  static final Map<String, int> _checkedAt = {};
  static final Map<String, Future<void>> _pending = {};

  /// A team found without a logo is looked up again after this long, in case it added one.
  static const _retryMs = 2 * 60 * 1000;

  String get _key => code.trim().isNotEmpty ? 'id:${code.trim().toUpperCase()}' : 'name:${name.toLowerCase()}';

  @override
  State<TeamLogoByName> createState() => _TeamLogoByNameState();
}

class _TeamLogoByNameState extends State<TeamLogoByName> {
  File? _local() {
    final app = context.read<AppController>();
    final code = widget.code.trim().toUpperCase();
    final hit = code.isNotEmpty
        ? app.teams.where((t) => t.code.toUpperCase() == code).firstOrNull
        : app.teams.where((t) => t.name.toLowerCase() == widget.name.toLowerCase()).firstOrNull;
    final file = hit == null ? null : app.images.teamLogo(hit.id);
    return (file != null && file.existsSync()) ? file : null;
  }

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant TeamLogoByName old) {
    super.didUpdateWidget(old);
    if (old._key != widget._key) _resolve();
  }

  void _resolve() {
    final key = widget._key;
    final hasCode = widget.code.trim().isNotEmpty;
    if (!hasCode && widget.name.trim().isEmpty) return;
    if (_local() != null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    // Keep a logo that was found; look again later for teams that had none (or whose lookup failed).
    if (TeamLogoByName._shared[key] != null) return;
    final last = TeamLogoByName._checkedAt[key];
    if (last != null && now - last < TeamLogoByName._retryMs) return;
    final dir = context.read<AppController>().publicDir;
    final future = TeamLogoByName._pending[key] ??= (() async {
      try {
        String? logo;
        if (hasCode) {
          logo = (await dir.getTeamByCode(widget.code))?.logoBase64;
        } else {
          final found = await dir.searchTeams(widget.name);
          logo = found.where((t) => t.name.toLowerCase() == widget.name.toLowerCase() && t.logoBase64 != null).firstOrNull?.logoBase64;
        }
        TeamLogoByName._shared[key] = logo;
        TeamLogoByName._checkedAt[key] = DateTime.now().millisecondsSinceEpoch;
      } catch (_) {
        // A failed lookup is not remembered as "no logo"; it is tried again after a short wait.
        TeamLogoByName._checkedAt[key] = DateTime.now().millisecondsSinceEpoch;
      } finally {
        TeamLogoByName._pending.remove(key);
      }
    })();
    future.then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final local = _local();
    if (local != null) return TeamAvatar(name: widget.name, logo: local, size: widget.size);
    if (!TeamLogoByName._shared.containsKey(widget._key)) WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !TeamLogoByName._pending.containsKey(widget._key)) _resolve();
    });
    final shared = TeamLogoByName._shared[widget._key];
    if (shared != null) return Avatar64(name: widget.name, data: shared, size: widget.size);
    return TeamAvatar(name: widget.name, size: widget.size);
  }
}

// =====================================================================================
// Footer buttons shared by several cards
// =====================================================================================

class _ResumeButton extends StatelessWidget {
  const _ResumeButton({required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 44,
        width: double.infinity,
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), padding: const EdgeInsets.symmetric(horizontal: 14)),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(label, style: context.tt.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: context.cs.onPrimary)),
            Icon(Icons.chevron_right_rounded, size: 18, color: context.cs.onPrimary),
          ]),
        ),
      );
}

// =====================================================================================
// Matches saved on this phone (Home and Matches tab)
// =====================================================================================

class MatchCard extends StatelessWidget {
  const MatchCard({super.key, required this.match, required this.onTap, this.onDelete, this.compact = true});
  final SavedMatch match;
  final VoidCallback onTap;
  final VoidCallback? onDelete;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = match.session;
    final done = s.status == MatchStatus.complete;
    final teamA = s.setup.firstBattingTeam;
    final teamB = s.setup.secondBattingTeam;
    String score(int i, String fallback) {
      if (i >= s.innings.length) return fallback;
      final r = s.innings[i];
      return '${r.state.totalRuns}/${r.state.wickets} (${r.state.oversText})';
    }

    final start = s.setup.details.startMillis;
    final (date, time) = start != null ? matchDateAndTime(start) : (matchCardDate(match.lastModified), null as String?);

    if (!done) {
      final stage = switch (s.status) {
        MatchStatus.inningsBreak => 'Innings break',
        MatchStatus.firstInnings => '1st innings',
        _ => '2nd innings',
      };
      return MatchCardView(
        status: MatchCardStatus.live,
        statusLabel: 'Live · $stage',
        teamA: teamA.name,
        teamB: teamB.name,
        logoA: TeamLogoByName(name: teamA.name, code: teamA.code),
        logoB: TeamLogoByName(name: teamB.name, code: teamB.code),
        dateText: date,
        timeText: time,
        formatText: matchFormatLabel(s.setup.rules.oversPerInnings),
        subtitleA: score(0, 'Yet to bat'),
        subtitleB: score(1, 'Yet to bat'),
        resultText: matchSituationText(s),
        compact: compact,
        hasResumeScoring: true,
        onClick: onTap,
        onLongPress: onDelete,
        footer: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _ResumeButton(label: 'Resume scoring', onPressed: onTap),
          if (onDelete != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: onDelete,
                style: TextButton.styleFrom(minimumSize: const Size(0, 30), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                child: Text('Discard', style: TextStyle(color: context.cs.onSurfaceVariant)),
              ),
            ),
        ]),
      );
    }

    final winnerId = switch (s.result) {
      WonByRuns(:final winnerTeamId) => winnerTeamId,
      WonByWickets(:final winnerTeamId) => winnerTeamId,
      _ => null,
    };
    return MatchCardView(
      status: MatchCardStatus.completed,
      statusLabel: 'Completed',
      teamA: teamA.name,
      teamB: teamB.name,
      logoA: TeamLogoByName(name: teamA.name, code: teamA.code),
      logoB: TeamLogoByName(name: teamB.name, code: teamB.code),
      dateText: date,
      timeText: time,
      formatText: matchFormatLabel(s.setup.rules.oversPerInnings),
      subtitleA: score(0, '—'),
      subtitleB: score(1, '—'),
      winnerA: winnerId != null && winnerId == teamA.id,
      winnerB: winnerId != null && winnerId == teamB.id,
      showLiveProgressText: false,
      resultText: s.resultText(),
      compact: compact,
      hasResumeScoring: true,
      footerVerticalPadding: 10,
      onClick: onTap,
      onLongPress: onDelete,
      footer: Row(children: [
        Expanded(
          child: SizedBox(
            height: 42,
            child: FilledButton(
              onPressed: onTap,
              style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              child: const Text('Open scorecard', maxLines: 1),
            ),
          ),
        ),
        if (onDelete != null) ...[
          const SizedBox(width: 10),
          Expanded(
            flex: 65,
            child: SizedBox(
              height: 42,
              child: OutlinedButton(
                onPressed: onDelete,
                style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), side: BorderSide(color: context.cs.outlineVariant)),
                child: const Text('Delete', maxLines: 1),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}

// =====================================================================================
// Public matches (Discover, team pages, Home invitations)
// =====================================================================================

enum PublicCardStyle {
  /// Discover: live and completed matches, with the result and venue underneath.
  feature,

  /// Home: live and upcoming matches, with scoring buttons for the scorer.
  home,
}

class PublicMatchCard extends StatelessWidget {
  const PublicMatchCard({
    super.key,
    required this.match,
    required this.live,
    this.style = PublicCardStyle.feature,
    this.showStatus = true,
    this.onTap,
    this.onResume,
    this.onRemove,
    this.resumeLabel = 'Resume scoring',
  });
  final PublicMatch match;
  final bool live;
  final PublicCardStyle style;
  final bool showStatus;
  final VoidCallback? onTap;
  final VoidCallback? onResume;
  final VoidCallback? onRemove;
  final String resumeLabel;

  @override
  Widget build(BuildContext context) {
    final session = match.session;
    final details = match.details;
    final where = MatchDetails(venue: details.venue, type: details.type, tournamentName: details.tournamentName).summary;
    final open = onTap ?? () => Navigator.push(context, MaterialPageRoute(builder: (_) => PublicMatchScreen(docId: match.docId)));

    // With a scorecard, the two teams come straight from it in batting order, so everything below
    // (name, logo, score, winner) belongs to one team even when both teams share a name.
    final setup = session?.setup;
    final tA = setup?.firstBattingTeam, tB = setup?.secondBattingTeam;
    final nameA = tA?.name ?? match.teamA, nameB = tB?.name ?? match.teamB;
    final codeA = tA != null ? tA.code : match.teamACode, codeB = tB != null ? tB.code : match.teamBCode;
    String? score(Team? t) => (t == null ? null : matchScoreTextFor(session, t)) ?? (live ? 'Yet to bat' : null);

    if (style == PublicCardStyle.home) {
      final (date, time) = matchDateAndTime(details.startMillis);
      final result = (live && session != null ? matchSituationText(session) : (where ?? '')).trim();
      return MatchCardView(
        status: live ? MatchCardStatus.live : MatchCardStatus.upcoming,
        statusLabel: live ? 'Live' : 'Upcoming',
        teamA: nameA,
        teamB: nameB,
        logoA: TeamLogoByName(name: nameA, code: codeA),
        logoB: TeamLogoByName(name: nameB, code: codeB),
        dateText: date,
        timeText: time,
        formatText: matchFormatLabel(session?.setup.rules.oversPerInnings),
        subtitleA: live ? score(tA) : null,
        subtitleB: live ? score(tB) : null,
        resultText: result.isEmpty ? null : result,
        compact: true,
        hasResumeScoring: onResume != null,
        onClick: open,
        footer: (onResume == null && onRemove == null)
            ? null
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (onResume != null) _ResumeButton(label: resumeLabel, onPressed: onResume!),
                if (onRemove != null) ...[
                  if (onResume != null) const SizedBox(height: 6),
                  SizedBox(height: 40, child: OutlinedButton(onPressed: onRemove, child: const Text('Remove this match'))),
                ],
              ]),
      );
    }

    final winnerId = switch (session?.result) {
      WonByRuns(:final winnerTeamId) => winnerTeamId,
      WonByWickets(:final winnerTeamId) => winnerTeamId,
      _ => null,
    };
    final startMillis = details.startMillis;
    final (date, time) = startMillis != null ? matchDateAndTime(startMillis) : (matchCardDate(match.publishedAt), null as String?);

    String progress() {
      if (!live || details.type != MatchType.normal) return live ? '' : (match.summary.trim().isEmpty ? match.title : match.summary);
      if (session != null && session.status == MatchStatus.secondInnings) {
        final target = session.target;
        final st = session.currentState;
        if (target != null) {
          final need = (target - st.totalRuns).clamp(0, 1 << 30);
          final left = (st.rules.maxBallsPerInnings - st.legalBalls).clamp(0, 1 << 30);
          return 'Need $need from $left balls';
        }
      }
      return 'Match in progress';
    }

    final resultText = [progress(), where ?? ''].where((e) => e.trim().isNotEmpty).join('\n');
    // A public match marked as live should keep the same red Live badge used on Home,
    // even when its freshness check has not yet classified it as live-now.
    final showLiveBadge = live || match.live;
    return MatchCardView(
      status: showLiveBadge ? MatchCardStatus.live : MatchCardStatus.completed,
      statusLabel: !showStatus ? '' : (showLiveBadge ? 'Live' : 'Completed'),
      teamA: nameA,
      teamB: nameB,
      logoA: TeamLogoByName(name: nameA, code: codeA),
      logoB: TeamLogoByName(name: nameB, code: codeB),
      dateText: date,
      timeText: time,
      formatText: matchFormatLabel(session?.setup.rules.oversPerInnings),
      subtitleA: score(tA),
      subtitleB: score(tB),
      winnerA: winnerId != null && tA != null && winnerId == tA.id,
      winnerB: winnerId != null && tB != null && winnerId == tB.id,
      resultText: resultText,
      compact: true,
      onClick: open,
      washActive: true,
    );
  }
}
