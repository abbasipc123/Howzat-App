import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/scorecard_text.dart';
import '../domain/insights.dart';
import 'insights_screen.dart';
import 'share_exports.dart';
import '../domain/session.dart';
import '../state/app_controller.dart';

class ScorecardScreen extends StatelessWidget {
  const ScorecardScreen({super.key, this.session, this.live = false});

  /// When set, shows this match (read-only public view) instead of the one being scored.
  final MatchSession? session;
  final bool live;
  @override
  Widget build(BuildContext context) {
    final s = session ?? context.watch<AppController>().session;
    if (s == null) return const Scaffold(body: SizedBox.shrink());
    return DefaultTabController(
      length: s.innings.length,
      initialIndex: s.innings.length - 1,
      child: Scaffold(
        appBar: AppBar(
          title: Text(ScorecardText.title(s), style: context.tt.titleMedium),
          actions: [
            IconButton(icon: const Icon(Icons.picture_as_pdf_rounded), tooltip: 'Share scorecard as PDF', onPressed: () => shareMatchPdf(context, s)),
            IconButton(icon: const Icon(Icons.image_rounded), tooltip: 'Share result image', onPressed: () => shareMatchCard(context, s)),
            IconButton(icon: const Icon(Icons.insights_rounded), tooltip: 'Insights', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => InsightsScreen(session: s)))),
            IconButton(icon: const Icon(Icons.ios_share_rounded), tooltip: 'Share scorecard text', onPressed: () => Share.share(ScorecardText.build(s))),
          ],
          bottom: TabBar(
            indicatorColor: context.cs.primary,
            labelColor: context.cs.primary,
            unselectedLabelColor: context.cs.onSurfaceVariant,
            tabs: [for (final r in s.innings) Tab(text: r.setup.battingTeam.name)],
          ),
        ),
        body: Column(children: [
          if (live && s.resultText() == null)
            const Padding(padding: EdgeInsets.fromLTRB(16, 12, 16, 0), child: Align(alignment: Alignment.centerLeft, child: Pill('LIVE - UPDATING', dot: true, color: Color(0xFFFF5C6A)))),
          if (s.resultText() != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: AppCard(
                color: context.cs.primaryContainer.withOpacity(0.5),
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Icon(Icons.emoji_events_rounded, color: context.hz.gold),
                  const SizedBox(width: 12),
                  Expanded(child: Text(s.resultText()!, style: context.tt.titleSmall)),
                ]),
              ),
            ),
          if (ManOfTheMatch.compute(s) != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: AppCard(
                color: context.hz.gold.withOpacity(0.12),
                borderColor: context.hz.gold.withOpacity(0.5),
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Icon(Icons.military_tech_rounded, color: context.hz.gold, size: 28),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('MAN OF THE MATCH', style: context.tt.labelSmall),
                    Text(ManOfTheMatch.compute(s)!.playerName, style: context.tt.titleSmall),
                    Text(ManOfTheMatch.compute(s)!.summary, style: context.tt.bodySmall),
                  ])),
                ]),
              ),
            ),
          Expanded(child: TabBarView(children: [for (final r in s.innings) _Innings(rec: r)])),
        ]),
      ),
    );
  }
}

class _Innings extends StatelessWidget {
  const _Innings({required this.rec});
  final InningsRecord rec;

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 40), children: [InningsTables(rec: rec)]);
}

/// Batting, bowling and fall-of-wickets tables of one innings. Shared by every scorecard view.
class InningsTables extends StatelessWidget {
  const InningsTables({super.key, required this.rec});
  final InningsRecord rec;

