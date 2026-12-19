import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/commentary.dart';
import '../domain/discover.dart';
import '../domain/insights.dart';
import '../domain/match_details.dart';
import '../domain/models.dart';
import '../domain/scorecard_text.dart';
import '../domain/scoring.dart';
import '../domain/session.dart';
import '../state/app_controller.dart';
import 'match_card.dart' show TeamLogoByName;
import 'scorecard_screen.dart';
import 'share_exports.dart';

// =====================================================================================
// Scaffold
// =====================================================================================

/// A screen with a scrollable tab row and swipeable pages. Used by the public match
/// screen (Discover) and by the "More" screen of the scorer, exactly like the original app.
class MatchTabsScaffold extends StatelessWidget {
  const MatchTabsScaffold({super.key, required this.title, this.subtitle, required this.tabs, required this.pages, this.actions, this.footer})
      : assert(tabs.length == pages.length);
  final String title;
  final String? subtitle;
  final List<String> tabs;
  final List<Widget> pages;
  final List<Widget>? actions;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: context.tt.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
            if (subtitle != null) Text(subtitle!, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
          actions: actions,
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: context.cs.primary,
            labelColor: context.cs.primary,
            unselectedLabelColor: context.cs.onSurfaceVariant,
            labelStyle: context.tt.titleSmall,
            tabs: [for (final t in tabs) Tab(text: t)],
          ),
        ),
        body: Column(children: [
          Expanded(child: TabBarView(children: [for (final p in pages) _KeepAlive(child: p)])),
          if (footer != null) footer!,
        ]),
      ),
    );
  }
}

class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});
  final Widget child;
  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _Page extends StatelessWidget {
  const _Page({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        children: [for (final c in children) Padding(padding: const EdgeInsets.only(bottom: 12), child: c)],
      );
}

/// A team's logo, found by the team's id (code), never by its name.
Widget _teamAvatar(BuildContext context, String name, String code, double size) => TeamLogoByName(name: name, code: code, size: size);

String _ordinalInnings(int index) => '${index + 1}${index == 0 ? 'st' : index == 1 ? 'nd' : 'th'} innings';

// =====================================================================================
// "More" screen of the scorer
// =====================================================================================

/// The page behind the scorer's More button: Scorecard, Insights, Commentary, Match Details.
class MatchMoreScreen extends StatelessWidget {
  const MatchMoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppController>().session;
    if (s == null) return const Scaffold(body: SizedBox.shrink());
    return MatchTabsScaffold(
      title: 'Match insights',
      subtitle: ScorecardText.title(s),
      tabs: const ['Scorecard', 'Insights', 'Commentary', 'Match Details'],
      pages: [
        MatchScorecardPage(session: s, full: true),
        MatchInsightsPage(session: s),
        MatchCommentaryPage(session: s),
        MatchDetailsPage(session: s),
      ],
    );
  }
}

// =====================================================================================
// Shared little pieces
// =====================================================================================

class _InningsSwitcher extends StatelessWidget {
  const _InningsSwitcher({required this.session, required this.selected, required this.onSelected, this.withScore = false});
  final MatchSession session;
  final int selected;
  final ValueChanged<int> onSelected;
  final bool withScore;

  @override
  Widget build(BuildContext context) {
    if (session.innings.length < 2) return const SizedBox.shrink();
    final cs = context.cs;
    return Row(children: [
      for (var i = 0; i < session.innings.length; i++) ...[
        if (i > 0) const SizedBox(width: 10),
        Expanded(
          child: Material(
            color: i == selected ? cs.primary.withOpacity(0.16) : cs.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => onSelected(i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: i == selected ? cs.primary : cs.outlineVariant),
                ),
                child: Text(
                  session.innings[i].setup.battingTeam.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: context.tt.titleSmall?.copyWith(color: i == selected ? cs.primary : cs.onSurface),
                ),
              ),
            ),
          ),
        ),
      ],
    ]);
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile(this.label, this.value, this.sub);
  final String label, value, sub;
  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label.toUpperCase(), style: context.tt.labelSmall),
          const SizedBox(height: 4),
          Text(value, style: context.tt.headlineSmall),
          const SizedBox(height: 2),
          Text(sub, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
        ]),
      );
}

class _PanelTitle extends StatelessWidget {
  const _PanelTitle(this.title, [this.trailing]);
  final String title;
  final String? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Expanded(child: Text(title, style: context.tt.titleMedium)),
          if (trailing != null) Text(trailing!, style: context.tt.labelMedium?.copyWith(color: context.cs.primary)),
        ]),
      );
}

class _LegendDot extends StatelessWidget {
  const _LegendDot(this.color, this.label);
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(label, style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
      ]);
}

Widget _shareButton(MatchSession s) => GhostButton(label: 'Share scorecard', icon: Icons.ios_share_rounded, onPressed: () => Share.share(ScorecardText.build(s)));

Widget _motmCard(BuildContext context, MatchSession s, {bool neutralBackground = false}) {
  final award = ManOfTheMatch.compute(s);
  if (award == null) return const SizedBox.shrink();
  // Same box as the scoring screen's match-complete card.
  return AppCard(
    color: context.hz.gold.withOpacity(0.12),
    borderColor: context.hz.gold.withOpacity(0.5),
    padding: const EdgeInsets.all(14),
    child: Row(children: [
      Icon(Icons.military_tech_rounded, color: context.hz.gold, size: 30),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('MAN OF THE MATCH', style: context.tt.labelSmall),
          Text(award.playerName, style: context.tt.titleMedium),
          Text('${award.teamName} · ${award.summary}', style: context.tt.bodySmall),
        ]),
      ),
    ]),
  );
}

// =====================================================================================
// Summary tab (public match)
// =====================================================================================

/// Colour of the big score figures: pure white on dark, pure black on light (as in the original).
Color figureValueColor(BuildContext context) => context.isDark ? Colors.white : Colors.black;

/// The solid score box at the top of the summary: no gradient, glow or accent line.
class _ScoreboardCard extends StatelessWidget {
  const _ScoreboardCard({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return LayoutBuilder(builder: (context, c) {
      final scale = (c.maxWidth / 380).clamp(0.78, 1.0);
      return Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(horizontal: 18 * scale, vertical: 20 * scale),
        decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(20), border: Border.all(color: cs.outlineVariant)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(height: 12 * scale), children[i]],
        ]),
      );
    });
  }
}

