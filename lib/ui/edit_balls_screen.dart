import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/models.dart';
import '../domain/scorecard_text.dart';
import '../domain/scoring.dart';
import '../state/app_controller.dart';
import 'scoring_screen.dart';

/// Fix or remove an earlier delivery of the current innings. The whole innings is replayed,
/// and the change is refused (with the reason) if it would make a later ball impossible.
class EditBallsScreen extends StatelessWidget {
  const EditBallsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final s = app.session;
    if (s == null) return const Scaffold(body: SizedBox.shrink());
    final rec = s.currentInnings;
    String bat(int id) => rec.setup.battingTeam.playerById(id)?.name ?? '?';
    String bowl(int id) => rec.setup.bowlingTeam.playerById(id)?.name ?? '?';

    // Over.ball label for each delivery (e.g. 2.3 = 3rd ball of the 3rd over).
    // Wides and no-balls take the slot of the ball that is still to be bowled.
    final bpo = rec.state.rules.ballsPerOver;
    final labels = <int, String>{};
    var legal = 0;
    for (var k = 0; k < rec.events.length; k++) {
      final ev = rec.events[k];
      if (ev is BallBowled) {
        labels[k] = '${legal ~/ bpo}.${legal % bpo + 1}';
        if (ev.delivery.extra.isLegalBall) legal++;
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text('${rec.setup.battingTeam.name} deliveries')),
      body: rec.events.isEmpty
          ? const EmptyState(icon: Icons.sports_cricket, title: 'No balls bowled yet')
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              itemCount: rec.events.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final e = rec.events[i];
                final (title, sub, editable) = switch (e) {
                  BallBowled(:final delivery) => (ScorecardText.describeBall(delivery), 'Ball', true),
                  NewBatterArrived(:final playerId) => ('${bat(playerId)} came in', 'Batter', false),
                  NewBowlerSelected(:final playerId) => ('${bowl(playerId)} to bowl', 'Bowler', false),
                };
                return AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(children: [
                    SizedBox(width: 40, child: Text(labels[i] ?? '', style: context.tt.labelMedium)),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: context.tt.titleSmall), Text(sub, style: context.tt.bodySmall)])),
                    if (editable) IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(context, app, i, (e as BallBowled).delivery)),
                    IconButton(
                      icon: Icon(Icons.delete_outline_rounded, color: context.cs.error),
                      onPressed: () async {
                        if (!await confirm(context, title: 'Remove this entry?', ok: 'Remove', danger: true)) return;
                        if (!app.removeEvent(i) && context.mounted) showToast(context, app.message ?? 'Not allowed');
                      },
                    ),
                  ]),
                );
              },
            ),
    );
  }

  Future<void> _edit(BuildContext context, AppController app, int index, Delivery original) async {
    final rec = app.session!.currentInnings;
    var mode = switch (original.extra) {
      ExtraType.none => BallMode.normal,
      ExtraType.wide => BallMode.wide,
      ExtraType.noBall => BallMode.noBall,
      ExtraType.bye => BallMode.bye,
      ExtraType.legBye => BallMode.legBye,
      ExtraType.noBallBye => BallMode.noBallBye,
      ExtraType.noBallLegBye => BallMode.noBallLegBye,
    };
    var runs = (original.extra == ExtraType.none || original.extra == ExtraType.noBall) ? original.runsOffBat : original.extraRuns;
    DismissalType? type = original.wicket?.type;
    int? outId = original.wicket?.batterOutId, fielder = original.wicket?.fielderId;
    final bat = rec.setup.battingTeam, bowl = rec.setup.bowlingTeam;

    final result = await showModalBottomSheet<Delivery>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        Widget label(String t) => Padding(padding: const EdgeInsets.only(top: 16, bottom: 8), child: Text(t, style: c.tt.labelSmall));
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.85,
          maxChildSize: 0.95,
          builder: (c, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(20, 0, 20, 30), children: [
            Text('Editing: ${ScorecardText.describeBall(original)}', style: c.tt.titleMedium),
            label('BALL TYPE'),
            Wrap(spacing: 8, runSpacing: 8, children: [for (final m in BallMode.values) ChoiceChip(label: Text(m.label), selected: mode == m, showCheckmark: false, onSelected: (_) => set(() => mode = m))]),
            label('RUNS (for wides and byes these are the extra runs)'),
            Wrap(spacing: 8, children: [for (final r in [0, 1, 2, 3, 4, 5, 6]) ChoiceChip(label: Text('$r'), selected: runs == r, showCheckmark: false, onSelected: (_) => set(() => runs = r))]),
            label('WICKET'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              ChoiceChip(label: const Text('None'), selected: type == null, showCheckmark: false, onSelected: (_) => set(() => type = null)),
              for (final t in DismissalType.values) ChoiceChip(label: Text(t.label), selected: type == t, showCheckmark: false, onSelected: (_) => set(() => type = t)),
            ]),
            if (type != null && type!.canInvolveNonStriker) ...[
              label('WHO WAS OUT?'),
              Wrap(spacing: 8, children: [
                for (final id in {original.wicket?.batterOutId, app.session!.currentState.strikerId, app.session!.currentState.nonStrikerId}.whereType<int>())
                  ChoiceChip(label: Text(bat.playerById(id)?.name ?? '?'), selected: outId == id, showCheckmark: false, onSelected: (_) => set(() => outId = id)),
              ]),
            ],
            if (type != null && type!.takesFielder) ...[
              label('FIELDER'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final p in bowl.players) ChoiceChip(label: Text(p.name), selected: fielder == p.id, showCheckmark: false, onSelected: (_) => set(() => fielder = fielder == p.id ? null : p.id)),
              ]),
            ],
            const SizedBox(height: 22),
            PrimaryButton(
              label: 'Save change',
              onPressed: () {
                // The batter who faced this ball is whoever the original wicket/strike says; fall back to the current striker.
                final striker = original.wicket?.batterOutId ?? app.session!.currentState.strikerId ?? 0;
                Navigator.pop(c, buildDelivery(mode, runs, wicket: type, outBatterId: outId, strikerId: type != null && !type!.canInvolveNonStriker ? (original.wicket?.batterOutId ?? striker) : striker, fielderId: fielder));
              },
            ),
          ]),
        );
      }),
    );
    if (result == null || !context.mounted) return;
    if (!app.replaceEvent(index, BallBowled(result))) showToast(context, app.message ?? 'Not allowed');
  }
}
