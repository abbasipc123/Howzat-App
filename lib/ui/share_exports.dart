import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../domain/insights.dart';
import '../domain/models.dart';
import '../domain/scoring.dart';
import '../state/app_controller.dart';
import 'match_card.dart' show TeamLogoByName;
import '../domain/scorecard_text.dart';
import '../domain/session.dart';

/// Creates a paginated PDF scorecard and opens the system share sheet.
Future<void> shareMatchPdf(BuildContext context, MatchSession session) async {
  try {
    final document = pw.Document();
    final lines = ScorecardText.build(session).split('\n');
    document.addPage(pw.MultiPage(
      pageFormat: pdf.PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (_) => [
        pw.Text('HOWZAT', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 8),
        pw.Text('${session.setup.teamA.name} vs ${session.setup.teamB.name}', style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 18),
        ...lines.map((line) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 3),
          child: pw.Text(line.isEmpty ? ' ' : line, style: const pw.TextStyle(fontSize: 9)),
        )),
      ],
    ));
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/Howzat-scorecard-${DateTime.now().millisecondsSinceEpoch}.pdf');
    await file.writeAsBytes(await document.save(), flush: true);
    if (!context.mounted) return;
    await Share.shareXFiles([XFile(file.path, mimeType: 'application/pdf')], text: 'Cricket scorecard - ${ScorecardText.title(session)}');
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not create PDF: $e')));
  }
}

/// Renders a branded match-result graphic off-screen, then shares the PNG.
Future<void> shareMatchCard(BuildContext context, MatchSession session) async {
  final key = GlobalKey();
  final app = context.read<AppController>();
  late final OverlayEntry entry;
  entry = OverlayEntry(builder: (_) => Positioned(
    left: -2000,
    top: 0,
    child: Material(
      color: Colors.transparent,
      child: ChangeNotifierProvider<AppController>.value(
        value: app,
        child: RepaintBoundary(key: key, child: SizedBox(width: 540, child: _MatchShareCard(session: session))),
      ),
    ),
  ));
  try {
    Overlay.of(context, rootOverlay: true).insert(entry);
    await WidgetsBinding.instance.endOfFrame;
    // Give the team logos a moment to load before the picture is taken.
    await Future<void>.delayed(const Duration(milliseconds: 800));
    await WidgetsBinding.instance.endOfFrame;
    final render = key.currentContext?.findRenderObject();
    if (render is! RenderRepaintBoundary) throw StateError('Could not render the match card.');
    final image = await render.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (data == null) throw StateError('Could not encode the match card.');
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/Howzat-result-${DateTime.now().millisecondsSinceEpoch}.png');
    await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
    if (!context.mounted) return;
    await Share.shareXFiles([XFile(file.path, mimeType: 'image/png')], text: 'Match result - ${ScorecardText.title(session)}');
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not create result image: $e')));
  } finally {
    entry.remove();
  }
}

const _gold = Color(0xFFF5C451);
const _green = Color(0xFF3DDC84);
const _muted = Color(0xFF9CA3AF);