// Column widths for the batter / bowler figures: four narrow columns and one wider (SR / Eco).
const _figW = 34.0, _figWide = 46.0;

/// Header row of a batters / bowler section: [title] on the left, the figure labels on the right.
Widget figureHeaderRow(BuildContext context, String title, List<String> labels) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(children: [
        Expanded(child: Text(title, style: context.tt.labelLarge?.copyWith(color: context.cs.onSurface, fontWeight: FontWeight.w600))),
        for (final (i, l) in labels.indexed)
          SizedBox(
            width: i == labels.length - 1 ? _figWide : _figW,
            child: Text(l, textAlign: TextAlign.center, style: context.tt.labelLarge?.copyWith(color: context.cs.onSurface, fontWeight: FontWeight.w500)),
          ),
      ]),
    );

/// The figures of one batter / bowler row. [strong] is the column shown in the normal text colour
/// (runs / wickets); the rest stay grey.
List<Widget> figureCells(BuildContext context, List<String> values, {int? strong}) => [
      for (final (i, v) in values.indexed)
        SizedBox(
          width: i == values.length - 1 ? _figWide : _figW,
          child: Text(v, textAlign: TextAlign.center, style: context.tt.titleSmall?.copyWith(color: i == strong ? context.cs.onSurface : context.cs.onSurfaceVariant)),
        ),
    ];

