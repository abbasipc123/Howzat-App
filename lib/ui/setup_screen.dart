import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/discover.dart';
import '../domain/match_details.dart';
import '../domain/tournament.dart';
import '../state/app_controller.dart';
import 'lineup_screen.dart';
import 'public_team_picker.dart';

/// Step 1 of a new match: teams, toss, rules, details.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});
  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  RegisteredTeam? _savedA, _savedB;
  final _nameA = TextEditingController(text: 'Team A');
  final _nameB = TextEditingController(text: 'Team B');
  int _overs = 20, _balls = 6, _wide = 1, _nb = 1, _players = 11;
  bool _freeHit = false, _lastAlone = false, _teamBFirst = false;
  final _wickets = TextEditingController(text: '0');
  final _venue = TextEditingController();
  final _tournament = TextEditingController();
  MatchType _type = MatchType.normal;
  DateTime? _when;
  bool _advanced = false;
  String? _error;

  Future<void> _pickTeam(bool isA) async {
    final app = context.read<AppController>();
    final other = isA ? _savedB : _savedA;
    final choices = app.teams.where((t) => t.id != other?.id).toList();
    var query = '';
    final picked = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      builder: (c) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.75,
          maxChildSize: 0.95,
          builder: (c, sc) => StatefulBuilder(builder: (c, set) {
            final q = query.trim().toLowerCase();
            final saved = choices.where((t) => q.isEmpty || t.name.toLowerCase().contains(q) || t.code.toLowerCase().contains(q)).toList();
            return SingleChildScrollView(
              controller: sc,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Choose a team', style: c.tt.titleLarge),
                const SizedBox(height: 12),
                AppCard(
                  onTap: () => Navigator.pop(c, 'quick'),
                  child: Row(children: [
                    Icon(Icons.bolt_rounded, color: c.cs.primary),
                    const SizedBox(width: 12),
                    Expanded(child: Text('Quick team (type a name, add players later)', style: c.tt.titleSmall)),
                  ]),
                ),
                const SizedBox(height: 14),
                if (saved.isNotEmpty) ...[Text('YOUR TEAMS', style: c.tt.labelSmall), const SizedBox(height: 8)],
                for (final t in saved)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppCard(
                      onTap: () => Navigator.pop(c, t),
                      child: Row(children: [
                        TeamAvatar(name: t.name, logo: app.images.teamLogo(t.id), size: 40),
                        const SizedBox(width: 12),
                        Expanded(child: Text(t.name, style: c.tt.titleSmall)),
                        Text('${t.players.length} players', style: c.tt.bodySmall),
                      ]),
                    ),
                  ),
                const SizedBox(height: 4),
                PublicTeamSearch(
                  exclude: {for (final t in app.teams) t.id},
                  onQuery: (v) => set(() => query = v),
                  onPick: (t) => Navigator.pop(c, t),
                ),
              ]),
            );
          }),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    var saved = picked is RegisteredTeam ? picked : null;
    if (picked is PublicTeam) {
      saved = app.importPublicTeam(picked);
      if (saved == null) {
        setState(() => _error = '${picked.name} could not be added. A team needs at least 2 players.');
        return;
      }
      if (saved.id == other?.id) return;
    }
    final chosen = saved;
    setState(() {
      _error = null;
      if (isA) {
        _savedA = chosen;
        if (chosen != null) _nameA.text = chosen.name;
      } else {
        _savedB = chosen;
        if (chosen != null) _nameB.text = chosen.name;
      }
    });
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: _when ?? now, firstDate: DateTime(now.year - 2), lastDate: DateTime(now.year + 2));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_when ?? now));
    if (t == null) return;
    setState(() => _when = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  void _next() {
    final app = context.read<AppController>();
    final w = int.tryParse(_wickets.text.trim()) ?? 0;
    final err = app.prepareMatch(
      savedA: _savedA,
      savedB: _savedB,
      nameA: _nameA.text,
      nameB: _nameB.text,
      overs: _overs,
      ballsPerOver: _balls,
      widePenalty: _wide,
      noBallPenalty: _nb,
      playersPerTeam: _players,
      freeHit: _freeHit,
      lastBatterCanBatAlone: _lastAlone,
      maxWickets: w <= 0 ? null : w,
      teamBFirst: _teamBFirst,
      details: MatchDetails(startMillis: _when?.millisecondsSinceEpoch, venue: _venue.text, type: _type, tournamentName: _tournament.text),
    );
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    final setupRoute = ModalRoute.of(context);
    Navigator.push(context, MaterialPageRoute(builder: (_) => LineupScreen(secondInnings: false, setupRoute: setupRoute)));
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Scaffold(
      appBar: AppBar(title: const Text('New match')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 40), children: [
        _step(context, '1', 'Teams'),
        _teamTile(context, 'Team A', _savedA, _nameA, () => _pickTeam(true)),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Center(child: Text('VS', style: context.tt.labelMedium?.copyWith(color: cs.primary, letterSpacing: 2))),
        ),
        _teamTile(context, 'Team B', _savedB, _nameB, () => _pickTeam(false)),

        _step(context, '2', 'Who bats first?'),
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: false, label: Text(_savedA?.name ?? (_nameA.text.isEmpty ? 'Team A' : _nameA.text), maxLines: 1, overflow: TextOverflow.ellipsis)),
            ButtonSegment(value: true, label: Text(_savedB?.name ?? (_nameB.text.isEmpty ? 'Team B' : _nameB.text), maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
          selected: {_teamBFirst},
          onSelectionChanged: (s) => setState(() => _teamBFirst = s.first),
        ),

        _step(context, '3', 'Rules'),
        AppCard(
          child: Column(children: [
            _TypedStepper(label: 'Overs per innings', value: _overs, min: 1, max: 50, onChanged: (v) => setState(() => _overs = v)),
            const Divider(height: 22),
            _TypedStepper(label: 'Balls per over', value: _balls, min: 1, max: 12, onChanged: (v) => setState(() => _balls = v)),
            const Divider(height: 22),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Free hit after no-ball'), value: _freeHit, onChanged: (v) => setState(() => _freeHit = v)),
            InkWell(
              onTap: () => setState(() => _advanced = !_advanced),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(children: [
                  Expanded(child: Text('More rules', style: context.tt.titleSmall?.copyWith(color: cs.primary))),
                  Icon(_advanced ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: cs.primary),
                ]),
              ),
            ),
            if (_advanced) ...[
              _stepper(context, 'Wide penalty runs', _wide, 0, 10, (v) => setState(() => _wide = v)),
              const Divider(height: 22),
              _stepper(context, 'No-ball penalty runs', _nb, 0, 10, (v) => setState(() => _nb = v)),
              const Divider(height: 22),
              _stepper(context, 'Players per team', _players, 2, 25, (v) => setState(() => _players = v)),
              const Divider(height: 22),
              Row(children: [
                Expanded(child: Text('Wickets to end innings (0 = automatic)', style: context.tt.bodyMedium)),
                SizedBox(width: 70, child: TextField(controller: _wickets, keyboardType: TextInputType.number, textAlign: TextAlign.center)),
              ]),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Last batter can bat alone'), value: _lastAlone, onChanged: (v) => setState(() => _lastAlone = v)),
            ],
          ]),
        ),

        _step(context, '4', 'Details (optional)'),
        AppCard(
          child: Column(children: [
            TextField(controller: _venue, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Venue', prefixIcon: Icon(Icons.place_outlined))),
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _pickDateTime,
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'Date & time', prefixIcon: Icon(Icons.event_rounded)),
                child: Text(_when == null ? 'Now' : '${DateFormat('EEE, d MMM yyyy').format(_when!)} · ${DateFormat('h:mm a').format(_when!)}'),
              ),
            ),
            const SizedBox(height: 12),
            SegmentedButton<MatchType>(
              showSelectedIcon: false,
              segments: [for (final t in MatchType.values) ButtonSegment(value: t, label: Text(t.label))],
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
            if (_type == MatchType.tournament) ...[
              const SizedBox(height: 12),
              TextField(controller: _tournament, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Tournament name')),
            ],
          ]),
        ),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 14), child: Text(_error!, style: TextStyle(color: cs.error))),
        const SizedBox(height: 24),
        PrimaryButton(label: 'Next: players', icon: Icons.arrow_forward_rounded, onPressed: _next),
      ]),
    );
  }

  Widget _step(BuildContext context, String n, String title) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 24, 2, 10),
        child: Row(children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: context.cs.primary.withOpacity(0.16), shape: BoxShape.circle),
            child: Text(n, style: TextStyle(color: context.cs.primary, fontWeight: FontWeight.w800, fontSize: 12)),
          ),
          const SizedBox(width: 10),
          Text(title, style: context.tt.titleMedium),
        ]),
      );

  Widget _teamTile(BuildContext context, String label, RegisteredTeam? saved, TextEditingController ctrl, VoidCallback pick) {
    final app = context.read<AppController>();
    return AppCard(
      child: Row(children: [
        TeamAvatar(name: saved?.name ?? ctrl.text, logo: saved == null ? null : app.images.teamLogo(saved.id), size: 46),
        const SizedBox(width: 14),
        Expanded(
          child: saved != null
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(saved.name, style: context.tt.titleMedium),
                  Text('${saved.players.length} saved players', style: context.tt.bodySmall),
                ])
              : TextField(
                  controller: ctrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(labelText: '$label (quick team)', isDense: true),
                  onChanged: (_) => setState(() {}),
                ),
        ),
        const SizedBox(width: 8),
        IconButton.filledTonal(onPressed: pick, icon: const Icon(Icons.swap_horiz_rounded), tooltip: 'Choose a saved or public team'),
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

/// A - / + stepper whose number can also be typed.
class _TypedStepper extends StatefulWidget {
  const _TypedStepper({required this.label, required this.value, required this.min, required this.max, required this.onChanged});
  final String label;
  final int value, min, max;
  final ValueChanged<int> onChanged;
  @override
  State<_TypedStepper> createState() => _TypedStepperState();
}

class _TypedStepperState extends State<_TypedStepper> {
  late final _text = TextEditingController(text: '${widget.value}');
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    // Leaving the box empty or half typed puts the real value back.
    _focus.addListener(() {
      if (!_focus.hasFocus) _text.text = '${widget.value}';
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _step(int by) {
    final v = widget.value + by;
    _text.text = '$v';
    widget.onChanged(v);
  }

  void _typed(String s) {
    final n = int.tryParse(s);
    if (n == null) return;
    final v = n.clamp(widget.min, widget.max).toInt();
    if (n > widget.max) {
      _text.value = TextEditingValue(text: '$v', selection: TextSelection.collapsed(offset: '$v'.length));
    }
    widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Text(widget.label, style: context.tt.bodyMedium)),
        IconButton.filledTonal(onPressed: widget.value > widget.min ? () => _step(-1) : null, icon: const Icon(Icons.remove_rounded), visualDensity: VisualDensity.compact),
        SizedBox(
          width: 56,
          child: TextField(
            controller: _text,
            focusNode: _focus,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
            textAlign: TextAlign.center,
            style: context.tt.titleMedium,
            decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(vertical: 8)),
            onTap: () => _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length),
            onChanged: _typed,
          ),
        ),
        IconButton.filledTonal(onPressed: widget.value < widget.max ? () => _step(1) : null, icon: const Icon(Icons.add_rounded), visualDensity: VisualDensity.compact),
      ]);
}
