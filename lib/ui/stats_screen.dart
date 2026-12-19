import '../core/friendly_error.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/discover.dart';
import '../domain/stats.dart';
import '../state/app_controller.dart';
import 'profile_widgets.dart';
import 'public_player_screen.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key, this.clubName, this.clubTeams});
  final String? clubName;
  final Set<String>? clubTeams;
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  StatsPeriod _period = StatsPeriod.allTime;
  bool _public = false;
  int _tab = 0;
  List<MatchInput>? _publicInputs;
  bool _loading = false;
  String? _error;

  Future<void> _loadPublic() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await context.read<AppController>().publicDir.recentMatches();
      _publicInputs = [for (final m in list) if (m.session != null) MatchInput(m.session!, m.publishedAt, m.docId)];
    } catch (e) {
      _error = 'Could not load public matches. ${friendlyError(e)}';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final now = DateTime.now().millisecondsSinceEpoch;
    final (from, to) = _period.range(now);
    final inputs = _public ? (_publicInputs ?? []) : app.myMatchInputs;
    final players = StatsCalculator.compute(inputs, _public ? const [] : app.manualEntries, StatsFilter(fromMillis: from, toMillis: to, teamNames: widget.clubTeams));
    final lists = [Leaderboards.batting(players), Leaderboards.bowling(players), Leaderboards.fielding(players), Leaderboards.mvp(players)];
    final hall = HallOfFame.build(players);
    final labels = ['Batting', 'Bowling', 'Fielding', 'MVP', 'Records'];

    return Scaffold(
      appBar: AppBar(title: Text(widget.clubName == null ? 'Stats' : '${widget.clubName} stats')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 40), children: [
        Row(children: [
          Expanded(
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [ButtonSegment(value: false, label: Text('My matches')), ButtonSegment(value: true, label: Text('Public'))],
              selected: {_public},
              onSelectionChanged: (s) {
                setState(() => _public = s.first);
                if (_public && _publicInputs == null) _loadPublic();
              },
            ),
          ),
        ]),
        const SizedBox(height: 12),
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final p in StatsPeriod.values)
              Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(p.label), selected: _period == p, showCheckmark: false, onSelected: (_) => setState(() => _period = p))),
          ]),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final (i, l) in labels.indexed)
              Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(l), selected: _tab == i, showCheckmark: false, onSelected: (_) => setState(() => _tab = i))),
          ]),
        ),
        const SizedBox(height: 14),
        if (_loading) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
        if (_error != null) Text(_error!, style: TextStyle(color: context.cs.error)),
        if (!_loading && players.isEmpty) const AppCard(child: EmptyState(icon: Icons.bar_chart_rounded, title: 'No stats yet', message: 'Finish a match or add a past score.')),
        if (!_loading && players.isNotEmpty)
          if (_tab == 4)
            ...hall.map((h) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GlassCard(
                    onTap: () => _open(players, h.playerKey),
                    child: Row(children: [
                      Icon(Icons.military_tech_rounded, color: context.hz.gold),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(h.title, style: context.tt.bodySmall), Text(h.playerName, style: context.tt.titleSmall)])),
                      Text(h.value, style: context.tt.titleLarge?.copyWith(color: context.cs.primary)),
                    ]),
                  ),
                ))
          else
            ...[for (final (i, p) in lists[_tab].indexed) _row(context, i, p, players)],
      ]),
    );
  }

  void _open(List<PlayerStats> all, String key) {
    final p = all.where((x) => x.key == key).firstOrNull;
    if (p != null) _openPlayer(p);
  }

  /// My matches keeps the personal stats page; the Public tab opens the public player profile
  /// (the same screen as from a public team).
  void _openPlayer(PlayerStats p) {
    if (_public) {
      _openPublicProfile(p);
    } else {
      Navigator.push(context, MaterialPageRoute(builder: (_) => PlayerStatsScreen(player: p)));
    }
  }

  Future<void> _openPublicProfile(PlayerStats p) async {
    final dir = context.read<AppController>().publicDir;
    final nav = Navigator.of(context);
    final teamNames = {for (final b in p.batting) b.teamName.toLowerCase()};
    PublicTeam? team;
    try {
      final found = await dir.searchPlayers(p.code.isNotEmpty ? p.code : p.name);
      bool same((PublicTeam, String, String) f) => p.code.isNotEmpty ? f.$3.toUpperCase() == p.code.toUpperCase() : f.$2.trim().toLowerCase() == p.name.trim().toLowerCase();
      final matching = found.where(same).toList();
      final preferred = matching.where((f) => teamNames.contains(f.$1.name.toLowerCase())).firstOrNull ?? matching.firstOrNull;
      team = preferred?.$1;
    } catch (_) {}
    // A player whose team is no longer shared still gets a profile, built from the team's public matches.
    team ??= PublicTeam(
      docId: '',
      ownerUid: '',
      name: p.batting.isNotEmpty ? p.batting.first.teamName : (p.bowling.isNotEmpty ? p.bowling.first.teamName : ''),
      players: [p.name],
      publishedAt: 0,
    );
    if (!mounted) return;
    nav.push(MaterialPageRoute(builder: (_) => PublicPlayerScreen(team: team!, player: p.name)));
  }

  Widget _row(BuildContext context, int i, PlayerStats p, List<PlayerStats> all) {
    final (big, small) = switch (_tab) {
      0 => ('${p.runs}', '${p.innings} inn · HS ${p.highScoreText} · SR ${Fmt.sig3(p.strikeRate)}'),
      1 => ('${p.wickets}', '${p.oversText} ov · Eco ${Fmt.opt(p.economy)} · Best ${p.bestBowlingText}'),
      2 => ('${p.fielding}', '${p.catches} ct · ${p.stumpings} st · ${p.runOuts} ro'),
      _ => ('${p.mvpPoints}', '${p.matches} matches'),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        onTap: () => _openPlayer(p),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          SizedBox(width: 28, child: Text('${i + 1}', style: context.tt.titleSmall?.copyWith(color: i < 3 ? context.hz.gold : context.cs.onSurfaceVariant))),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(p.name, style: context.tt.titleSmall), Text(small, style: context.tt.bodySmall)])),
          Text(big, style: context.tt.headlineSmall?.copyWith(color: context.cs.primary)),
        ]),
      ),
    );
  }
}