class MatchSummaryPage extends StatelessWidget {
  const MatchSummaryPage({super.key, required this.session, required this.isLive});
  final MatchSession session;
  final bool isLive;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final complete = s.status == MatchStatus.complete;
    return _Page(children: [
      if (complete) ...[
        _finalCard(context, s),
        _motmCard(context, s, neutralBackground: true),
        for (final rec in s.innings) _inningsSummaryCard(context, rec),
      ] else if (s.status == MatchStatus.inningsBreak) ...[
        _inningsBreakCard(context, s),
      ] else ...[
        _liveCard(context, s),
        _atTheCrease(context, s),
        if (s.currentState.bowlerId != null) _liveBowlerCard(context, s),
        LastTenStrip(session: s),
      ],
      GhostButton(label: 'Share result', icon: Icons.ios_share_rounded, onPressed: () => shareMatchCard(context, s)),
    ]);
  }

  Widget _finalCard(BuildContext context, MatchSession s) {
    final tt = context.tt;
    return _ScoreboardCard(children: [
      Align(alignment: Alignment.centerLeft, child: AccentBadge('FINAL RESULT', color: context.cs.tertiary)),
      Text(s.resultText() ?? 'Match complete', style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
      const HairlineDivider(),
      for (var i = 0; i < s.innings.length; i++) ...[
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(
            child: Row(children: [
              _teamAvatar(context, s.innings[i].setup.battingTeam.name, s.innings[i].setup.battingTeam.code, 34),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.innings[i].setup.battingTeam.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(_ordinalInnings(i), style: tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
                ]),
              ),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${s.innings[i].state.totalRuns}/${s.innings[i].state.wickets}', style: tt.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: figureValueColor(context))),
            Text('${s.innings[i].state.oversText} overs', style: tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
          ]),
        ]),
        if (i != s.innings.length - 1) const HairlineDivider(),
      ],
    ]);
  }

  Widget _inningsBreakCard(BuildContext context, MatchSession s) {
    final first = s.innings.first.state;
    return AppCard(
      radius: 26,
      padding: const EdgeInsets.all(20),
      color: context.cs.surfaceContainerLow,
      borderColor: context.cs.outlineVariant,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Pill('INNINGS BREAK'),
        const SizedBox(height: 12),
        Text('${s.innings.first.setup.battingTeam.name} scored ${first.totalRuns}/${first.wickets}',
            style: context.tt.titleLarge),
        const SizedBox(height: 4),
        Text('${s.setup.secondBattingTeam.name} need ${first.totalRuns + 1} to win.',
            style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant)),
      ]),
    );
  }

  Widget _liveCard(BuildContext context, MatchSession s) {
    // Keep the Discover live summary visually identical to the scorer's scoreboard hero,
    // while intentionally omitting every scoring control.
    final st = s.currentState;
    final rec = s.currentInnings;
    final target = st.setup.target;
    final ballsLeft = st.rules.maxBallsPerInnings - st.legalBalls;
    final need = target == null ? null : target - st.totalRuns;
    final rrr = (need != null && ballsLeft > 0) ? need * st.rules.ballsPerOver / ballsLeft : null;
    return AppCard(
      radius: 26,
      padding: const EdgeInsets.all(20),
      color: context.cs.surfaceContainerLow,
      borderColor: context.cs.outlineVariant,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          _teamAvatar(context, rec.setup.battingTeam.name, rec.setup.battingTeam.code, 30),
          const SizedBox(width: 10),
          Expanded(child: Text('${rec.setup.battingTeam.name} batting', style: context.tt.titleSmall)),
          Pill(s.innings.length == 1 ? '1ST INNINGS' : '2ND INNINGS'),
          if (st.isFreeHit) ...[const SizedBox(width: 6), Pill('FREE HIT', color: context.hz.gold, filled: true)],
        ]),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${st.totalRuns}', style: const TextStyle(fontSize: 64, fontWeight: FontWeight.w800, height: 1, letterSpacing: -2)),
          Text('/${st.wickets}', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: context.cs.onSurfaceVariant, height: 1.5)),
          const Spacer(),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${st.oversText} ov', style: context.tt.titleMedium),
            Text('of ${st.rules.oversPerInnings}', style: context.tt.bodySmall),
          ]),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 6, children: [
          Pill('CRR ${st.runRate.toStringAsFixed(2)}', color: context.cs.onSurfaceVariant),
          if (target != null) Pill('TARGET $target', color: context.cs.primary),
          if (need != null && need > 0) Pill('NEED $need FROM $ballsLeft', color: context.hz.gold),
          if (rrr != null) Pill('RRR ${rrr.toStringAsFixed(2)}', color: context.cs.onSurfaceVariant),
        ]),
      ]),
    );
  }

  Widget _figure(BuildContext context, String label, String value) => SizedBox(
        width: 30,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(label, textAlign: TextAlign.center, style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
          const SizedBox(height: 1),
          Text(value, textAlign: TextAlign.center, style: context.tt.titleMedium?.copyWith(color: figureValueColor(context))),
        ]),
      );

  Widget _batterRow(BuildContext context, InningsRecord rec, int? id, bool onStrike) {
    final st = rec.state;
    final stats = id == null ? null : st.batterStats[id];
    final name = id == null ? 'Waiting for batter' : (rec.setup.battingTeam.playerById(id)?.name ?? 'Unknown player');
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        TeamAvatar(name: name, size: 38),
        const SizedBox(width: 12),
        Expanded(
          child: Row(children: [
            if (onStrike) ...[Text('🏏', style: context.tt.titleMedium), const SizedBox(width: 6)],
            Flexible(child: Text(name, style: context.tt.titleSmall?.copyWith(fontWeight: onStrike ? FontWeight.w700 : FontWeight.w400), overflow: TextOverflow.ellipsis)),
          ]),
        ),
        if (stats == null)
          Text('—', style: context.tt.titleMedium?.copyWith(color: context.cs.onSurface))
        else
          Row(mainAxisSize: MainAxisSize.min, children: [
            _figure(context, 'R', '${stats.runs}'),
            const SizedBox(width: 10),
            _figure(context, 'B', '${stats.ballsFaced}'),
            const SizedBox(width: 10),
            _figure(context, '4s', '${stats.fours}'),
            const SizedBox(width: 10),
            _figure(context, '6s', '${stats.sixes}'),
          ]),
      ]),
    );
  }

  Widget _atTheCrease(BuildContext context, MatchSession s) {
    final rec = s.currentInnings;
    final st = rec.state;
    Widget batter(int? id, bool onStrike) {
      if (id == null) return const SizedBox.shrink();
      final stats = st.batterStats[id];
      if (stats == null) return const SizedBox.shrink();
      final name = rec.setup.battingTeam.playerById(id)?.name ?? '?';
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Icon(onStrike ? Icons.sports_cricket : Icons.circle_outlined, size: 16,
              color: onStrike ? context.cs.primary : context.cs.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(child: Text(name, style: context.tt.titleSmall?.copyWith(
            fontWeight: onStrike ? FontWeight.w800 : FontWeight.w600), overflow: TextOverflow.ellipsis)),
          ...figureCells(context, ['${stats.runs}', '${stats.ballsFaced}', '${stats.fours}', '${stats.sixes}', stats.strikeRate.toStringAsFixed(1)], strong: 0),
        ]),
      );
    }

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(children: [
        figureHeaderRow(context, 'Batters', const ['R', 'B', '4s', '6s', 'SR']),
        batter(st.strikerId, true),
        if (st.strikerId != null && st.nonStrikerId != null) const Divider(height: 1),
        batter(st.nonStrikerId, false),
      ]),
    );
  }

  Widget _liveBowlerCard(BuildContext context, MatchSession s) {
    final rec = s.currentInnings;
    final st = rec.state;
    final id = st.bowlerId;
    if (id == null) return const SizedBox.shrink();
    final b = st.bowlerStats[id];
    if (b == null) return const SizedBox.shrink();
    final name = rec.setup.bowlingTeam.playerById(id)?.name ?? '?';
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(children: [
        figureHeaderRow(context, 'Bowler', const ['O', 'M', 'R', 'W', 'Eco']),
        Row(children: [
          Icon(Icons.sports_baseball_rounded, size: 18, color: context.cs.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(child: Text(name, style: context.tt.titleSmall, overflow: TextOverflow.ellipsis)),
          ...figureCells(context, [b.oversText(st.rules.ballsPerOver), '${b.maidens}', '${b.runsConceded}', '${b.wickets}', b.economy(st.rules.ballsPerOver).toStringAsFixed(1)], strong: 3),
        ]),
      ]),
    );
  }

  /// Top three batters and bowlers of one innings (port of FinishedMatchSummary).
  Widget _inningsSummaryCard(BuildContext context, InningsRecord rec) {
    final tt = context.tt;
    final cs = context.cs;
    final batters = rec.state.batterStats.values.toList()
      ..sort((a, b) => b.runs != a.runs ? b.runs.compareTo(a.runs) : b.ballsFaced.compareTo(a.ballsFaced));
    final bowlers = rec.state.bowlerStats.values.toList()
      ..sort((a, b) => b.wickets != a.wickets ? b.wickets.compareTo(a.wickets) : a.runsConceded.compareTo(b.runsConceded));
    Widget line(String name, String value) => Row(children: [
          Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant))),
          Text(value, style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w500)),
        ]);
    Widget column(List<Widget> rows) => Column(children: [for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SizedBox(height: 8), rows[i]]]);
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      color: cs.surfaceContainerLow,
      borderColor: cs.outlineVariant,
      radius: 20,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(rec.setup.battingTeam.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: cs.onSurface))),
          Text('${rec.state.totalRuns}-${rec.state.wickets}  (${rec.state.oversText})', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: cs.onSurface)),
        ]),
        const SizedBox(height: 8),
        const HairlineDivider(),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            flex: 108,
            child: column([for (final b in batters.take(3)) line(rec.setup.battingTeam.playerById(b.playerId)?.name ?? 'Player', '${b.runs}(${b.ballsFaced})')]),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 100,
            child: column([for (final b in bowlers.take(3)) line(rec.setup.bowlingTeam.playerById(b.playerId)?.name ?? 'Bowler', '${b.wickets}-${b.runsConceded}')]),
          ),
        ]),
      ]),
    );
  }
}

