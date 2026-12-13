import 'dart:math';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/stats.dart';
import '../domain/tournament.dart';
import '../state/app_controller.dart';

class ManualEntryScreen extends StatelessWidget {
  const ManualEntryScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final list = app.manualEntries;
    return Scaffold(
      appBar: AppBar(title: const Text('Past scores')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ManualEntryForm())),
        backgroundColor: context.cs.primary,
        foregroundColor: context.cs.onPrimary,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add score', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: list.isEmpty
          ? const EmptyState(icon: Icons.history_edu_rounded, title: 'No past scores', message: 'Add scores from matches that were not scored in the app and they count in your stats.')
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final e = list[i];
                return AppCard(
                  onLongPress: () async {
                    if (await confirm(context, title: 'Delete this score?', ok: 'Delete', danger: true)) app.deleteManualEntry(e.id);
                  },
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const Pill('PAST MATCH'),
                      const Spacer(),
                      Text(DateFormat('d MMM yyyy').format(DateTime.fromMillisecondsSinceEpoch(e.timeMillis)), style: context.tt.bodySmall),
                    ]),
                    const SizedBox(height: 8),
                    Text(e.playerName, style: context.tt.titleMedium),
                    Text('${e.teamName.isEmpty ? 'No team' : e.teamName}${e.opponent.isEmpty ? '' : ' v ${e.opponent}'}', style: context.tt.bodySmall),
                    if (e.batted) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Bat: ${e.runs}${e.notOut ? '*' : ''} (${e.balls}) · ${e.fours}×4 · ${e.sixes}×6', style: context.tt.bodyMedium)),
                    if (e.bowled) Text('Bowl: ${e.wickets}/${e.runsConceded} · ${e.ballsBowled ~/ 6}.${e.ballsBowled % 6} ov · ${e.maidens} maidens', style: context.tt.bodyMedium),
                  ]),
                );
              },
            ),
    );
  }
}

class ManualEntryForm extends StatefulWidget {
  const ManualEntryForm({super.key});
  @override
  State<ManualEntryForm> createState() => _ManualEntryFormState();
}

class _ManualEntryFormState extends State<ManualEntryForm> {
  final _player = TextEditingController(), _team = TextEditingController(), _opp = TextEditingController();
  final _runs = TextEditingController(), _balls = TextEditingController(), _fours = TextEditingController(), _sixes = TextEditingController();
  final _overs = TextEditingController(), _maidens = TextEditingController(), _conceded = TextEditingController(), _wickets = TextEditingController();
  bool _batted = true, _notOut = false, _bowled = false;
  DateTime _date = DateTime.now();
  String? _error;

  int _n(TextEditingController c) => int.tryParse(c.text.trim()) ?? 0;

  void _save() {
    if (_player.text.trim().isEmpty) return setState(() => _error = 'Enter the player name.');
    if (!_batted && !_bowled) return setState(() => _error = 'Add batting or bowling figures.');
    if (_batted && _n(_runs) > 0 && _n(_balls) == 0) return setState(() => _error = 'Enter the balls faced.');
    final id = 'x${DateTime.now().millisecondsSinceEpoch}${Random().nextInt(99)}';
    context.read<AppController>().saveManualEntry(ManualEntry(
          id: id, playerName: _player.text.trim(), teamName: _team.text.trim(), opponent: _opp.text.trim(), timeMillis: _date.millisecondsSinceEpoch,
          batted: _batted, runs: _n(_runs), balls: _n(_balls), fours: _n(_fours), sixes: _n(_sixes), notOut: _batted && _notOut,
          bowled: _bowled, ballsBowled: StatsCalculator.ballsFromOvers(_overs.text, 6), maidens: _n(_maidens), runsConceded: _n(_conceded), wickets: _n(_wickets),
        ));
    Navigator.pop(context);
  }

  Widget _num(String label, TextEditingController c) => Expanded(
        child: Padding(
          padding: const EdgeInsets.only(right: 10),
          child: TextField(controller: c, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: label)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add past score')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 40), children: [
        TextField(controller: _player, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Player name')),
        const SizedBox(height: 12),
        TextField(controller: _team, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: "Player's team (optional)")),
        const SizedBox(height: 12),
        TextField(controller: _opp, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Opponent (optional)')),
        const SizedBox(height: 12),
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () async {
            final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: DateTime.now());
            if (d != null) setState(() => _date = d);
          },
          child: InputDecorator(decoration: const InputDecoration(labelText: 'Date', prefixIcon: Icon(Icons.event_rounded)), child: Text(DateFormat('EEE, d MMM yyyy').format(_date))),
        ),
        const SectionHeader('Batting'),
        AppCard(child: Column(children: [
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Batted'), value: _batted, onChanged: (v) => setState(() => _batted = v)),
          if (_batted) ...[
            Row(children: [_num('Runs', _runs), _num('Balls', _balls)]),
            const SizedBox(height: 12),
            Row(children: [_num('4s', _fours), _num('6s', _sixes)]),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Not out'), value: _notOut, onChanged: (v) => setState(() => _notOut = v)),
          ],
        ])),
        const SectionHeader('Bowling'),
        AppCard(child: Column(children: [
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Bowled'), value: _bowled, onChanged: (v) => setState(() => _bowled = v)),
          if (_bowled) ...[
            Row(children: [_num('Overs (e.g. 4.2)', _overs), _num('Maidens', _maidens)]),
            const SizedBox(height: 12),
            Row(children: [_num('Runs conceded', _conceded), _num('Wickets', _wickets)]),
          ],
        ])),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: TextStyle(color: context.cs.error))),
        const SizedBox(height: 22),
        PrimaryButton(label: 'Save score', onPressed: _save),
      ]),
    );
  }
}
