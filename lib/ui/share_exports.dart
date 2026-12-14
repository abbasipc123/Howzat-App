import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../domain/insights.dart';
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
  late final OverlayEntry entry;
  entry = OverlayEntry(builder: (_) => Positioned(
    left: -2000,
    top: 0,
    child: Material(
      color: Colors.transparent,
      child: RepaintBoundary(key: key, child: SizedBox(width: 540, child: _MatchShareCard(session: session))),
    ),
  ));
  try {
    Overlay.of(context, rootOverlay: true).insert(entry);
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

class _MatchShareCard extends StatelessWidget {
  const _MatchShareCard({required this.session});
  final MatchSession session;

  @override
  Widget build(BuildContext context) {
    final award = ManOfTheMatch.compute(session);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0B1712), Color(0xFF173326)]),
      ),
      child: Padding(
        padding: const EdgeInsets.all(34),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: const [
            Text('HOWZAT', style: TextStyle(color: Color(0xFF3DDC84), fontSize: 25, fontWeight: FontWeight.w900, letterSpacing: 3)),
            Text('MATCH RESULT', style: TextStyle(color: Color(0xFFF5C451), fontSize: 15, fontWeight: FontWeight.bold, letterSpacing: 1.5)),
          ]),
          const SizedBox(height: 24),
          Text('${session.setup.teamA.name}  vs  ${session.setup.teamB.name}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 29, fontWeight: FontWeight.w800)),
          const SizedBox(height: 24),
          for (final innings in session.innings)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(color: const Color(0xFF1B3025), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFF345441))),
              child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(innings.setup.battingTeam.name, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 5),
                  Text('${innings.state.oversText} overs', style: const TextStyle(color: Color(0xFF9FB3A8), fontSize: 15)),
                ])),
                Text('${innings.state.totalRuns}/${innings.state.wickets}', style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w900)),
              ]),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 23),
            decoration: BoxDecoration(color: const Color(0xFF172A21), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFF5C451), width: 1.5)),
            child: Text(session.resultText() ?? (session.status.name == 'inningsBreak' ? 'Innings break' : 'Match in progress'), textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFF5C451), fontSize: 23, fontWeight: FontWeight.bold)),
          ),
          if (award != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: const Color(0xFF1B3025), borderRadius: BorderRadius.circular(18)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('MAN OF THE MATCH', style: TextStyle(color: Color(0xFFF5C451), fontSize: 14, fontWeight: FontWeight.bold, letterSpacing: 1.5)),
                const SizedBox(height: 8),
                Text(award.playerName, style: const TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.bold)),
                Text([award.teamName, award.summary].where((e) => e.isNotEmpty).join(' · '), style: const TextStyle(color: Color(0xFF9FB3A8), fontSize: 15)),
              ]),
            ),
          ],
          const SizedBox(height: 28),
          const Text('Scored with Howzat', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF9FB3A8), fontSize: 15)),
        ]),
      ),
    );
  }
}