/// Last ten deliveries of the current innings, oldest to newest (port of RecentBalls).
/// Tapping it opens the editor for earlier deliveries when [onTap] is given.
class LastTenStrip extends StatelessWidget {
  const LastTenStrip({super.key, required this.session, this.onTap});
  final MatchSession session;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final balls = [
      for (final e in session.currentInnings.events)
        if (e is BallBowled) e.delivery,
    ];
    final last = balls.length > 10 ? balls.sublist(balls.length - 10) : balls;
    final box = Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(16), border: Border.all(color: cs.outlineVariant)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('LAST 10 DELIVERIES', style: context.tt.labelSmall?.copyWith(color: cs.primary)),
          Text('oldest → newest', style: context.tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
        ]),
        const SizedBox(height: 7),
        Row(children: [
          for (var i = 0; i < 10; i++) ...[
            if (i > 0) const SizedBox(width: 5),
            Expanded(child: _bubble(context, i - (10 - last.length) >= 0 ? last[i - (10 - last.length)] : null)),
          ],
        ]),
      ]),
    );
    if (onTap == null) return box;
    return Material(color: Colors.transparent, borderRadius: BorderRadius.circular(16), child: InkWell(borderRadius: BorderRadius.circular(16), onTap: onTap, child: box));
  }

  Widget _bubble(BuildContext context, Delivery? d) {
    final cs = context.cs;
    final dark = context.isDark;
    final isWicket = d?.wicket != null;
    final isYellow = d != null && (d.runsOffBat == 6 || d.extra != ExtraType.none);
    final isFour = d != null && d.runsOffBat == 4;
    final Color tint;
    if (d == null) {
      tint = cs.outlineVariant;
    } else if (isWicket) {
      tint = cs.error;
    } else if (isYellow) {
      tint = (d.runsOffBat == 6 && dark) ? const Color(0xFFFFC857) : cs.tertiary;
    } else if (isFour) {
      tint = const Color(0xFF4CAF50);
    } else {
      tint = cs.onSurfaceVariant;
    }
    final strong = d != null && (isWicket || isYellow || isFour);
    final Color text;
    if (d == null) {
      text = tint;
    } else if (isWicket || isFour) {
      text = Colors.white;
    } else if (isYellow) {
      text = dark ? cs.onTertiary : Colors.white;
    } else {
      text = tint;
    }
    return AspectRatio(
      aspectRatio: 1,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: strong ? tint : tint.withOpacity(d == null ? 0.25 : 0.14)),
        child: d == null
            ? null
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(padding: const EdgeInsets.all(2), child: Text(ballBubbleLabel(d), maxLines: 1, style: context.tt.labelSmall?.copyWith(fontWeight: FontWeight.w700, color: text))),
              ),
      ),
    );
  }
}

// =====================================================================================
// Scorecard tab
// =====================================================================================

/// [full] adds the scoreboard, man of the match, share and run progression above the tables
/// (this is the first tab of the scorer's More screen). Without it, just the innings tables.
class MatchScorecardPage extends StatefulWidget {
  const MatchScorecardPage({super.key, required this.session, this.full = false});
  final MatchSession session;
  final bool full;
  @override
  State<MatchScorecardPage> createState() => _MatchScorecardPageState();
}

class _MatchScorecardPageState extends State<MatchScorecardPage> {
  int _selected = 0;

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final shown = _selected.clamp(0, s.innings.length - 1);
    return _Page(children: [
      if (widget.full) ...[
        _header(context, s),
        _motmCard(context, s),
        _shareButton(s),
        WormCard(session: s, title: 'Run progression'),
      ],
      _InningsSwitcher(session: s, selected: shown, onSelected: (i) => setState(() => _selected = i), withScore: true),
      InningsTables(rec: s.innings[shown], showHeader: !widget.full),
    ]);
  }

  Widget _header(BuildContext context, MatchSession s) {
    final complete = s.status == MatchStatus.complete;
    final badge = complete ? 'FINAL' : (s.status == MatchStatus.inningsBreak ? 'INNINGS BREAK' : 'LIVE');
    return AppCard(
      radius: 22,
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Pill(badge, color: complete ? context.hz.gold : context.cs.primary),
        const SizedBox(height: 12),
        for (final rec in s.innings)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              _teamAvatar(context, rec.setup.battingTeam.name, rec.setup.battingTeam.code, 34),
              const SizedBox(width: 10),
              Expanded(child: Text(rec.setup.battingTeam.name, style: context.tt.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis)),
              Text('${rec.state.totalRuns}/${rec.state.wickets}', style: context.tt.headlineSmall),
              const SizedBox(width: 6),
              Text('(${rec.state.oversText})', style: context.tt.bodySmall),
            ]),
          ),
        Text(s.resultText() ?? (s.status == MatchStatus.inningsBreak ? 'Innings break' : 'Match in progress'), style: context.tt.titleSmall),
      ]),
    );
  }
}

// =====================================================================================
// Stats tab (public match)
// =====================================================================================

class MatchStatsPage extends StatelessWidget {
  const MatchStatsPage({super.key, required this.session});
  final MatchSession session;

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    return _Page(children: [
      WormCard(session: session, title: 'Run progression'),
      for (final rec in session.innings)
        Builder(builder: (context) {
          final topBatter = rec.state.batterStats.values.isEmpty ? null : rec.state.batterStats.values.reduce((a, b) => b.runs > a.runs ? b : a);
          final bowlers = rec.state.bowlerStats.values.toList()
            ..sort((a, b) => b.wickets != a.wickets ? b.wickets.compareTo(a.wickets) : a.runsConceded.compareTo(b.runsConceded));
          final topBowler = bowlers.isEmpty ? null : bowlers.first;
          Widget row(String label, String name, String value) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(label, style: tt.labelSmall),
                      Text(name, style: tt.titleSmall, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                  Text(value, style: tt.titleMedium),
                ]),
              );
          return AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${rec.setup.battingTeam.name} · innings stats', style: tt.titleMedium),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: Stat('Total', '${rec.state.totalRuns}/${rec.state.wickets}', big: true)),
                Stat('Overs', rec.state.oversText, big: true, align: CrossAxisAlignment.end),
              ]),
              const Divider(height: 22),
              if (topBatter != null) row('Top batter', rec.setup.battingTeam.playerById(topBatter.playerId)?.name ?? 'Player', '${topBatter.runs} (${topBatter.ballsFaced})'),
              if (topBatter != null) const Divider(height: 1),
              if (topBowler != null) row('Best bowling', rec.setup.bowlingTeam.playerById(topBowler.playerId)?.name ?? 'Bowler', '${topBowler.wickets}-${topBowler.runsConceded}'),
              if (topBowler != null) const Divider(height: 1),
              Padding(padding: const EdgeInsets.only(top: 10), child: Text('Extras: ${rec.state.extras.total}', style: tt.bodyMedium)),
            ]),
          );
        }),
    ]);
  }
}

