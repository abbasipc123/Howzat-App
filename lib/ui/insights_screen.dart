import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/insights.dart';
import '../domain/session.dart';
import '../state/app_controller.dart';

class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key, this.session});
  final MatchSession? session;

  @override
  Widget build(BuildContext context) {
    final s = session ?? context.watch<AppController>().session;
    if (s == null) return const Scaffold(body: SizedBox.shrink());
    return DefaultTabController(
      length: s.innings.length,
      initialIndex: s.innings.length - 1,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Match insights'),
          bottom: TabBar(
            indicatorColor: context.cs.primary,
            labelColor: context.cs.primary,
            unselectedLabelColor: context.cs.onSurfaceVariant,
            tabs: [for (final r in s.innings) Tab(text: r.setup.battingTeam.name)],
          ),
        ),
        body: TabBarView(children: [for (final r in s.innings) _InningsInsights(session: s, rec: r)]),
      ),
    );
  }
}

class _InningsInsights extends StatelessWidget {
  const _InningsInsights({required this.session, required this.rec});
  final MatchSession session;
  final InningsRecord rec;

  @override
  Widget build(BuildContext context) {
    final bpo = rec.setup.rules.ballsPerOver;
    final worm = MatchInsights.wormPoints(rec);
    final overs = MatchInsights.overSummaries(rec);
    final parts = MatchInsights.partnershipDetails(rec);
    String bat(int id) => rec.setup.battingTeam.playerById(id)?.name ?? '?';
    final rrr = identical(rec, session.currentInnings) ? MatchInsights.requiredRunRate(session) : null;
    final maxOver = overs.isEmpty ? 1 : overs.map((o) => o.runs).reduce((a, b) => a > b ? a : b).clamp(1, 1000);

    if (rec.events.isEmpty) return const EmptyState(icon: Icons.show_chart_rounded, title: 'No balls bowled yet');
    return ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 40), children: [
      Row(children: [
        Expanded(child: AppCard(child: Stat('Run rate', rec.state.runRate.toStringAsFixed(2), big: true))),
        const SizedBox(width: 10),
        Expanded(child: AppCard(child: Stat('Required', rrr == null ? '-' : rrr.toStringAsFixed(2), big: true))),
      ]),
      const SectionHeader('Runs by over'),
      AppCard(
        child: SizedBox(
          height: 170,
          child: CustomPaint(painter: _WormPainter(worm, bpo, context.cs.primary, context.cs.outlineVariant, context.cs.onSurfaceVariant), size: Size.infinite),
        ),
      ),
      const SectionHeader('Over by over'),
      AppCard(
        child: Column(children: [
          for (final o in overs)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                SizedBox(width: 30, child: Text('${o.over}', style: context.tt.labelMedium)),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(value: o.runs / maxOver, minHeight: 12, backgroundColor: context.cs.surfaceContainerHigh, color: o.wickets > 0 ? context.cs.error : context.cs.primary),
                  ),
                ),
                SizedBox(width: 58, child: Text('${o.runs}${o.wickets > 0 ? ' · ${o.wickets}W' : ''}', textAlign: TextAlign.right, style: context.tt.titleSmall)),
              ]),
            ),
        ]),
      ),
      if (parts.isNotEmpty) ...[
        const SectionHeader('Partnerships'),
        for (final p in parts)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Pill(p.wicketNumber == null ? 'UNBEATEN' : 'WICKET ${p.wicketNumber}', color: p.wicketNumber == null ? context.cs.primary : context.cs.onSurfaceVariant),
                  const Spacer(),
                  Text('${p.runs} runs · ${p.balls} balls', style: context.tt.titleSmall),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: Text('${bat(p.batterAId)}  ${p.batterARuns} (${p.batterABalls})', style: context.tt.bodyMedium)),
                  Expanded(child: Text('${bat(p.batterBId)}  ${p.batterBRuns} (${p.batterBBalls})', textAlign: TextAlign.right, style: context.tt.bodyMedium)),
                ]),
              ]),
            ),
          ),
      ],
    ]);
  }
}

class _WormPainter extends CustomPainter {
  _WormPainter(this.points, this.bpo, this.line, this.grid, this.text);
  final List<WormPoint> points;
  final int bpo;
  final Color line, grid, text;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final maxBalls = points.last.balls == 0 ? 1 : points.last.balls;
    final maxRuns = points.map((p) => p.runs).reduce((a, b) => a > b ? a : b).clamp(1, 100000);
    const pad = 22.0;
    final w = size.width - pad, h = size.height - pad;
    Offset at(WormPoint p) => Offset(pad + w * p.balls / maxBalls, h - h * p.runs / maxRuns);

    final gridPaint = Paint()..color = grid..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = h * i / 4;
      canvas.drawLine(Offset(pad, y), Offset(size.width, y), gridPaint);
    }
    final path = Path()..moveTo(at(points.first).dx, at(points.first).dy);
    for (final p in points.skip(1)) {
      path.lineTo(at(p).dx, at(p).dy);
    }
    final area = Path.from(path)..lineTo(at(points.last).dx, h)..lineTo(pad, h)..close();
    canvas.drawPath(area, Paint()..color = line.withOpacity(0.14));
    canvas.drawPath(path, Paint()..color = line..style = PaintingStyle.stroke..strokeWidth = 3..strokeJoin = StrokeJoin.round);
    for (final p in points) {
      canvas.drawCircle(at(p), 3.5, Paint()..color = line);
    }
    final tp = TextPainter(text: TextSpan(text: '$maxRuns', style: TextStyle(color: text, fontSize: 10)), textDirection: TextDirection.ltr)..layout();
    tp.paint(canvas, const Offset(0, 0));
  }

  @override
  bool shouldRepaint(covariant _WormPainter old) => old.points != points;
}
