import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import 'broadcast_styles.dart';
import '../domain/models.dart';
import '../state/app_controller.dart';

/// Choosing the second-innings openers and bowler without leaving the broadcast screen.
/// Left: the three choices and Start. Right: the players, two per row. The stream keeps running.
class BroadcastLineupPicker extends StatefulWidget {
  const BroadcastLineupPicker({super.key, required this.onClose});
  final VoidCallback onClose;
  @override
  State<BroadcastLineupPicker> createState() => _BroadcastLineupPickerState();
}

class _BroadcastLineupPickerState extends State<BroadcastLineupPicker> {
  int? _striker, _nonStriker, _bowler;
  int _slot = 0; // 0 striker, 1 non-striker, 2 bowler
  String? _error;

  @override
  void initState() {
    super.initState();
    final setup = context.read<AppController>().session?.setup;
    if (setup == null) return;
    final batting = setup.secondBattingTeam.players, bowling = setup.firstBattingTeam.players;
    _striker = batting.isEmpty ? null : batting.first.id;
    _nonStriker = batting.length > 1 ? batting[1].id : _striker;
    _bowler = bowling.isEmpty ? null : bowling.first.id;
  }

  String _name(Team team, int? id) => (id == null ? null : team.playerById(id)?.name) ?? 'Not chosen';

  void _pick(Team batting, int id) => setState(() {
        switch (_slot) {
          case 0:
            _striker = id;
            if (_nonStriker == id) {
              final other = batting.players.where((p) => p.id != id);
              _nonStriker = other.isEmpty ? id : other.first.id;
            }
            _slot = 1;
          case 1:
            _nonStriker = id;
            _slot = 2;
          default:
            _bowler = id;
        }
      });

  Future<void> _add(Team team) async {
    final name = await promptText(context, title: 'Add player', hint: 'Player name');
    if (name == null || name.trim().isEmpty || !mounted) return;
    final app = context.read<AppController>();
    final problem = app.addLineupPlayer(team.id, name, secondInnings: true);
    setState(() => _error = problem);
    if (problem != null) return;
    final newId = app.session!.setup.secondBattingTeam.players.last.id;
    _pick(app.session!.setup.secondBattingTeam, newId);
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<AppController>().session;
    if (session == null) return const SizedBox.shrink();
    final batting = session.setup.secondBattingTeam, bowling = session.setup.firstBattingTeam;
    final ready = _striker != null && _nonStriker != null && _striker != _nonStriker && _bowler != null && batting.players.length >= 2 && bowling.players.length >= 2;
    final team = _slot == 2 ? bowling : batting;
    final chosen = [_striker, _nonStriker, _bowler][_slot];
    final players = team.players.where((p) => _slot != 1 || p.id != _striker).toList();

    Widget slot(int index, String label, String value) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: AppCard(
            radius: 12,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            borderColor: _slot == index ? context.cs.primary : context.cs.outlineVariant,
            color: _slot == index ? context.cs.primary.withOpacity(0.12) : null,
            onTap: () => setState(() => _slot = index),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: context.tt.labelSmall),
              Text(value, style: context.tt.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
        );

    return Material(
      color: Theme.of(context).canvasColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: context.cs.outlineVariant)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            flex: 42,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: ListView(children: [
                  Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Second innings', style: context.tt.titleMedium),
                        Text('${batting.name} batting · ${bowling.name} bowling', style: context.tt.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                      ]),
                    ),
                    OutlinedButton(style: hzOutline(context), onPressed: widget.onClose, child: const Text('Back', maxLines: 1)),
                  ]),
                  const SizedBox(height: 6),
                  slot(0, '1 · STRIKER', _name(batting, _striker)),
                  slot(1, '2 · NON-STRIKER', _name(batting, _nonStriker)),
                  slot(2, '3 · OPENING BOWLER', _name(bowling, _bowler)),
                  if (_error != null) Text(_error!, style: context.tt.bodySmall?.copyWith(color: context.cs.error)),
                ]),
              ),
              SizedBox(
                height: 48,
                child: PrimaryButton(
                  label: 'Start innings',
                  height: 48,
                  onPressed: !ready
                      ? null
                      : () {
                          final problem = context.read<AppController>().confirmLineup(_striker!, _nonStriker!, _bowler!, secondInnings: true);
                          if (problem != null) {
                            setState(() => _error = problem);
                          } else {
                            widget.onClose();
                          }
                        },
                ),
              ),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 58,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(const ['Choose striker', 'Choose non-striker', 'Choose opening bowler'][_slot], style: context.tt.titleMedium),
              Text(const ['Who will face the first ball?', 'Choose the batter at the other end.', 'Who will bowl the first over?'][_slot], style: context.tt.bodySmall),
              const SizedBox(height: 6),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => ListView(key: ValueKey(_slot), children: [
                    if (players.isEmpty)
                      Text(team.players.isEmpty ? 'No players yet. Tap Add player below.' : 'Add one more player below.', style: context.tt.bodyMedium),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final p in players)
                        SizedBox(
                          width: (box.maxWidth - 6) / 2,
                          child: AppCard(
                            radius: 12,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            borderColor: p.id == chosen ? context.cs.primary : context.cs.outlineVariant,
                            color: p.id == chosen ? context.cs.primary.withOpacity(0.16) : null,
                            onTap: () => _pick(batting, p.id),
                            child: Text(p.name, style: context.tt.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                        ),
                    ]),
                    const SizedBox(height: 6),
                    // The bowling team has already batted, so it can't change now.
                    if (_slot != 2)
                      Align(alignment: Alignment.centerLeft, child: OutlinedButton(style: hzOutline(context), onPressed: () => _add(team), child: const Text('＋ Add player'))),
                    if (_slot == 2 && bowling.players.length < 2)
                      Text("${bowling.name} needs at least 2 players, because a bowler can't bowl two overs in a row.", style: context.tt.bodySmall?.copyWith(color: context.cs.error)),
                  ]),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