// =====================================================================================
// Commentary / Balls tab
// =====================================================================================

/// Ball-by-ball commentary, grouped by over. This is the "Balls" tab on public matches and
/// the "Commentary" tab of the scorer's More screen.
class MatchCommentaryPage extends StatefulWidget {
  const MatchCommentaryPage({super.key, required this.session});
  final MatchSession session;
  @override
  State<MatchCommentaryPage> createState() => _MatchCommentaryPageState();
}

class _MatchCommentaryPageState extends State<MatchCommentaryPage> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final any = s.innings.any((r) => r.events.any((e) => e is BallBowled));
    if (!any) {
      return const _Page(children: [
        EmptyState(icon: Icons.chat_bubble_outline_rounded, title: 'No commentary yet', message: 'Commentary will appear here after the first delivery.'),
      ]);
    }
    final shown = (_selected ?? s.innings.length - 1).clamp(0, s.innings.length - 1);
    return _Page(children: [
      _InningsSwitcher(session: s, selected: shown, onSelected: (i) => setState(() => _selected = i)),
      InningsCommentaryCard(record: s.innings[shown]),
    ]);
  }
}

class InningsCommentaryCard extends StatelessWidget {
  const InningsCommentaryCard({super.key, required this.record});
  final InningsRecord record;

  @override
  Widget build(BuildContext context) {
    final overs = Commentary.overs(record).reversed.toList();
    if (overs.isEmpty) return const SizedBox.shrink();
    final cs = context.cs;
    final total = record.events.whereType<BallBowled>().length;
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _PanelTitle('Ball-by-ball commentary', '$total deliveries'),
        ),
        for (final over in overs) ...[
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: cs.primaryContainer.withOpacity(0.3),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cs.outlineVariant.withOpacity(0.5)),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('Over ${over.number}', style: context.tt.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              Flexible(
                child: Text(
                  '${over.runs} runs${over.wickets > 0 ? ' · ${over.wickets} wkt' : ''}  ·  ${over.scoreRuns}/${over.scoreWickets}',
                  style: context.tt.labelLarge?.copyWith(fontWeight: FontWeight.w800),
                  textAlign: TextAlign.right,
                ),
              ),
            ]),
          ),
          for (var i = 0; i < over.balls.length; i++) ...[
            _CommentaryRow(ball: over.balls[over.balls.length - 1 - i], record: record),
            if (i != over.balls.length - 1) Divider(height: 1, indent: 16, endIndent: 16, color: cs.outlineVariant.withOpacity(0.6)),
          ],
        ],
      ]),
    );
  }
}

class _CommentaryRow extends StatelessWidget {
  const _CommentaryRow({required this.ball, required this.record});
  final CommentaryBall ball;
  final InningsRecord record;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final d = ball.delivery;
    final isWicket = d.wicket != null;
    final isFour = d.runsOffBat == 4 || (d.extra == ExtraType.none && d.extraRuns == 4);
    final isSix = d.runsOffBat == 6 || (d.extra == ExtraType.none && d.extraRuns == 6);

    final badge = isWicket
        ? 'W'
        : switch (d.extra) {
            ExtraType.wide => d.extraRuns > 0 ? 'WD+${d.extraRuns}' : 'WD',
            ExtraType.noBall => d.runsOffBat > 0 ? 'NB+${d.runsOffBat}' : 'NB',
            ExtraType.bye => '${d.extraRuns}B',
            ExtraType.legBye => '${d.extraRuns}LB',
            ExtraType.noBallBye => 'NB+${d.extraRuns}B',
            ExtraType.noBallLegBye => 'NB+${d.extraRuns}LB',
            ExtraType.none => '${d.runsOffBat}',
          };
    final gold = context.hz.gold;
    final Color bg = isWicket
        ? cs.error
        : (isSix || d.extra != ExtraType.none)
            ? gold
            : isFour
                ? context.hz.success
                : cs.surfaceContainerHigh;
    final Color fg = isWicket || (isFour && !isSix && d.extra == ExtraType.none)
        ? Colors.white
        : (isSix || d.extra != ExtraType.none)
            ? const Color(0xFF14100A)
            : cs.onSurfaceVariant;

    final description = isSix
        ? "Huge. It's a six."
        : isFour
            ? "It's a boundary. Four."
            : (d.runsOffBat == 0 && d.extra == ExtraType.none && !isWicket)
                ? 'Dot ball.'
                : d.runsOffBat > 0
                    ? (d.runsOffBat == 1 ? '1 run.' : '${d.runsOffBat} runs.')
                    : '${describeBallText(d)}.';

    String? wicketLine;
    final w = d.wicket;
    if (w != null) {
      final out = record.setup.battingTeam.playerById(w.batterOutId)?.name;
      final fielder = w.fielderId == null ? null : record.setup.bowlingTeam.playerById(w.fielderId!)?.name;
      final b = StringBuffer(w.type.wire.replaceAll('_', ' '));
      if (out != null && out.isNotEmpty) b.write(' - $out');
      if (fielder != null && fielder.isNotEmpty) b.write(' ($fielder)');
      wicketLine = b.toString();
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Container(
          width: 44,
          padding: const EdgeInsets.symmetric(vertical: 5),
          decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(8)),
          child: Text(ball.overBall, textAlign: TextAlign.center, style: context.tt.labelSmall?.copyWith(fontWeight: FontWeight.w800, color: cs.onSurfaceVariant)),
        ),
        const SizedBox(width: 12),
        Container(
          constraints: const BoxConstraints(minWidth: 34),
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
          child: Text(badge, maxLines: 1, style: context.tt.labelMedium?.copyWith(fontWeight: FontWeight.w800, color: fg)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${ball.bowlerName} to ${ball.batterName}', style: context.tt.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            if (!isWicket || d.runsOffBat > 0 || d.extra != ExtraType.none)
              Text(description, style: context.tt.bodySmall?.copyWith(color: cs.onSurfaceVariant.withOpacity(0.8))),
            if (wicketLine != null) Text(wicketLine.toUpperCase(), style: context.tt.bodySmall?.copyWith(color: cs.error, fontWeight: FontWeight.w700)),
          ]),
        ),
      ]),
    );
  }
}

