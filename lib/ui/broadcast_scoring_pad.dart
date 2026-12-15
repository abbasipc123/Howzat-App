import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/models.dart';
import '../state/app_controller.dart';
import 'scoring_screen.dart' show BallMode, buildDelivery;

const _wicketRed = Color(0xFFDC2626);
final _shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));

/// The same run pad as the original broadcast screen, squeezed to fit beside the camera.
class BroadcastScoringPad extends StatefulWidget {
  const BroadcastScoringPad({super.key});
  @override
  State<BroadcastScoringPad> createState() => _BroadcastScoringPadState();
}

class _BroadcastScoringPadState extends State<BroadcastScoringPad> {
  BallMode _mode = BallMode.normal;

  void _select(BallMode mode) => setState(() => _mode = mode);

  void _score(int n) {
    final app = context.read<AppController>();
    final striker = app.session?.currentState.strikerId;
    if (striker == null) return;
    if (app.score(buildDelivery(_mode, n, strikerId: striker))) {
      _select(BallMode.normal);
    } else {
      showToast(context, app.message ?? 'Not allowed');
    }
  }

  void _scoreWicket(DismissalType type, int? outBatterId, int runsCompleted, int? fielderId) {
    final app = context.read<AppController>();
    final striker = app.session?.currentState.strikerId;
    if (striker == null) return;
    final d = buildDelivery(_mode, runsCompleted, wicket: type, outBatterId: outBatterId, strikerId: striker, fielderId: fielderId);
    if (app.score(d)) {
      _select(BallMode.normal);
    } else {
      showToast(context, app.message ?? 'Not allowed');
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final session = app.session;
    if (session == null) return const SizedBox.shrink();
    final state = session.currentState;
    final setup = session.currentInnings.setup;
    final batting = setup.battingTeam, bowling = setup.bowlingTeam;

    final Widget body;
    if (state.needsNewBatter) {
      body = _picker('Select incoming batter', [for (final id in state.unusedBatterIds) (id, batting.playerById(id)?.name ?? 'Unknown player')],
          app.selectBatter, batting.id);
    } else if (state.needsNewBowler) {
      final limit = state.rules.bowlerOverLimit * state.rules.ballsPerOver;
      final eligible = bowling.players.where((p) => p.id != state.lastOverBowlerId && (state.bowlerStats[p.id]?.legalBalls ?? 0) < limit);
      body = _picker('Select next bowler · max ${state.rules.bowlerOverLimit} overs', [for (final p in eligible) (p.id, p.name)], app.selectBowler, bowling.id);
    } else if (_mode == BallMode.normal) {
      body = LayoutBuilder(builder: (context, box) => _normalPad(context, box.maxHeight, app));
    } else {
      body = ListView(children: [
        ..._extrasMenu(context),
        const SizedBox(height: 6),
        SizedBox(
          height: 44,
          child: Row(children: [
            Expanded(child: OutlinedButton(style: OutlinedButton.styleFrom(shape: _shape), onPressed: () => _select(BallMode.normal), child: const Text('← Back'))),
            const SizedBox(width: 6),
            Expanded(child: _wicketButton()),
          ]),
        ),
      ]);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: body),
      if (app.message != null) Text(app.message!, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.tt.bodySmall?.copyWith(color: context.cs.error)),
    ]);
  }

  Widget _wicketButton() => FilledButton(
        style: FilledButton.styleFrom(backgroundColor: _wicketRed, foregroundColor: Colors.white, shape: _shape, padding: const EdgeInsets.symmetric(horizontal: 8)),
        onPressed: _openWicketPanel,
        child: const Text('WICKET', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      );

  Widget _picker(String title, List<(int, String)> options, bool Function(int) onPick, int teamId) {
    return ListView(children: [
      Text(title, style: context.tt.titleSmall),
      const SizedBox(height: 6),
      if (options.isEmpty) Text('No eligible players yet. Add a player to continue.', style: context.tt.bodySmall),
      for (final (i, (id, name)) in options.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: OutlinedButton(style: OutlinedButton.styleFrom(shape: _shape, minimumSize: const Size.fromHeight(44)), onPressed: () => onPick(id), child: Text('${i + 1}.  $name')),
        ),
      OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
        onPressed: () async {
          final name = await promptText(context, title: 'Add player', hint: 'Player name');
          if (name == null || name.trim().isEmpty || !mounted) return;
          final problem = context.read<AppController>().addPlayerDuringMatch(teamId, name);
          if (problem != null) showToast(context, problem);
        },
        child: const Text('+ Add player'),
      ),
    ]);
  }

  /// Row heights come from the space available, but never drop below a tappable minimum.
  Widget _normalPad(BuildContext context, double height, AppController app) {
    const gap = 5.0;
    final unit = (height - gap * 3) / 3.8;
    final rowH = math.max(unit, 40.0);
    final extrasH = math.max(unit * 0.8, 34.0);

    Widget row(double h, List<Widget> children) => SizedBox(
          height: h,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, child) in children.indexed) ...[if (i > 0) const SizedBox(width: gap), child],
          ]),
        );

    Widget run(int n) {
      final boundary = n == 4 || n == 6;
      return Expanded(
        child: FilledButton(
          style: FilledButton.styleFrom(
            padding: EdgeInsets.zero,
            shape: _shape,
            backgroundColor: boundary ? context.cs.primary : context.cs.surface,
            foregroundColor: boundary ? context.cs.onPrimary : context.cs.onSurface,
            side: boundary ? null : BorderSide(color: context.cs.outlineVariant),
          ),
          onPressed: () => _score(n),
          child: Text('$n', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        ),
      );
    }

    return ListView(children: [
      row(extrasH, [
        for (final (label, mode) in const [('WD', BallMode.wide), ('NB', BallMode.noBall), ('BYE', BallMode.bye), ('LB', BallMode.legBye)])
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(padding: EdgeInsets.zero, shape: _shape),
              onPressed: () => _select(mode),
              child: Text(label, maxLines: 1, style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
      ]),
      const SizedBox(height: gap),
      row(rowH, [run(0), run(1), run(2)]),
      const SizedBox(height: gap),
      row(rowH, [run(3), run(4), run(6)]),
      const SizedBox(height: gap),
      row(rowH, [
        Expanded(flex: 5, child: OutlinedButton(style: OutlinedButton.styleFrom(shape: _shape), onPressed: app.undo, child: const Text('↶ Undo', maxLines: 1))),
        Expanded(flex: 7, child: _wicketButton()),
      ]),
    ]);
  }

  /// The run choices for wides, no-balls and byes.
  List<Widget> _extrasMenu(BuildContext context) {
    final title = switch (_mode) {
      BallMode.wide => 'Wide: runs completed besides the wide',
      BallMode.noBall => 'No-ball: runs off the bat',
      BallMode.bye => 'Byes completed',
      BallMode.legBye => 'Leg-byes completed',
      BallMode.noBallBye => 'No-ball + byes completed',
      _ => 'No-ball + leg-byes completed',
    };
    final height = _mode == BallMode.noBall ? 40.0 : 48.0;
    final runs = switch (_mode) {
      BallMode.wide => const [0, 1, 2, 3, 4],
      BallMode.noBall => const [0, 1, 2, 3, 4, 6],
      _ => const [1, 2, 3, 4, 6],
    };
    String label(int n) => switch (_mode) {
          BallMode.wide => n == 0 ? 'WD' : 'WD+$n',
          BallMode.noBall => n == 0 ? 'NB' : 'NB+$n',
          _ => '$n',
        };

    Widget padRow(List<int> values) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: i >= values.length
                    ? const SizedBox.shrink()
                    : SizedBox(
                        height: height,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(padding: EdgeInsets.zero, shape: _shape, foregroundColor: context.cs.onSurface),
                          onPressed: () => _score(values[i]),
                          child: Text(label(values[i]), maxLines: 1, style: const TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ),
              ),
            ],
          ]),
        );

    return [
      Text(title, style: context.tt.titleSmall?.copyWith(color: context.cs.onSurfaceVariant)),
      padRow(runs.sublist(0, 3)),
      padRow(runs.sublist(3)),
      if (_mode == BallMode.noBall)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => _select(BallMode.noBallBye), child: const Text('NB + Bye', maxLines: 1))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton(onPressed: () => _select(BallMode.noBallLegBye), child: const Text('NB + Leg-bye', maxLines: 1))),
          ]),
        ),
    ];
  }

  Future<void> _openWicketPanel() async {
    final session = context.read<AppController>().session;
    if (session == null) return;
    final state = session.currentState;
    final setup = session.currentInnings.setup;
    await showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        insetPadding: EdgeInsets.symmetric(horizontal: MediaQuery.of(c).size.width * 0.03, vertical: MediaQuery.of(c).size.height * 0.04),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: SizedBox.expand(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: _WicketPanel(
                strikerId: state.strikerId,
                batters: [for (final id in [state.strikerId, state.nonStrikerId].whereType<int>()) (id, setup.battingTeam.playerById(id)?.name ?? 'Unknown player')],
                fielders: [for (final p in setup.bowlingTeam.players) (p.id, p.name)],
                onScore: (type, outId, runs, fielderId) {
                  Navigator.pop(c);
                  _scoreWicket(type, outId, runs, fielderId);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Wicket choices laid out for a wide, short screen: dismissals on the left, details on the right.
class _WicketPanel extends StatefulWidget {
  const _WicketPanel({required this.strikerId, required this.batters, required this.fielders, required this.onScore});
  final int? strikerId;
  final List<(int, String)> batters, fielders;
  final void Function(DismissalType, int?, int, int?) onScore;

  @override
  State<_WicketPanel> createState() => _WicketPanelState();
}

class _WicketPanelState extends State<_WicketPanel> {
  DismissalType? _selected;
  int? _outId, _fielderId;
  int _runs = 0;

  Widget _dropdown(String label, int? value, List<(int?, String)> options, ValueChanged<int?> onChanged) => DropdownButtonFormField<int?>(
        key: ValueKey('$label-$_selected'),
        value: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label, isDense: true),
        items: [for (final (id, name) in options) DropdownMenuItem<int?>(value: id, child: Text(name, overflow: TextOverflow.ellipsis))],
        onChanged: onChanged,
      );

  @override
  Widget build(BuildContext context) {
    final type = _selected;
    final fielderOptions = <(int?, String)>[(null, 'Not specified'), for (final (id, name) in widget.fielders) (id, name)];
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        flex: 46,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('How was the batter out?', style: context.tt.titleMedium, maxLines: 2)),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ]),
          const SizedBox(height: 8),
          Expanded(
            child: GridView.count(
              crossAxisCount: 2,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              childAspectRatio: 3.2,
              children: [
                for (final t in DismissalType.values)
                  _option(t.label, type == t, () {
                    if (!t.needsDetails) {
                      // Bowled, LBW, hit wicket, hit the ball twice: nothing more to ask.
                      widget.onScore(t, widget.strikerId, 0, null);
                      return;
                    }
                    setState(() {
                      _selected = type == t ? null : t;
                      _fielderId = null;
                      _runs = 0;
                      _outId = widget.strikerId;
                    });
                  }),
              ],
            ),
          ),
        ]),
      ),
      const SizedBox(width: 14),
      Expanded(
        flex: 54,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: context.cs.surfaceContainerHighest.withOpacity(0.5), borderRadius: BorderRadius.circular(12)),
          child: type == null
              ? Center(
                  child: Text(
                    'Pick how the batter got out. Caught, stumped, run out and obstructing the field ask for a few more details here.',
                    textAlign: TextAlign.center,
                    style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant),
                  ),
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(type.label, style: context.tt.titleMedium),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView(padding: const EdgeInsets.only(top: 6), children: [
                      if (type == DismissalType.caught || type == DismissalType.stumped)
                        _dropdown(type == DismissalType.caught ? 'Caught by' : 'Stumped by', _fielderId, fielderOptions, (v) => setState(() => _fielderId = v))
                      else ...[
                        Row(children: [
                          Expanded(child: _dropdown('Batter out', _outId, [for (final (id, name) in widget.batters) (id, name)], (v) => setState(() => _outId = v))),
                          const SizedBox(width: 8),
                          Expanded(child: _dropdown('Runs completed', _runs, const [(0, '0 runs'), (1, '1 run'), (2, '2 runs'), (3, '3 runs')], (v) => setState(() => _runs = v ?? 0))),
                        ]),
                        if (type == DismissalType.runOut) ...[
                          const SizedBox(height: 10),
                          _dropdown('Run out by (fielder)', _fielderId, fielderOptions, (v) => setState(() => _fielderId = v)),
                        ],
                      ],
                    ]),
                  ),
                  SizedBox(
                    height: 46,
                    child: FilledButton(
                      onPressed: () => widget.onScore(type, _outId, _runs, _fielderId),
                      child: Text('Confirm ${type.label.toLowerCase()}', maxLines: 1),
                    ),
                  ),
                ]),
        ),
      ),
    ]);
  }

  Widget _option(String text, bool selected, VoidCallback onTap) => selected
      ? FilledButton(style: FilledButton.styleFrom(shape: _shape), onPressed: onTap, child: Text(text, textAlign: TextAlign.center))
      : OutlinedButton(style: OutlinedButton.styleFrom(shape: _shape, foregroundColor: context.cs.onSurface), onPressed: onTap, child: Text(text, textAlign: TextAlign.center));
}
