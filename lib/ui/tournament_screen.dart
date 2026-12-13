import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/scorecard_text.dart';
import '../domain/session.dart';
import '../domain/tournament.dart';
import '../domain/tournament_logic.dart';
import '../state/app_controller.dart';
import 'lineup_screen.dart';
import 'open_match.dart';

/// Read-only when [readOnlySessionOf] is given (public tournaments): same screen, no editing.
class TournamentScreen extends StatelessWidget {
  const TournamentScreen({super.key, this.tournamentId, this.publicTournament, this.publicSessionOf, this.onOpenPublicMatch});
  final String? tournamentId;
  final Tournament? publicTournament;
  final SessionOf? publicSessionOf;
  final void Function(Fixture)? onOpenPublicMatch;

  bool get _readOnly => publicTournament != null;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final t = publicTournament ?? app.tournamentById(tournamentId ?? '');
    if (t == null) return const Scaffold(body: SizedBox.shrink());
    final SessionOf sessionOf = publicSessionOf ?? app.sessionOf;
    String name(String id) => t.teams.where((x) => x.id == id).firstOrNull?.name ?? '?';
    final champ = TournamentLogic.champion(t, sessionOf);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t.name, style: context.tt.titleMedium),
          actions: [
            IconButton(icon: const Icon(Icons.ios_share_rounded), onPressed: () => Share.share(TournamentText.build(t, sessionOf))),
            if (!_readOnly)
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () async {
                  if (await confirm(context, title: 'Delete this tournament?', ok: 'Delete', danger: true)) {
                    app.deleteTournament(t.id);
                    if (context.mounted) Navigator.pop(context);
                  }
                },
              ),
          ],
          bottom: TabBar(
            indicatorColor: context.cs.primary,
            labelColor: context.cs.primary,
            unselectedLabelColor: context.cs.onSurfaceVariant,
            tabs: const [Tab(text: 'Fixtures'), Tab(text: 'Points table')],
          ),
        ),
        body: TabBarView(children: [
          _Fixtures(t: t, sessionOf: sessionOf, readOnly: _readOnly, champion: champ == null ? null : name(champ), onOpenPublicMatch: onOpenPublicMatch),
          _Table(t: t, sessionOf: sessionOf, readOnly: _readOnly),
        ]),
      ),
    );
  }
}

class _Fixtures extends StatelessWidget {
  const _Fixtures({required this.t, required this.sessionOf, required this.readOnly, required this.champion, this.onOpenPublicMatch});
  final Tournament t;
  final SessionOf sessionOf;
  final bool readOnly;
  final String? champion;
  final void Function(Fixture)? onOpenPublicMatch;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppController>();
    String name(String id) => t.teams.where((x) => x.id == id).firstOrNull?.name ?? '?';
    final next = readOnly ? <Fixture>[] : TournamentLogic.nextKnockouts(t, sessionOf);