// =====================================================================================
// Insights tab
// =====================================================================================

class MatchInsightsPage extends StatefulWidget {
  const MatchInsightsPage({super.key, required this.session});
  final MatchSession session;
  @override
  State<MatchInsightsPage> createState() => _MatchInsightsPageState();
}

class _MatchInsightsPageState extends State<MatchInsightsPage> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final shown = (_selected ?? s.innings.length - 1).clamp(0, s.innings.length - 1);
    final rec = s.currentInnings;
    final parts = MatchInsights.partnershipDetails(rec);
    final current = parts.isNotEmpty && parts.last.wicketNumber == null ? parts.last : null;
    final withRuns = parts.where((p) => p.runs > 0).toList();
    PartnershipDetail? best;
    for (final p in withRuns) {
      if (best == null || p.runs > best.runs) best = p;
    }
    final required = MatchInsights.requiredRunRate(s);
    final cur = rec.state.runRate;

    return _Page(children: [
      if (required != null)
        Row(children: [
          Expanded(child: _StatTile('Current rate', cur.toStringAsFixed(2), 'runs per over')),
          const SizedBox(width: 10),
          Expanded(child: _StatTile('Required rate', required.toStringAsFixed(2), required > cur ? '${(required - cur).toStringAsFixed(2)} behind' : 'on track')),
        ]),
      _InningsSwitcher(session: s, selected: shown, onSelected: (i) => setState(() => _selected = i)),
      _OverBarChart(record: s.innings[shown]),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _PanelTitle('Match insights', 'LIVE'),
          Row(children: [
            Expanded(child: _StatTile('Partnership', '${current?.runs ?? 0}', '${current?.balls ?? 0} balls')),
            const SizedBox(width: 10),
            Expanded(child: _StatTile('Best stand', best?.runs.toString() ?? '—', best == null ? 'no runs yet' : '${best.balls} balls')),
          ]),
          if (current != null) ...[
            const SizedBox(height: 14),
            PartnershipBar(
              label: 'Current partnership',
              runs: current.runs,
              balls: current.balls,
              nameA: rec.setup.battingTeam.playerById(current.batterAId)?.name ?? 'Player',
              runsA: current.batterARuns,
              ballsA: current.batterABalls,
              nameB: rec.setup.battingTeam.playerById(current.batterBId)?.name ?? 'Player',
              runsB: current.batterBRuns,
              ballsB: current.batterBBalls,
            ),
          ],
          const SizedBox(height: 14),
          _WormGraph(session: s),
        ]),
      ),
    ]);
  }
}

/// Runs in each over; a red dot above a bar is a wicket in that over.
class _OverBarChart extends StatelessWidget {
  const _OverBarChart({required this.record});
  final InningsRecord record;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final rules = record.setup.rules;
    final overs = MatchInsights.overSummaries(record);
    final slots = math.max(rules.oversPerInnings, overs.length).clamp(1, 1000);
    final maxRuns = math.max(overs.fold<int>(0, (a, o) => math.max(a, o.runs)), 6);
    const chartHeight = 130.0;
    final scrolls = slots > 15;
    final st = record.state;
    final inProgress = !st.isComplete && st.legalBalls % rules.ballsPerOver != 0;

    Widget slot(int number) {
      final over = overs.where((o) => o.over == number).firstOrNull;
      final isLast = overs.isNotEmpty && number == overs.last.over;
      final barH = over == null ? 0.0 : math.max(3.0, chartHeight * over.runs / maxRuns);
      final col = Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          height: chartHeight + 34,
          child: over == null
              ? null
              : Align(
                  alignment: Alignment.bottomCenter,
                  child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.end, children: [
                    for (var i = 0; i < over.wickets; i++) Container(margin: const EdgeInsets.only(bottom: 2), width: 7, height: 7, decoration: BoxDecoration(color: cs.error, shape: BoxShape.circle)),
                    Text('${over.runs}', style: context.tt.labelSmall),
                    const SizedBox(height: 3),
                    FractionallySizedBox(
                      widthFactor: 0.7,
                      child: Container(
                        height: barH,
                        decoration: BoxDecoration(
                          color: (isLast && inProgress) ? cs.primary.withOpacity(0.5) : cs.primary,
                          borderRadius: const BorderRadius.only(topLeft: Radius.circular(4), topRight: Radius.circular(4)),
                        ),
                      ),
                    ),
                  ]),
                ),
        ),
        const SizedBox(height: 3),
        Text('$number', style: context.tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
      ]);
      return scrolls ? SizedBox(width: 26, child: col) : Expanded(child: col);
    }

    final bars = Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (var n = 1; n <= slots; n++) ...[
        if (n > 1) const SizedBox(width: 4),
        slot(n),
      ],
    ]);

    OverSummary? best;
    for (final o in overs) {
      if (best == null || o.runs > best.runs) best = o;
    }

    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _PanelTitle('Runs per over', record.setup.battingTeam.name),
        if (overs.isEmpty)
          Text('No balls bowled yet.', style: context.tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant))
        else ...[
          scrolls ? SingleChildScrollView(scrollDirection: Axis.horizontal, child: bars) : bars,
          const SizedBox(height: 10),
          Wrap(spacing: 14, children: [_LegendDot(cs.primary, 'Runs in the over'), _LegendDot(cs.error, 'Wicket')]),
          if (best != null && best.runs > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Best over: ${best.runs} runs (over ${best.over})', style: context.tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ),
        ],
      ]),
    );
  }
}

/// Card wrapper around the worm graph.
class WormCard extends StatelessWidget {
  const WormCard({super.key, required this.session, required this.title});
  final MatchSession session;
  final String title;
  @override
  Widget build(BuildContext context) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_PanelTitle(title), _WormGraph(session: session)]),
      );
}

