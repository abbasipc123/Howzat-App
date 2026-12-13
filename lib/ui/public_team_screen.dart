import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/discover.dart';
import '../domain/public_profiles.dart';
import '../state/app_controller.dart';
import 'discover_screen.dart';
import 'profile_widgets.dart';
import 'public_player_screen.dart';

class _Entry {
  const _Entry(this.name, this.career);
  final String name;
  final PlayerCareer? career;
}

/// Public team profile: Overview, Squad, Matches and Stats.
class PublicTeamScreen extends StatefulWidget {
  const PublicTeamScreen({super.key, required this.team});
  final PublicTeam team;
  @override
  State<PublicTeamScreen> createState() => _PublicTeamScreenState();
}

class _PublicTeamScreenState extends State<PublicTeamScreen> {
  PublicTeam get team => widget.team;
  late final List<String> _players = () {
    final seen = <String>{};
    return team.players.where((p) => p.trim().isNotEmpty && seen.add(p.trim().toLowerCase())).toList()
      ..sort((a, b) => a.trim().toLowerCase().compareTo(b.trim().toLowerCase()));
  }();

  TeamRecord? _record;
  List<PlayerCareer> _squad = const [];
  final Map<String, String> _logos = {};
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final dir = context.read<AppController>().publicDir;
    var decoded = <DecodedPublicMatch>[];
    try {
      decoded = (await dir.matchesOfTeam(team.name, team.code)).map(DecodedPublicMatch.new).toList();
    } catch (_) {
      _failed = true;
    }
    if (!mounted) return;
    setState(() {
      _record = PublicProfiles.teamRecord(team.name, decoded, DateTime.now().millisecondsSinceEpoch, team.code);
      _squad = [for (final p in _players) PublicProfiles.playerCareer(team.name, p, decoded, team.code, team.codeOfPlayer(p))];
    });
    // Opponent logos are slower lookups, so they fill in afterwards.
    final opponents = <String>{for (final l in _record!.lines.take(30)) l.opponent};
    for (final o in opponents) {
      try {
        final hit = (await dir.searchTeams(o)).where((t) => t.name.toLowerCase() == o.toLowerCase() && t.logoBase64 != null).firstOrNull;
        if (!mounted) return;
        if (hit != null) setState(() => _logos[o.toLowerCase()] = hit.logoBase64!);
      } catch (_) {}
    }
  }

  void _player(String name) => Navigator.push(context, MaterialPageRoute(builder: (_) => PublicPlayerScreen(team: team, player: name)));

  List<_Entry> get _entries {
    final all = [for (final (i, p) in _players.indexed) _Entry(p, i < _squad.length ? _squad[i] : null)];
    // Lead with the players who have done the most.
    int score(_Entry e) => (e.career?.runs ?? 0) + (e.career?.wickets ?? 0) * 20;
    if (_record != null) all.sort((a, b) => score(b).compareTo(score(a)));
    return all;
  }

  @override
  Widget build(BuildContext context) {
    final r = _record;
    final form = r?.recentForm() ?? const <MatchOutcome>[];
    return TabbedPage(
      appBar: AppBar(title: Text(team.name, style: context.tt.titleMedium)),
      tabs: const ['Overview', 'Squad', 'Matches', 'Stats'],
      header: [
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Avatar64(name: team.name, data: team.logoBase64, size: 80),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('PUBLIC TEAM', style: context.tt.labelSmall),
                  Text(team.name, style: context.tt.headlineSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                  if (team.code.isNotEmpty) CopyId(label: 'Team ID', id: team.code),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              const Pill('PUBLIC'),
              Pill('${_players.length} ${_players.length == 1 ? 'PLAYER' : 'PLAYERS'}'),
              if ((r?.liveCount ?? 0) > 0) const Pill('LIVE NOW', dot: true, color: Color(0xFFFF5C6A)),
            ]),
            if (form.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(children: [
                Text('FORM', style: context.tt.labelSmall),
                const SizedBox(width: 10),
                for (final o in form) Padding(padding: const EdgeInsets.only(right: 6), child: OutcomeDot(o)),
              ]),
            ],
          ]),
        ),
        if (_failed) const Note('Match history could not be loaded. Check your connection and open the team again.'),
      ],
      builder: (context, tab, go) => switch (tab) {
        0 => _overview(go),
        1 => _squadTab(),
        2 => _matchesTab(),
        _ => _statsTab(),
      },
    );
  }

  List<Widget> _overview(void Function(int) go) {
    final r = _record;
    String v(String Function(TeamRecord) f) => r == null ? '…' : f(r);
    final entries = _entries;
    return [
      StatGrid([
        StatItem('Played', v((x) => '${x.played}'), 'All time'),
        StatItem('Won', v((x) => '${x.wins}'), v((x) => pctText(x.percent(x.wins)))),
        StatItem('Lost', v((x) => '${x.losses}'), v((x) => pctText(x.percent(x.losses)))),
        StatItem('Tied', v((x) => '${x.ties}'), v((x) => pctText(x.percent(x.ties)))),
        StatItem('No result', v((x) => '${x.noResults}'), v((x) => pctText(x.percent(x.noResults)))),
        StatItem('Win rate', v((x) => pctText(x.winRate)), 'Won / played'),
      ]),
      SectionHeader('Recent matches', action: (r?.lines.length ?? 0) > 3 ? 'View all' : null, onAction: () => go(2)),
      if (r == null)
        const LoadingBlock('Loading match history…')
      else if (r.lines.isEmpty)
        AppCard(child: Text('Publicly shared matches featuring ${team.name} will appear here.', style: context.tt.bodySmall))
      else
        for (final l in r.lines.take(3)) _matchItem(l),
      SectionHeader('Squad', action: entries.length > 5 ? 'View all' : null, onAction: () => go(1)),
      if (entries.isEmpty)
        AppCard(child: Text('The team owner has not published a player list.', style: context.tt.bodySmall))
      else
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final e in entries.take(10))
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: SizedBox(width: 128, child: _playerCard(e)),
              ),
          ]),
        ),
      const SectionHeader('Team performance'),
      AppCard(
        child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            ProgressRing(fraction: (r?.winRate ?? 0) / 100, center: r == null ? '…' : pctText(r.winRate), caption: 'Win rate'),
            ProgressRing(
              fraction: (r?.averageRuns ?? 0) / ((r?.highestTotal ?? 0) == 0 ? 1 : r!.highestTotal!),
              center: r == null ? '…' : fmtNum(r.averageRuns),
              caption: 'Avg. runs',
            ),
            ProgressRing(fraction: (r?.averageWickets ?? 0) / 10, center: r == null ? '…' : fmtNum(r.averageWickets), caption: 'Avg. wickets'),
          ]),
          const SizedBox(height: 18),
          Align(alignment: Alignment.centerLeft, child: Text('RUNS SCORED · LAST 5 MATCHES', style: context.tt.labelSmall)),
          SeriesChart(line: true, values: [for (final x in r?.recentRuns() ?? const <int>[]) x.toDouble()]),
        ]),
      ),
    ];
  }

  Widget _playerCard(_Entry e) {
    final c = e.career;
    final (value, label) = (c == null || c.matches == 0)
        ? ('—', 'No matches')
        : (c.role == 'Bowler' ? ('${c.wickets}', 'Wickets') : ('${c.runs}', 'Runs'));
    return AppCard(
      padding: const EdgeInsets.all(12),
      onTap: () => _player(e.name),
      child: Column(children: [
        Avatar64(name: e.name, data: team.photoOf(e.name), size: 56),
        const SizedBox(height: 8),
        Text(e.name.trim(), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.titleSmall),
        Text(c?.role ?? 'Squad member', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.bodySmall),
        const SizedBox(height: 6),
        Text(value, style: context.tt.titleLarge?.copyWith(color: context.cs.primary)),
        Text(label, style: context.tt.labelSmall),
      ]),
    );
  }

  List<Widget> _squadTab() {
    final entries = _entries;
    return [
      SectionHeader('${entries.length} ${entries.length == 1 ? 'player' : 'players'} · tap for profile'),
      if (entries.isEmpty) AppCard(child: Text('The team owner has not published a player list.', style: context.tt.bodySmall)),
      for (final e in entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: AppCard(
            onTap: () => _player(e.name),
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Avatar64(name: e.name, data: team.photoOf(e.name), size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.name.trim(), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.titleSmall),
                  Text(
                    (e.career?.matches ?? 0) > 0 ? '${e.career!.role} · ${e.career!.matches} ${e.career!.matches == 1 ? 'match' : 'matches'}' : 'Squad member',
                    style: context.tt.bodySmall,
                  ),
                ]),
              ),
              if ((e.career?.matches ?? 0) > 0)
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('${e.career!.runs} runs', style: context.tt.labelLarge?.copyWith(color: context.cs.primary)),
                  Text('${e.career!.wickets} wkts', style: context.tt.bodySmall),
                ]),
              Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
            ]),
          ),
        ),
    ];
  }

  List<Widget> _matchesTab() {
    final r = _record;
    if (r == null) return const [LoadingBlock('Loading match history…')];
    if (r.lines.isEmpty) return const [EmptyState(icon: Icons.sports_cricket_outlined, title: 'No matches yet', message: 'Publicly shared matches of this team appear here.')];
    return [
      SectionHeader('${r.lines.length} public ${r.lines.length == 1 ? 'scorecard' : 'scorecards'}'),
      for (final l in r.lines.take(50)) _matchItem(l),
    ];
  }

  Widget _matchItem(TeamMatchLine l) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppCard(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PublicMatchScreen(docId: l.match.docId))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              OutcomeDot(l.outcome),
              const Spacer(),
              Text(shortDate(l.whenMillis), style: context.tt.bodySmall),
            ]),
            const SizedBox(height: 10),
            _side(team.name, team.logoBase64, l.scoreFor),
            const SizedBox(height: 6),
            _side(l.opponent, _logos[l.opponent.toLowerCase()], l.scoreAgainst),
            if (l.match.summary.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(l.match.summary, style: context.tt.bodySmall?.copyWith(color: context.cs.primary)),
            ],
          ]),
        ),
      );

  Widget _side(String name, String? logo, String? score) => Row(children: [
        Avatar64(name: name, data: logo, size: 28),
        const SizedBox(width: 10),
        Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.titleSmall)),
        Text(score ?? 'Yet to bat', style: score == null ? context.tt.bodySmall : context.tt.titleSmall),
      ]);

  List<Widget> _statsTab() {
    final r = _record;
    String v(String Function(TeamRecord) f) => r == null ? '…' : f(r);
    PlayerCareer? best(int Function(PlayerCareer) f) {
      PlayerCareer? out;
      for (final c in _squad) {
        if (f(c) > 0 && (out == null || f(c) > f(out))) out = c;
      }
      return out;
    }

    final runs = best((c) => c.runs), wkts = best((c) => c.wickets);
    Widget performer(PlayerCareer c, String caption, String value) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: AppCard(
            onTap: () => _player(c.name),
            child: Row(children: [
              Avatar64(name: c.name, data: team.photoOf(c.name), size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(caption.toUpperCase(), style: context.tt.labelSmall),
                  Text(c.name, style: context.tt.titleSmall),
                ]),
              ),
              Text(value, style: context.tt.titleMedium?.copyWith(color: context.cs.primary)),
            ]),
          ),
        );
    return [
      const SectionHeader('Team statistics'),
      StatGrid(columns: 2, [
        StatItem('Win rate', v((x) => pctText(x.winRate)), 'Won / played'),
        StatItem('Avg. runs', v((x) => fmtNum(x.averageRuns)), 'Scored per match'),
        StatItem('Avg. conceded', v((x) => fmtNum(x.averageConceded)), 'Per match'),
        StatItem('Avg. wickets', v((x) => fmtNum(x.averageWickets)), 'Taken per match'),
        StatItem('Highest', v((x) => '${x.highestTotal ?? '—'}'), 'Team total'),
        StatItem('Lowest', v((x) => '${x.lowestTotal ?? '—'}'), 'Team total'),
      ]),
      const SectionHeader('Top performers'),
      if (r == null)
        const LoadingBlock('Loading squad figures…')
      else if (runs == null && wkts == null)
        AppCard(child: Text('Top performers appear once a scorecard with this squad has been shared.', style: context.tt.bodySmall))
      else ...[
        if (runs != null) performer(runs, 'Most runs', '${runs.runs} runs'),
        if (wkts != null) performer(wkts, 'Most wickets', '${wkts.wickets} wkts'),
      ],
      const Note('Calculated from publicly shared scorecards of this team. Matches in progress are not counted until they finish; private matches are not included.'),
    ];
  }
}

class OutcomeDot extends StatelessWidget {
  const OutcomeDot(this.outcome, {super.key});
  final MatchOutcome outcome;
  @override
  Widget build(BuildContext context) => Pill(
        outcome.short,
        color: switch (outcome) {
          MatchOutcome.win => context.hz.success,
          MatchOutcome.loss || MatchOutcome.live => context.hz.danger,
          _ => context.cs.onSurfaceVariant,
        },
      );
}