/// The app's dark glass panel (same tint, border and shadow as the Home screen cards).
class _ShareGlass extends StatelessWidget {
  const _ShareGlass({required this.child, this.padding = const EdgeInsets.all(20), this.border});
  final Widget child;
  final EdgeInsets padding;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(26);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: r, boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.35), blurRadius: 24, spreadRadius: -4, offset: const Offset(0, 8))]),
      child: ClipRRect(
        borderRadius: r,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: const Color(0xFF1C1C1E).withOpacity(0.68),
              borderRadius: r,
              border: Border.all(color: border ?? Colors.white.withOpacity(0.14), width: border == null ? 1 : 1.5),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _MatchShareCard extends StatelessWidget {
  const _MatchShareCard({required this.session});
  final MatchSession session;

  String _name(Team team, int id) => team.playerById(id)?.name ?? 'Player';

  @override
  Widget build(BuildContext context) {
    final award = ManOfTheMatch.compute(session);
    final complete = session.status == MatchStatus.complete;
    final badge = complete ? 'FINAL' : (session.status == MatchStatus.inningsBreak ? 'INNINGS BREAK' : 'LIVE');
    final result = session.resultText() ?? (session.status == MatchStatus.inningsBreak ? 'Innings break' : 'Match in progress');
    final overs = session.setup.rules.oversPerInnings;
    return DecoratedBox(
      // The app's dark background.
      decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF0D1208), Color(0xFF080B05), Color(0xFF050604)], stops: [0, 0.35, 1])),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(35, 40, 35, 30),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            const Text('HOWZAT', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 4.5)),
            Text(badge, style: const TextStyle(color: _gold, fontSize: 15, fontWeight: FontWeight.bold)),
          ]),
          const SizedBox(height: 14),
          Text('${session.setup.teamA.name} vs ${session.setup.teamB.name}', style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('$overs overs per side', style: const TextStyle(color: _muted, fontSize: 16)),
          const SizedBox(height: 26),
          for (final innings in session.innings) ...[
            _inningsCard(innings, overs),
            const SizedBox(height: 14),
          ],
          _ShareGlass(
            border: _gold,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
            child: Text(result, textAlign: TextAlign.center, style: const TextStyle(color: _gold, fontSize: 25, fontWeight: FontWeight.bold)),
          ),
          if (award != null) ...[
            const SizedBox(height: 14),
            _ShareGlass(
              border: _gold,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('MAN OF THE MATCH', style: TextStyle(color: _gold, fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 2.5)),
                const SizedBox(height: 6),
                Text(award.playerName, style: const TextStyle(color: Colors.white, fontSize: 27, fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text([award.teamName, award.summary].where((e) => e.isNotEmpty).join('  ·  '), style: const TextStyle(color: _muted, fontSize: 16)),
              ]),
            ),
          ],
          const SizedBox(height: 28),
          const Text('Scored with Howzat', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 16)),
        ]),
      ),
    );
  }

  Widget _inningsCard(InningsRecord innings, int overs) {
    final st = innings.state;
    final bat = innings.setup.battingTeam, bowl = innings.setup.bowlingTeam;
    final batters = st.batterStats.values.toList()..sort((a, b) => b.runs.compareTo(a.runs));
    final bowlers = st.bowlerStats.values.toList()
      ..sort((a, b) => b.wickets != a.wickets ? b.wickets.compareTo(a.wickets) : a.runsConceded.compareTo(b.runsConceded));
    final bpo = st.rules.ballsPerOver;

    Widget line(String name, String value) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600))),
            const SizedBox(width: 8),
            Text(value, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
          ]),
        );
    Widget label(String t) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(t, style: const TextStyle(color: _green, fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 2.5)),
        );

    return _ShareGlass(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          TeamLogoByName(name: bat.name, code: bat.code, size: 50),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(bat.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.bold)),
            const SizedBox(height: 3),
            Text('${st.oversText} / $overs ov', style: const TextStyle(color: _muted, fontSize: 16)),
          ])),
          Text('${st.totalRuns}/${st.wickets}', style: const TextStyle(color: Colors.white, fontSize: 50, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 16),
        Container(height: 1, color: Colors.white.withOpacity(0.14)),
        const SizedBox(height: 18),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            label('TOP BATTERS'),
            for (final b in batters.take(3)) line(_name(bat, b.playerId), '${b.runs}${b.isOut ? '' : '*'} (${b.ballsFaced})'),
          ])),
          const SizedBox(width: 40),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            label('TOP BOWLERS'),
            for (final b in bowlers.take(3)) line(_name(bowl, b.playerId), '${b.wickets}/${b.runsConceded} (${b.oversText(bpo)})'),
          ])),
        ]),
      ]),
    );
  }
}