/// Cumulative runs against overs, one line per innings, wickets as red dots, target as dashed line.
class _WormGraph extends StatelessWidget {
  const _WormGraph({required this.session});
  final MatchSession session;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final rules = session.currentState.rules;
    final series = [for (final r in session.innings) MatchInsights.wormPoints(r)];
    final falls = [for (final r in session.innings) r.state.fallOfWickets];
    final target = session.target;
    final colors = [for (var i = 0; i < series.length; i++) series.length == 1 ? cs.primary : (i == 0 ? cs.onSurfaceVariant : cs.primary)];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: 170,
        width: double.infinity,
        child: CustomPaint(
          painter: _WormPainter(
            series: series,
            falls: falls,
            colors: colors,
            totalBalls: math.max(1, rules.maxBallsPerInnings),
            target: target,
            grid: cs.outlineVariant.withOpacity(0.6),
            wicket: cs.error,
            targetColor: cs.tertiary,
          ),
        ),
      ),
      const SizedBox(height: 4),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text('0', style: context.tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
        Text('${rules.oversPerInnings} overs', style: context.tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 14, runSpacing: 6, children: [
        for (var i = 0; i < session.innings.length; i++) _LegendDot(colors[i], session.innings[i].setup.battingTeam.name),
        _LegendDot(cs.error, 'Wicket'),
        if (target != null && session.status != MatchStatus.complete) _LegendDot(cs.tertiary, 'Target'),
      ]),
    ]);
  }
}

class _WormPainter extends CustomPainter {
  _WormPainter({required this.series, required this.falls, required this.colors, required this.totalBalls, required this.target, required this.grid, required this.wicket, required this.targetColor});
  final List<List<WormPoint>> series;
  final List<List<FallOfWicket>> falls;
  final List<Color> colors;
  final int totalBalls;
  final int? target;
  final Color grid, wicket, targetColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    var maxRuns = 10;
    for (final s in series) {
      for (final p in s) {
        maxRuns = math.max(maxRuns, p.runs);
      }
    }
    if (target != null) maxRuns = math.max(maxRuns, target!);
    double x(int balls) => w * balls / totalBalls;
    double y(int runs) => h - h * runs / maxRuns;

    final gridPaint = Paint()..color = grid..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final gy = h * i / 4;
      canvas.drawLine(Offset(0, gy), Offset(w, gy), gridPaint);
    }
    if (target != null) {
      final tp = Paint()..color = targetColor..strokeWidth = 1.5;
      final ty = y(target!);
      for (double dx = 0; dx < w; dx += 24) {
        canvas.drawLine(Offset(dx, ty), Offset(math.min(dx + 14, w), ty), tp);
      }
    }
    for (var i = 0; i < series.length; i++) {
      final points = series[i];
      if (points.isEmpty) continue;
      final path = Path();
      for (var j = 0; j < points.length; j++) {
        final p = points[j];
        if (j == 0) {
          path.moveTo(x(p.balls), y(p.runs));
        } else {
          path.lineTo(x(p.balls), y(p.runs));
        }
      }
      canvas.drawPath(path, Paint()..color = colors[i]..style = PaintingStyle.stroke..strokeWidth = 3..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
      for (final f in falls[i]) {
        canvas.drawCircle(Offset(x(f.legalBallsBowled), y(f.teamRuns)), 4.5, Paint()..color = wicket);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WormPainter old) => true;
}

// =====================================================================================
// Match details tab
// =====================================================================================

class MatchDetailsPage extends StatelessWidget {
  const MatchDetailsPage({super.key, required this.session});
  final MatchSession session;

  @override
  Widget build(BuildContext context) {
    final d = session.setup.details;
    const notAdded = 'Not added';
    final start = d.startMillis == null ? null : DateTime.fromMillisecondsSinceEpoch(d.startMillis!);
    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(children: [
            Text(label, style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant)),
            const SizedBox(width: 12),
            Expanded(child: Text(value, textAlign: TextAlign.end, style: context.tt.bodyMedium?.copyWith(fontWeight: FontWeight.w700))),
          ]),
        );
    return _Page(children: [
      AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(children: [
          row('Date', start == null ? notAdded : DateFormat('EEE, d MMM yyyy').format(start)),
          const Divider(height: 1),
          row('Time', start == null ? notAdded : DateFormat('h:mm a').format(start)),
          const Divider(height: 1),
          row('Venue', d.venue.trim().isEmpty ? notAdded : d.venue.trim()),
          const Divider(height: 1),
          row('Match type', d.type.label),
          if (d.type == MatchType.tournament) ...[
            const Divider(height: 1),
            row('Tournament', d.tournamentName.trim().isEmpty ? notAdded : d.tournamentName.trim()),
          ],
        ]),
      ),
    ]);
  }
}

// =====================================================================================
// Head-to-head tab (public match)
// =====================================================================================

class _H2H {
  _H2H(this.played, this.winsA, this.winsB, this.ties, this.runsA, this.runsB);
  final int played, winsA, winsB, ties, runsA, runsB;
}