    Widget card(Fixture f) {
      final s = sessionOf(f);
      final decided = TournamentLogic.isDecided(f, s);
      final status = f.noResult ? 'No result' : (s == null ? 'Not started' : ScorecardText.summaryLine(s));
      final live = s != null && s.status != MatchStatus.complete;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: AppCard(
          onTap: () => _tap(context, app, f, s),
          onLongPress: readOnly ? null : () => _fixtureMenu(context, app, f),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Pill('#${f.number}${f.stage == Stage.league ? '' : ' · ${f.stage.toUpperCase()}'}', color: context.cs.onSurfaceVariant),
              const Spacer(),
              if (live) const Pill('LIVE', dot: true, color: Color(0xFFFF5C6A)) else if (decided) const Pill('DONE'),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: Text(name(f.teamAId), style: context.tt.titleSmall, textAlign: TextAlign.left)),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text('v', style: context.tt.labelMedium)),
              Expanded(child: Text(name(f.teamBId), style: context.tt.titleSmall, textAlign: TextAlign.right)),
            ]),
            const SizedBox(height: 8),
            Text(status, style: context.tt.bodySmall?.copyWith(color: decided ? context.cs.primary : null)),
            if (f.winnerOverride != null) Text('Winner set: ${name(f.winnerOverride!)}', style: context.tt.bodySmall),
          ]),
        ),
      );
    }

    return ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 40), children: [
      if (champion != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: AppCard(
            gradient: LinearGradient(colors: [context.hz.gold.withOpacity(0.22), context.cs.surfaceContainerLow]),
            borderColor: context.hz.gold.withOpacity(0.5),
            child: Row(children: [
              Icon(Icons.emoji_events_rounded, color: context.hz.gold, size: 30),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('CHAMPION', style: context.tt.labelSmall),
                Text(champion!, style: context.tt.titleLarge),
              ])),
            ]),
          ),
        ),
      if (t.fixtures.isEmpty)
        const AppCard(child: EmptyState(icon: Icons.event_note_rounded, title: 'No fixtures yet', message: 'Add fixtures with the button below.')),
      for (final f in t.fixtures) card(f),
      if (next.isNotEmpty)
        PrimaryButton(
          label: next.first.stage == Stage.finalMatch ? 'Create the final' : 'Create semi-finals',
          icon: Icons.account_tree_rounded,
          onPressed: () => app.addFixtures(t.id, next),
        ),
      if (!readOnly) ...[
        const SizedBox(height: 10),
        GhostButton(label: 'Add fixture', icon: Icons.add_rounded, onPressed: () => _addFixture(context, app)),
      ],
    ]);
  }

  void _tap(BuildContext context, AppController app, Fixture f, MatchSession? s) {
    if (readOnly) {
      onOpenPublicMatch?.call(f);
      return;
    }
    if (f.noResult) return;
    final id = f.matchId;
    if (id != null) {
      final m = app.savedMatches.where((x) => x.id == id).firstOrNull;
      if (m != null) openMatch(context, m);
      return;
    }
    // choose who bats first
    String name(String tid) => t.teams.where((x) => x.id == tid).firstOrNull?.name ?? '?';
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Who bats first?', style: c.tt.titleLarge),
            const SizedBox(height: 14),
            for (final (label, bFirst) in [(name(f.teamAId), false), (name(f.teamBId), true)])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PrimaryButton(
                  label: label,
                  onPressed: () {
                    Navigator.pop(c);
                    final err = app.startFixture(t.id, f.number, teamBBatsFirst: bFirst);
                    if (err != null) {
                      showToast(context, err);
                      return;
                    }
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const LineupScreen(secondInnings: false)));
                  },
                ),
              ),
          ]),
        ),
      ),
    );
  }

  void _fixtureMenu(BuildContext context, AppController app, Fixture f) {
    String name(String tid) => t.teams.where((x) => x.id == tid).firstOrNull?.name ?? '?';
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.block_rounded),
            title: Text(f.noResult ? 'Undo "no result"' : 'Mark as no result'),
            onTap: () {
              Navigator.pop(c);
              app.setNoResult(t.id, f.number, !f.noResult);
            },
          ),
          if (f.stage != Stage.league) ...[
            ListTile(
              leading: const Icon(Icons.emoji_events_outlined),
              title: Text('Winner: ${name(f.teamAId)}'),
              onTap: () {
                Navigator.pop(c);
                app.setWinnerOverride(t.id, f.number, f.teamAId);
              },
            ),
            ListTile(
              leading: const Icon(Icons.emoji_events_outlined),
              title: Text('Winner: ${name(f.teamBId)}'),
              onTap: () {
                Navigator.pop(c);
                app.setWinnerOverride(t.id, f.number, f.teamBId);
              },
            ),
            if (f.winnerOverride != null)
              ListTile(leading: const Icon(Icons.clear_rounded), title: const Text('Clear chosen winner'), onTap: () {
                Navigator.pop(c);
                app.setWinnerOverride(t.id, f.number, null);
              }),
          ],
          if (f.matchId == null)
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: c.cs.error),
              title: Text('Remove fixture', style: TextStyle(color: c.cs.error)),
              onTap: () {
                Navigator.pop(c);
                app.removeFixture(t.id, f.number);
              },
            ),
        ]),
      ),
    );
  }

  Future<void> _addFixture(BuildContext context, AppController app) async {
    String? a, b;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Add fixture', style: c.tt.titleLarge),
              const SizedBox(height: 12),
              Text('TEAM A', style: c.tt.labelSmall),
              Wrap(spacing: 8, children: [for (final x in t.teams) ChoiceChip(label: Text(x.name), selected: a == x.id, showCheckmark: false, onSelected: (_) => set(() => a = x.id))]),
              const SizedBox(height: 12),
              Text('TEAM B', style: c.tt.labelSmall),
              Wrap(spacing: 8, children: [for (final x in t.teams.where((x) => x.id != a)) ChoiceChip(label: Text(x.name), selected: b == x.id, showCheckmark: false, onSelected: (_) => set(() => b = x.id))]),
              const SizedBox(height: 18),
              PrimaryButton(
                label: 'Add',
                onPressed: (a == null || b == null)
                    ? null
                    : () {
                        final n = (t.fixtures.isEmpty ? 0 : t.fixtures.map((f) => f.number).reduce((x, y) => x > y ? x : y)) + 1;
                        app.addFixtures(t.id, [Fixture(number: n, teamAId: a!, teamBId: b!)]);
                        Navigator.pop(c);
                      },
              ),
            ]),
          ),
        );
      }),
    );
  }
}