  @override
  Widget build(BuildContext context) {
    final st = rec.state;
    final bpo = st.rules.ballsPerOver;
    final tt = context.tt;
    TextStyle? head() => tt.labelSmall;

    Widget cell(String t, {double w = 40, TextStyle? style, TextAlign align = TextAlign.right}) =>
        SizedBox(width: w, child: Text(t, textAlign: align, style: style ?? tt.bodyMedium));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppCard(
        child: Row(children: [
          Expanded(child: Text(rec.setup.battingTeam.name, style: tt.titleMedium)),
          Text('${st.totalRuns}/${st.wickets}', style: tt.headlineSmall),
          Text('  (${st.oversText} ov)', style: tt.bodySmall),
        ]),
      ),
      const SectionHeader('Batting'),
      AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(children: [
          Row(children: [
            Expanded(child: Text('BATTER', style: head())),
            cell('R', style: head()), cell('B', style: head()), cell('4s', w: 30, style: head()), cell('6s', w: 30, style: head()), cell('SR', w: 48, style: head()),
          ]),
          const Divider(height: 18),
          for (final id in st.batterStats.keys)
            Builder(builder: (c) {
              final b = st.batterStats[id]!;
              final name = rec.setup.battingTeam.playerById(id)?.name ?? '?';
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name, style: tt.titleSmall, overflow: TextOverflow.ellipsis),
                      Text(ScorecardText.dismissalText(rec, b), style: tt.bodySmall),
                    ]),
                  ),
                  cell('${b.runs}', style: tt.titleSmall), cell('${b.ballsFaced}'), cell('${b.fours}', w: 30), cell('${b.sixes}', w: 30),
                  cell(b.ballsFaced == 0 ? '-' : b.strikeRate.toStringAsFixed(1), w: 48),
                ]),
              );
            }),
          if (st.unusedBatterIds.isNotEmpty) ...[
            const Divider(height: 18),
            Align(
              alignment: Alignment.centerLeft,
              child: Text('Yet to bat: ${st.unusedBatterIds.map((id) => rec.setup.battingTeam.playerById(id)?.name ?? '?').join(', ')}', style: tt.bodySmall),
            ),
          ],
          const Divider(height: 18),
          Row(children: [
            Expanded(child: Text('Extras', style: tt.bodyMedium)),
            Text('${st.extras.total}', style: tt.titleSmall),
            Text('  (w ${st.extras.wides}, nb ${st.extras.noBalls}, b ${st.extras.byes}, lb ${st.extras.legByes})', style: tt.bodySmall),
          ]),
        ]),
      ),
      SectionHeader('Bowling · ${rec.setup.bowlingTeam.name}'),
      AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(children: [
          Row(children: [
            Expanded(child: Text('BOWLER', style: head())),
            cell('O', style: head()), cell('M', w: 30, style: head()), cell('R', style: head()), cell('W', w: 30, style: head()), cell('ECO', w: 48, style: head()),
          ]),
          const Divider(height: 18),
          for (final id in st.bowlerStats.keys)
            Builder(builder: (c) {
              final b = st.bowlerStats[id]!;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(children: [
                  Expanded(child: Text(rec.setup.bowlingTeam.playerById(id)?.name ?? '?', style: tt.titleSmall, overflow: TextOverflow.ellipsis)),
                  cell(b.oversText(bpo)), cell('${b.maidens}', w: 30), cell('${b.runsConceded}'), cell('${b.wickets}', w: 30, style: tt.titleSmall),
                  cell(b.economy(bpo).toStringAsFixed(1), w: 48),
                ]),
              );
            }),
        ]),
      ),
      if (st.fallOfWickets.isNotEmpty) ...[
        const SectionHeader('Fall of wickets'),
        AppCard(
          child: Wrap(spacing: 14, runSpacing: 8, children: [
            for (final f in st.fallOfWickets)
              Text(
                '${f.teamRuns}-${f.wicketNumber} (${rec.setup.battingTeam.playerById(f.batterOutId)?.name ?? '?'}, ${f.legalBallsBowled ~/ bpo}.${f.legalBallsBowled % bpo} ov)',
                style: tt.bodySmall,
              ),
          ]),
        ),
      ],
      ..._partnerships(context),
    ]);
  }

  static String _ordinal(int n) {
    final suffix = (n % 100 >= 11 && n % 100 <= 13)
        ? 'th'
        : switch (n % 10) { 1 => 'st', 2 => 'nd', 3 => 'rd', _ => 'th' };
    return '$n$suffix';
  }

  /// Who batted together and what each contributed (port of the original Partnerships card).
  List<Widget> _partnerships(BuildContext context) {
    final parts = MatchInsights.partnershipDetails(rec);
    if (parts.isEmpty) return const [];
    final tt = context.tt;
    final cs = context.cs;
    final batting = rec.setup.battingTeam;

    Widget one(PartnershipDetail p) {
      final nameA = batting.playerById(p.batterAId)?.name ?? 'Player';
      final nameB = batting.playerById(p.batterBId)?.name ?? 'Player';
      final a = p.batterARuns < 0 ? 0 : p.batterARuns;
      final b = p.batterBRuns < 0 ? 0 : p.batterBRuns;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(p.wicketNumber != null ? '${_ordinal(p.wicketNumber!)} wicket' : 'Unbeaten', style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
          Text('${p.runs} (${p.balls})', style: tt.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: SizedBox(
            height: 6,
            child: Row(children: [
              if (a + b == 0)
                Expanded(child: ColoredBox(color: cs.outlineVariant))
              else ...[
                if (a > 0) Expanded(flex: a, child: ColoredBox(color: cs.primary)),
                if (a > 0 && b > 0) const SizedBox(width: 2),
                if (b > 0) Expanded(flex: b, child: const ColoredBox(color: Color(0xFF008F4C))),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(child: Text('$nameA  ${p.batterARuns}(${p.batterABalls})', maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.bodySmall)),
          const SizedBox(width: 8),
          Expanded(child: Text('$nameB  ${p.batterBRuns}(${p.batterBBalls})', maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end, style: tt.bodySmall)),
        ]),
      ]);
    }

    return [
      const SectionHeader('Partnerships'),
      AppCard(
        child: Column(children: [
          for (var i = 0; i < parts.length; i++) ...[
            if (i > 0) const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: HairlineDivider()),
            one(parts[i]),
          ],
        ]),
      ),
    ];
  }
}