_H2H computeHeadToHead(List<PublicMatch> matches, {required String teamAId, required String teamBId, required String teamAName, required String teamBName}) {
  var played = 0, winsA = 0, winsB = 0, ties = 0, runsA = 0, runsB = 0;
  bool sameName(String a, String b) => a.toLowerCase() == b.toLowerCase();
  final haveCodes = teamAId.isNotEmpty && teamBId.isNotEmpty;
  for (final item in matches) {
    final decoded = item.session;
    if (decoded == null) continue;
    final a = decoded.setup.teamA, b = decoded.setup.teamB;
    final aCode = item.teamACode.isEmpty ? a.code : item.teamACode;
    final bCode = item.teamBCode.isEmpty ? b.code : item.teamBCode;
    // Permanent team codes win: same-name teams with different codes are never mixed in.
    final direct = haveCodes ? (aCode == teamAId && bCode == teamBId) : (sameName(a.name, teamAName) && sameName(b.name, teamBName));
    final reverse = haveCodes ? (aCode == teamBId && bCode == teamAId) : (sameName(a.name, teamBName) && sameName(b.name, teamAName));
    if (!direct && !reverse) continue;
    if (decoded.status != MatchStatus.complete) continue;
    played++;
    final targetACode = direct ? aCode : bCode;
    final targetBCode = direct ? bCode : aCode;
    final aTeam = direct ? a : b;
    final bTeam = direct ? b : a;
    runsA += decoded.innings
        .where((i) => targetACode.isNotEmpty ? i.setup.battingTeam.code == targetACode : sameName(i.setup.battingTeam.name, aTeam.name))
        .fold<int>(0, (sum, i) => sum + i.state.totalRuns);
    runsB += decoded.innings
        .where((i) => targetBCode.isNotEmpty ? i.setup.battingTeam.code == targetBCode : sameName(i.setup.battingTeam.name, bTeam.name))
        .fold<int>(0, (sum, i) => sum + i.state.totalRuns);
    final winnerId = switch (decoded.result) {
      WonByRuns(:final winnerTeamId) => winnerTeamId,
      WonByWickets(:final winnerTeamId) => winnerTeamId,
      _ => null,
    };
    if (winnerId == aTeam.id) {
      winsA++;
    } else if (winnerId == bTeam.id) {
      winsB++;
    } else if (decoded.result is TieResult) {
      ties++;
    }
  }
  return _H2H(played, winsA, winsB, ties, runsA, runsB);
}

class MatchHeadToHeadPage extends StatefulWidget {
  const MatchHeadToHeadPage({super.key, required this.session, required this.match, required this.loader});
  final MatchSession session;
  final PublicMatch match;
  final Future<List<PublicMatch>> Function() loader;
  @override
  State<MatchHeadToHeadPage> createState() => _MatchHeadToHeadPageState();
}

class _MatchHeadToHeadPageState extends State<MatchHeadToHeadPage> {
  List<PublicMatch> _matches = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    List<PublicMatch> list = const [];
    try {
      list = await widget.loader();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _matches = list;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final s = widget.session;
    final m = widget.match;
    final aName = s.setup.teamA.name, bName = s.setup.teamB.name;
    final t = computeHeadToHead(
      _matches,
      teamAId: s.setup.teamA.code.isNotEmpty ? s.setup.teamA.code : m.teamACode,
      teamBId: s.setup.teamB.code.isNotEmpty ? s.setup.teamB.code : m.teamBCode,
      teamAName: aName,
      teamBName: bName,
    );
    if (t.played == 0) {
      return const _Page(children: [
        EmptyState(icon: Icons.compare_arrows_rounded, title: 'No head-to-head records yet', message: 'Completed public matches between these teams will appear here.'),
      ]);
    }
    final cs = context.cs;
    final colorB = context.hz.success;
    Widget team(String name, String code, int wins, Color c) => Expanded(
          child: Column(children: [
            _teamAvatar(context, name, code, 58),
            const SizedBox(height: 8),
            Text(name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.tt.titleSmall),
            const SizedBox(height: 2),
            Text('$wins wins', style: context.tt.bodyMedium?.copyWith(color: c, fontWeight: FontWeight.w700)),
          ]),
        );
    Widget bar(int a, int b, int tie, double height) {
      final parts = <Widget>[
        if (a > 0) Expanded(flex: a, child: Container(color: cs.primary)),
        if (a > 0 && (b > 0 || tie > 0)) const SizedBox(width: 3),
        if (b > 0) Expanded(flex: b, child: Container(color: colorB)),
        if (b > 0 && tie > 0) const SizedBox(width: 3),
        if (tie > 0) Expanded(flex: tie, child: Container(color: cs.outline)),
      ];
      return ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(height: height, child: Row(children: parts.isEmpty ? [Expanded(child: Container(color: cs.surfaceContainerHigh))] : parts)));
    }

    return _Page(children: [
      AppCard(
        radius: 24,
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('TEAM RIVALRY', style: context.tt.labelSmall?.copyWith(color: cs.primary, fontWeight: FontWeight.w800)),
                Text('Head-to-head', style: context.tt.titleLarge),
              ]),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(12)),
              child: Column(children: [
                Text('${t.played}', style: context.tt.titleLarge?.copyWith(color: cs.onPrimaryContainer)),
                Text('PLAYED', style: context.tt.labelSmall?.copyWith(color: cs.onPrimaryContainer)),
              ]),
            ),
          ]),
          const SizedBox(height: 18),
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            team(aName, s.setup.teamA.code.isNotEmpty ? s.setup.teamA.code : m.teamACode, t.winsA, cs.primary),
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: cs.surfaceContainerHigh, shape: BoxShape.circle),
              child: Text('VS', style: context.tt.labelMedium?.copyWith(fontWeight: FontWeight.w800)),
            ),
            team(bName, s.setup.teamB.code.isNotEmpty ? s.setup.teamB.code : m.teamBCode, t.winsB, colorB),
          ]),
          const SizedBox(height: 18),
          Text('MATCH OUTCOMES', style: context.tt.labelSmall),
          const SizedBox(height: 8),
          bar(t.winsA, t.winsB, t.ties, 10),
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('${t.winsA} ${t.winsA == 1 ? 'win' : 'wins'}', style: context.tt.labelMedium?.copyWith(color: cs.primary)),
            Text('${t.ties} ${t.ties == 1 ? 'tie' : 'ties'}', style: context.tt.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
            Text('${t.winsB} ${t.winsB == 1 ? 'win' : 'wins'}', style: context.tt.labelMedium?.copyWith(color: colorB)),
          ]),
          const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Divider(height: 1)),
          Row(children: [
            Expanded(child: Text('Aggregate runs', style: context.tt.titleMedium)),
            Text('${t.runsA + t.runsB} total', style: context.tt.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
          ]),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(aName, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                Text('${t.runsA}', style: context.tt.headlineSmall?.copyWith(color: cs.primary)),
              ]),
            ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(bName, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                Text('${t.runsB}', style: context.tt.headlineSmall?.copyWith(color: colorB)),
              ]),
            ),
          ]),
          const SizedBox(height: 8),
          bar(math.max(1, t.runsA), math.max(1, t.runsB), 0, 7),
        ]),
      ),
    ]);
  }
}
