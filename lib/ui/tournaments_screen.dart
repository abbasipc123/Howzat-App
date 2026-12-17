import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/discover.dart';
import '../domain/tournament.dart';
import '../domain/tournament_logic.dart';
import '../state/app_controller.dart';
import 'public_team_picker.dart';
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
                    return GlassCard(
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
  /// Public teams picked but not yet copied to this phone, by their imported id.
  final _public = <String, PublicTeam>{};
  final _wide = TextEditingController(text: '1');
  final _noBall = TextEditingController(text: '1');
  final _wickets = TextEditingController(text: '0');
  bool _lastAlone = false, _junior = false;
  String _search = '';
  String _format = 'Round robin';
  int _overs = 20, _balls = 6, _players = 11;
  bool _useGroups = false;
  int _groupCount = 2, _perGroup = 4;
  /// Selected team id to group index. Teams not listed are not placed yet.
  final _groupOf = <String, int>{};
  bool _freeHit = false;
  String? _error;

  static const formats = ['Round robin', 'Double round robin', 'Knockout', 'Custom fixtures'];

  bool get _grouped => _useGroups && _format.endsWith('ound robin');

  List<List<String>> _groups() => [
        for (var g = 0; g < _groupCount; g++) [for (final id in _selected) if (_groupOf[id] == g) id],
      ];

  /// Shuffles the selected teams and deals them out so the groups are even.
  void _randomSeed() {
    if (_selected.length > _groupCount * _perGroup) {
      return setState(() => _error = 'Too many teams for these groups. Add groups or teams per group.');
    }
    final ids = [..._selected]..shuffle();
    setState(() {
      _error = null;
      _groupOf
        ..clear()
        ..addAll({for (var i = 0; i < ids.length; i++) ids[i]: i % _groupCount});
    });
  }

  void _create() {
    final app = context.read<AppController>();
    final wide = int.tryParse(_wide.text.trim()) ?? 1, noBall = int.tryParse(_noBall.text.trim()) ?? 1;
    final wickets = int.tryParse(_wickets.text.trim()) ?? 0;
    if (_name.text.trim().isEmpty) return setState(() => _error = 'Tournament name cannot be blank.');
    if (wide < 0 || wide > 10 || noBall < 0 || noBall > 10) return setState(() => _error = 'Wide and no-ball penalties must be between 0 and 10.');
    if (wickets < 0 || wickets > 22) return setState(() => _error = 'Wickets must be 0 (automatic) or between 1 and 22.');
    if (_selected.length < 2) return setState(() => _error = 'Select at least 2 teams.');
    if (_grouped) {
      final groups = _groups();
      if (_selected.any((id) => (_groupOf[id] ?? _groupCount) >= _groupCount)) return setState(() => _error = 'Put every team in a group, or use Random seed.');
      for (var g = 0; g < groups.length; g++) {
        if (groups[g].length < 2) return setState(() => _error = '${Tournament.groupName(g)} needs at least 2 teams.');
        if (groups[g].length > _perGroup) return setState(() => _error = '${Tournament.groupName(g)} has more than $_perGroup teams.');
      }
    }
    for (final id in _selected) {
      final pub = _public[id];
      if (pub != null && app.importPublicTeam(pub) == null) {
        return setState(() => _error = '${pub.name} could not be added. A team needs at least 2 players.');
      }
      _public.remove(id); // now one of the local teams
    }
    final r = app.createTournament(
      name: _name.text, overs: _overs, freeHit: _freeHit, teamIds: _selected, format: _format, venue: _venue.text,
      startDate: _start.text, endDate: _end.text, ballsPerOver: _balls, playersPerTeam: _players,
      widePenalty: wide, noBallPenalty: noBall, wickets: wickets, lastBatterCanBatAlone: _lastAlone, junior: _junior,
      groups: _grouped ? _groups() : const [],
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
    final q = _search.trim().toLowerCase();
    final teams = app.teams.where((t) => q.isEmpty || t.name.toLowerCase().contains(q) || t.code.toLowerCase().contains(q)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('New tournament')),
      body: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 40), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Tournament name')),
        const SectionHeader('Format'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final f in formats) ChoiceChip(label: Text(f), selected: _format == f, showCheckmark: false, onSelected: (_) => setState(() => _format = f)),
        ]),
        SectionHeader('Teams · ${_selected.length} selected', action: _selected.isEmpty ? null : 'Clear all', onAction: () => setState(() {
          _selected.clear();
          _public.clear();
        })),
        if (app.teams.isNotEmpty)
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in teams)
              FilterChip(
                label: Text(t.name),
                selected: _selected.contains(t.id),
                showCheckmark: false,
                onSelected: (v) => setState(() => v ? _selected.add(t.id) : _selected.remove(t.id)),
              ),
          ]),
        if (_public.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in _public.entries)
              InputChip(label: Text('${e.value.name} · public'), onDeleted: () => setState(() {
                    _selected.remove(e.key);
                    _public.remove(e.key);
                  })),
          ]),
        ],
        const SizedBox(height: 12),
        PublicTeamSearch(
          key: const ValueKey('public-search'),
          selected: _public.keys.toSet(),
          exclude: {for (final t in app.teams) t.id},
          onQuery: (v) => setState(() => _search = v),
          onPick: (t) {
            final id = AppController.importedTeamId(t);
            if (t.players.where((p) => p.trim().isNotEmpty).length < 2) {
              showToast(context, '${t.name} has fewer than 2 players.');
              return;
            }
            setState(() {
              if (_public.remove(id) != null) {
                _selected.remove(id);
              } else {
                _public[id] = t;
                _selected.add(id);
              }
            });
          },
        ),
        if (_format.endsWith('ound robin')) ..._groupSection(context, app),
        const SectionHeader('Rules'),
        AppCard(
          child: Column(children: [
            _stepper(context, 'Overs per innings', _overs, 1, 50, (v) => setState(() => _overs = v)),
            const Divider(height: 22),
            _stepper(context, 'Balls per over', _balls, 1, 12, (v) => setState(() => _balls = v)),
            const Divider(height: 22),
            _stepper(context, 'Players per team', _players, 2, 22, (v) => setState(() => _players = v)),
            const Divider(height: 22),
            Row(children: [
              Expanded(child: TextField(controller: _wide, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Wide penalty'))),
              const SizedBox(width: 12),
              Expanded(child: TextField(controller: _noBall, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'No-ball penalty'))),
            ]),
            const SizedBox(height: 12),
            TextField(controller: _wickets, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Wickets to end innings (0 = automatic)')),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Junior match preset'), value: _junior, onChanged: (v) => setState(() {
                  _junior = v;
                  _players = v ? 8 : 11;
                  _wickets.text = v ? '7' : '0';
                  if (v) _balls = 6;
                })),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Last batter can bat alone'), value: _lastAlone, onChanged: (v) => setState(() => _lastAlone = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Free hit after no-ball'), value: _freeHit, onChanged: (v) => setState(() => _freeHit = v)),
          ]),
        ),
        const SectionHeader('Details (optional)'),
        AppCard(
          child: Column(children: [
            TextField(controller: _venue, decoration: const InputDecoration(labelText: 'Venue')),
            const SizedBox(height: 12),
            _dateField('Start date', _start),
            const SizedBox(height: 12),
            _dateField('End date', _end),
          ]),
        ),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 14), child: Text(_error!, style: TextStyle(color: context.cs.error))),
        const SizedBox(height: 22),
        PrimaryButton(label: 'Create tournament', icon: Icons.emoji_events_rounded, onPressed: _create),
      ])),
    );
  }

  List<Widget> _groupSection(BuildContext context, AppController app) {
    String nameOf(String id) => _public[id]?.name ?? app.teams.where((t) => t.id == id).firstOrNull?.name ?? '?';
    final groups = _groups();
    return [
      const SectionHeader('Pools / groups'),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Split teams into groups'), value: _useGroups, onChanged: (v) => setState(() => _useGroups = v)),
          if (_useGroups) ...[
            _stepper(context, 'Number of groups', _groupCount, 2, Tournament.maxGroups, (v) => setState(() {
                  _groupCount = v;
                  _groupOf.removeWhere((_, g) => g >= v);
                })),
            const Divider(height: 22),
            _stepper(context, 'Teams per group (max)', _perGroup, 2, 12, (v) => setState(() => _perGroup = v)),
            const SizedBox(height: 12),
            GhostButton(label: 'Random seed', icon: Icons.shuffle_rounded, onPressed: _selected.isEmpty ? null : _randomSeed),
            const SizedBox(height: 8),
            Text([for (var g = 0; g < groups.length; g++) '${Tournament.groupName(g)}: ${groups[g].length}/$_perGroup'].join('  ·  '), style: context.tt.bodySmall),
            if (_selected.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Select teams above to place them.', style: context.tt.bodySmall)),
            for (final id in _selected) ...[
              const SizedBox(height: 12),
              Text(nameOf(id), style: context.tt.titleSmall),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 6, children: [
                for (var g = 0; g < _groupCount; g++)
                  ChoiceChip(
                    label: Text(Tournament.groupName(g)),
                    selected: _groupOf[id] == g,
                    showCheckmark: false,
                    onSelected: _groupOf[id] != g && groups[g].length >= _perGroup ? null : (_) => setState(() => _groupOf[id] = g),
                  ),
              ]),
            ],
          ],
        ]),
      ),
    ];
  }

  Widget _dateField(String label, TextEditingController c) => PickerField(
        label: label,
        value: c.text,
        onTap: () async {
          final d = await showDatePicker(context: context, initialDate: DateTime.tryParse(c.text) ?? DateTime.now(), firstDate: DateTime(2000), lastDate: DateTime(2100));
          if (d != null && mounted) setState(() => c.text = DateFormat('yyyy-MM-dd').format(d));
        },
        onClear: () => setState(() => c.clear()),
      );

  Widget _stepper(BuildContext context, String label, int v, int min, int max, ValueChanged<int> on) => Row(children: [
        Expanded(child: Text(label, style: context.tt.bodyMedium)),
        IconButton.filledTonal(onPressed: v > min ? () => on(v - 1) : null, icon: const Icon(Icons.remove_rounded), visualDensity: VisualDensity.compact),
        SizedBox(width: 44, child: Text('$v', textAlign: TextAlign.center, style: context.tt.titleMedium)),
        IconButton.filledTonal(onPressed: v < max ? () => on(v + 1) : null, icon: const Icon(Icons.add_rounded), visualDensity: VisualDensity.compact),
      ]);
}
