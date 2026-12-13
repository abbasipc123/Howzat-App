import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/tournament.dart';
import '../domain/tournament_logic.dart';
import '../state/app_controller.dart';
import 'tournament_screen.dart';

class TournamentsScreen extends StatelessWidget {
  const TournamentsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final list = app.tournaments;
    return Stack(children: [
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 4), child: Text('Tournaments', style: context.tt.headlineMedium)),
        Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text('Fixtures, points table and knockouts.', style: context.tt.bodySmall)),
        Expanded(
          child: list.isEmpty
              ? const EmptyState(icon: Icons.emoji_events_rounded, title: 'No tournaments yet', message: 'Create one from your saved teams and score every fixture.')
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 140),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (_, i) {
                    final t = list[i];
                    final champ = TournamentLogic.champion(t, app.sessionOf);
                    final decided = t.fixtures.where((f) => TournamentLogic.isDecided(f, app.sessionOf(f))).length;
                    return AppCard(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TournamentScreen(tournamentId: t.id))),
                      onLongPress: () async {
                        if (await confirm(context, title: 'Delete this tournament?', message: 'Matches already scored are kept.', ok: 'Delete', danger: true)) {
                          app.deleteTournament(t.id);
                        }
                      },
                      child: Row(children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(color: context.cs.primary.withOpacity(0.14), borderRadius: BorderRadius.circular(14)),
                          child: Icon(Icons.emoji_events_rounded, color: context.hz.gold),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(t.name, style: context.tt.titleMedium),
                            const SizedBox(height: 2),
                            Text('${t.teams.length} teams · ${t.overs} overs · $decided/${t.fixtures.length} played', style: context.tt.bodySmall),
                            if (champ != null) ...[
                              const SizedBox(height: 6),
                              Pill('CHAMPION: ${t.teams.where((x) => x.id == champ).firstOrNull?.name ?? '?'}', color: context.hz.gold),
                            ],
                          ]),
                        ),
                        Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
                      ]),
                    );
                  },
                ),
        ),
      ]),
      Positioned(
        right: 20,
        bottom: 96,
        child: FloatingActionButton.extended(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TournamentCreateScreen())),
          backgroundColor: context.cs.primary,
          foregroundColor: context.cs.onPrimary,
          icon: const Icon(Icons.add_rounded),
          label: const Text('New', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      ),
    ]);
  }
}

class TournamentCreateScreen extends StatefulWidget {
  const TournamentCreateScreen({super.key});
  @override
  State<TournamentCreateScreen> createState() => _TournamentCreateScreenState();
}

class _TournamentCreateScreenState extends State<TournamentCreateScreen> {
  final _name = TextEditingController();
  final _venue = TextEditingController();
  final _start = TextEditingController();
  final _end = TextEditingController();
  final _selected = <String>[];
  String _format = 'Round robin';
  int _overs = 20, _balls = 6, _players = 11;
  bool _freeHit = false;
  String? _error;

  static const formats = ['Round robin', 'Double round robin', 'Knockout', 'Custom fixtures'];

  void _create() {
    final app = context.read<AppController>();
    final r = app.createTournament(
      name: _name.text, overs: _overs, freeHit: _freeHit, teamIds: _selected, format: _format, venue: _venue.text,
      startDate: _start.text.trim(), endDate: _end.text.trim(), ballsPerOver: _balls, playersPerTeam: _players,
    );
    if (r.startsWith('ok:')) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => TournamentScreen(tournamentId: r.substring(3))));
    } else {
      setState(() => _error = r);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final teams = app.teams.where((t) => !t.isImported).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('New tournament')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 40), children: [
        TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Tournament name')),
        const SectionHeader('Format'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final f in formats) ChoiceChip(label: Text(f), selected: _format == f, showCheckmark: false, onSelected: (_) => setState(() => _format = f)),
        ]),
        const SectionHeader('Teams'),
        if (teams.isEmpty)
          AppCard(child: Text('Save some teams first (Teams tab), then pick them here.', style: context.tt.bodySmall))
        else
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in teams)
              FilterChip(
                label: Text(t.name),
                selected: _selected.contains(t.id),
                showCheckmark: false,
                onSelected: (v) => setState(() => v ? _selected.add(t.id) : _selected.remove(t.id)),
              ),
          ]),
        const SectionHeader('Rules'),
        AppCard(
          child: Column(children: [
            _stepper(context, 'Overs per innings', _overs, 1, 50, (v) => setState(() => _overs = v)),
            const Divider(height: 22),
            _stepper(context, 'Balls per over', _balls, 1, 12, (v) => setState(() => _balls = v)),
            const Divider(height: 22),
            _stepper(context, 'Players per team', _players, 2, 22, (v) => setState(() => _players = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Free hit after no-ball'), value: _freeHit, onChanged: (v) => setState(() => _freeHit = v)),
          ]),
        ),
        const SectionHeader('Details (optional)'),
        AppCard(
          child: Column(children: [
            TextField(controller: _venue, decoration: const InputDecoration(labelText: 'Venue')),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: TextField(controller: _start, decoration: const InputDecoration(labelText: 'Start YYYY-MM-DD'))),
              const SizedBox(width: 12),
              Expanded(child: TextField(controller: _end, decoration: const InputDecoration(labelText: 'End YYYY-MM-DD'))),
            ]),
          ]),
        ),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 14), child: Text(_error!, style: TextStyle(color: context.cs.error))),
        const SizedBox(height: 22),
        PrimaryButton(label: 'Create tournament', icon: Icons.emoji_events_rounded, onPressed: _create),
      ]),
    );
  }

  Widget _stepper(BuildContext context, String label, int v, int min, int max, ValueChanged<int> on) => Row(children: [
        Expanded(child: Text(label, style: context.tt.bodyMedium)),
        IconButton.filledTonal(onPressed: v > min ? () => on(v - 1) : null, icon: const Icon(Icons.remove_rounded), visualDensity: VisualDensity.compact),
        SizedBox(width: 44, child: Text('$v', textAlign: TextAlign.center, style: context.tt.titleMedium)),
        IconButton.filledTonal(onPressed: v < max ? () => on(v + 1) : null, icon: const Icon(Icons.add_rounded), visualDensity: VisualDensity.compact),
      ]);
}