class _Table extends StatelessWidget {
  const _Table({required this.t, required this.sessionOf, required this.readOnly});
  final Tournament t;
  final SessionOf sessionOf;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppController>();
    final rows = TournamentLogic.standings(t, sessionOf);
    String name(String id) => t.teams.where((x) => x.id == id).firstOrNull?.name ?? '?';
    final tt = context.tt;
    Widget c(String s, {double w = 30, TextStyle? style}) => SizedBox(width: w, child: Text(s, textAlign: TextAlign.center, style: style ?? tt.bodyMedium));
    return ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 40), children: [
      AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(children: [
          Row(children: [
            const SizedBox(width: 22),
            Expanded(child: Text('TEAM', style: tt.labelSmall)),
            c('P', style: tt.labelSmall), c('W', style: tt.labelSmall), c('L', style: tt.labelSmall), c('PTS', w: 34, style: tt.labelSmall), c('NRR', w: 54, style: tt.labelSmall),
          ]),
          const Divider(height: 16),
          for (final (i, s) in rows.indexed)
            InkWell(
              onTap: readOnly ? null : () => _edit(context, app, s),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(children: [
                  SizedBox(width: 22, child: Text('${i + 1}', style: tt.labelMedium?.copyWith(color: i < 2 ? context.cs.primary : null))),
                  Expanded(child: Text(name(s.teamId), style: tt.titleSmall, overflow: TextOverflow.ellipsis)),
                  c('${s.played}'), c('${s.won}'), c('${s.lost}'),
                  c('${s.points}', w: 34, style: tt.titleSmall?.copyWith(color: context.cs.primary)),
                  c((s.netRunRate >= 0 ? '+' : '') + s.netRunRate.toStringAsFixed(2), w: 54),
                ]),
              ),
            ),
        ]),
      ),
      if (!readOnly) Padding(padding: const EdgeInsets.only(top: 10), child: Text('Tap a team to adjust its points or NRR by hand.', style: tt.bodySmall)),
    ]);
  }

  Future<void> _edit(BuildContext context, AppController app, Standing s) async {
    final adj = t.adjustments[s.teamId];
    final pts = TextEditingController(text: '${adj?.points ?? 0}');
    final nrr = TextEditingController(text: adj?.netRunRate?.toString() ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t.teams.where((x) => x.id == s.teamId).firstOrNull?.name ?? 'Team'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: pts, keyboardType: const TextInputType.numberWithOptions(signed: true), decoration: const InputDecoration(labelText: 'Points added / removed')),
          const SizedBox(height: 12),
          TextField(controller: nrr, keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true), decoration: const InputDecoration(labelText: 'NRR override (blank = automatic)')),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save'))],
      ),
    );
    if (ok == true) app.setAdjustment(t.id, s.teamId, int.tryParse(pts.text.trim()) ?? 0, double.tryParse(nrr.text.trim()));
  }
}
