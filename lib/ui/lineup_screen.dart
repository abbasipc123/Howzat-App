import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/models.dart';
import '../domain/session.dart';
import '../state/app_controller.dart';
import 'scoring_screen.dart';

/// Step 2: add players (quick teams), pick openers and the opening bowler.
/// Used for the first innings and again at the innings break.
class LineupScreen extends StatefulWidget {
  const LineupScreen({super.key, required this.secondInnings, this.setupRoute});

  /// The "New match" page, removed once the match starts so Back skips it.
  final Route<dynamic>? setupRoute;
  final bool secondInnings;
  @override
  State<LineupScreen> createState() => _LineupScreenState();
}

class _LineupScreenState extends State<LineupScreen> {
  int? _striker, _nonStriker, _bowler;
  String? _error;

  MatchSetup? _setup(AppController app) => widget.secondInnings ? app.session?.setup : app.pendingSetup;

  Future<void> _add(Team team) async {
    final name = await promptText(context, title: 'Add player to ${team.name}', hint: 'Player name');
    if (name == null || name.trim().isEmpty || !mounted) return;
    final err = context.read<AppController>().addLineupPlayer(team.id, name, secondInnings: widget.secondInnings);
    setState(() => _error = err);
  }

  void _toggleBatter(int id) => setState(() {
        if (_striker == id) {
          _striker = null;
        } else if (_nonStriker == id) {
          _nonStriker = null;
        } else if (_striker == null) {
          _striker = id;
        } else if (_nonStriker == null) {
          _nonStriker = id;
        } else {
          _nonStriker = id;
        }
      });

  void _start() {
    final app = context.read<AppController>();
    if (_striker == null || _nonStriker == null || _bowler == null) {
      setState(() => _error = 'Pick two openers and a bowler.');
      return;
    }
    final err = app.confirmLineup(_striker!, _nonStriker!, _bowler!, secondInnings: widget.secondInnings);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    if (widget.secondInnings) {
      Navigator.pop(context);
    } else {
      final navigator = Navigator.of(context);
      navigator.pushReplacement(MaterialPageRoute(builder: (_) => const ScoringScreen()));
      final setup = widget.setupRoute;
      if (setup != null && setup.isActive) navigator.removeRoute(setup);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final setup = _setup(app);
    if (setup == null) return const Scaffold(body: SizedBox.shrink());
    final batting = widget.secondInnings ? setup.secondBattingTeam : setup.firstBattingTeam;
    final bowling = widget.secondInnings ? setup.firstBattingTeam : setup.secondBattingTeam;
    final target = widget.secondInnings && app.session != null ? app.session!.innings[0].state.totalRuns + 1 : null;

    return Scaffold(
      appBar: AppBar(title: Text(widget.secondInnings ? 'Second innings' : 'Players')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 40), children: [
        if (target != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: AppCard(
              color: context.cs.primaryContainer.withOpacity(0.5),
              child: Row(children: [
                Icon(Icons.flag_rounded, color: context.cs.primary),
                const SizedBox(width: 12),
                Text('${batting.name} need $target to win', style: context.tt.titleSmall),
              ]),
            ),
          ),
        _header(context, '${batting.name} batting', 'Tap two players: first is on strike'),
        _players(context, batting, (p) {
          final isS = _striker == p.id, isN = _nonStriker == p.id;
          return (isS || isN, isS ? 'STRIKER' : (isN ? 'NON-STRIKER' : null), () => _toggleBatter(p.id));
        }),
        const SizedBox(height: 22),
        _header(context, '${bowling.name} bowling', 'Pick the opening bowler'),
        _players(context, bowling, (p) => (_bowler == p.id, _bowler == p.id ? 'BOWLER' : null, () => setState(() => _bowler = p.id))),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 14), child: Text(_error!, style: TextStyle(color: context.cs.error))),
        const SizedBox(height: 22),
        Row(children: [
          Expanded(child: GhostButton(label: 'Add ${batting.name} player', icon: Icons.person_add_alt_1_rounded, onPressed: () => _add(batting))),
        ]),
        const SizedBox(height: 10),
        if (!(widget.secondInnings))
          GhostButton(label: 'Add ${bowling.name} player', icon: Icons.person_add_alt_1_rounded, onPressed: () => _add(bowling)),
        const SizedBox(height: 22),
        PrimaryButton(label: widget.secondInnings ? 'Start chase' : 'Start match', icon: Icons.play_arrow_rounded, onPressed: _start),
      ]),
    );
  }

  Widget _header(BuildContext context, String title, String sub) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: context.tt.titleMedium),
          Text(sub, style: context.tt.bodySmall),
        ]),
      );

  Widget _players(BuildContext context, Team team, (bool, String?, VoidCallback) Function(Player) state) {
    if (team.players.isEmpty) {
      return AppCard(child: Text('No players yet - add some below.', style: context.tt.bodySmall));
    }
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final p in team.players)
        Builder(builder: (c) {
          final (selected, tag, onTap) = state(p);
          return GestureDetector(
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: selected ? c.cs.primary.withOpacity(0.16) : c.cs.surfaceContainer,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: selected ? c.cs.primary : c.cs.outlineVariant, width: selected ? 1.6 : 1),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(p.name, style: c.tt.titleSmall),
                if (tag != null) Text(tag, style: c.tt.labelSmall?.copyWith(color: c.cs.primary)),
              ]),
            ),
          );
        }),
    ]);
  }
}