class PlayerStatsScreen extends StatelessWidget {
  const PlayerStatsScreen({super.key, required this.player});
  final PlayerStats player;

  @override
  Widget build(BuildContext context) {
    final p = player;
    final bat = [...p.batting]..sort((a, b) => b.timeMillis.compareTo(a.timeMillis));
    final bowl = [...p.bowling]..sort((a, b) => b.timeMillis.compareTo(a.timeMillis));
    return Scaffold(
      appBar: AppBar(title: Text(p.name)),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 40), children: [
        Row(children: [
          TeamAvatar(name: p.name, size: 64),
          const SizedBox(width: 16),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.name, style: context.tt.headlineSmall),
            Text('${p.matches} matches${p.code.isEmpty ? '' : ' · ID ${p.code}'}', style: context.tt.bodySmall),
          ])),
        ]),
        const SizedBox(height: 18),
        StatGrid(columns: 2, [StatItem('Matches', '${p.matches}'), StatItem('MVP', '${p.mvpPoints}')]),
        const SectionHeader('Batting'),
        StatGrid([
          StatItem('Runs', '${p.runs}'), StatItem('Inns', '${p.innings}'), StatItem('High', p.highScoreText),
          StatItem('Avg', Fmt.sig3(p.battingAverage)), StatItem('SR', Fmt.sig3(p.strikeRate)), StatItem('50s/100s', '${p.fifties}/${p.hundreds}'),
          StatItem('4s', '${p.fours}'), StatItem('6s', '${p.sixes}'), StatItem('Ducks', '${p.ducks}'),
        ]),
        const SectionHeader('Bowling'),
        StatGrid([
          StatItem('Wickets', '${p.wickets}'), StatItem('Overs', p.oversText), StatItem('Eco', Fmt.opt(p.economy)),
          StatItem('Best', p.bestBowlingText), StatItem('Avg', Fmt.sig3(p.bowlingAverage)), StatItem('Maidens', '${p.maidens}'),
        ]),
        const SectionHeader('Fielding'),
        StatGrid([StatItem('Catches', '${p.catches}'), StatItem('Stumpings', '${p.stumpings}'), StatItem('Run outs', '${p.runOuts}')]),
        if (bat.isNotEmpty) ...[
          const SectionHeader('Innings'),
          for (final b in bat.take(15))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(b.label, style: context.tt.titleSmall), Text(b.teamName, style: context.tt.bodySmall)])),
                  Text('${b.runs}${b.notOut ? '*' : ''}', style: context.tt.titleLarge),
                  Text(' (${b.balls})', style: context.tt.bodySmall),
                ]),
              ),
            ),
        ],
        if (bowl.isNotEmpty) ...[
          const SectionHeader('Spells'),
          for (final b in bowl.take(15))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(children: [
                  Expanded(child: Text(b.label, style: context.tt.titleSmall)),
                  Text('${b.wickets}/${b.runs}', style: context.tt.titleMedium),
                  Text('  ${b.oversText} ov', style: context.tt.bodySmall),
                ]),
              ),
            ),
        ],
      ]),
    );
  }
}
