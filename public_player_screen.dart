import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/discover.dart';
import '../domain/public_profiles.dart';
import '../state/app_controller.dart';
import 'discover_screen.dart';
import 'profile_widgets.dart';

/// Public player profile: Overview, Batting, Bowling, Matches and Compare.
class PublicPlayerScreen extends StatefulWidget {
  const PublicPlayerScreen({super.key, required this.team, required this.player});
  final PublicTeam team;
  final String player;
  @override
  State<PublicPlayerScreen> createState() => _PublicPlayerScreenState();
}

class _PublicPlayerScreenState extends State<PublicPlayerScreen> {
  PublicTeam get team => widget.team;
  String get player => widget.player.trim();

  PlayerCareer? _career;
  List<PlayerCareer> _peers = const [];
  bool _average = false;
  int _peer = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var decoded = <DecodedPublicMatch>[];
    try {
      decoded = (await context.read<AppController>().publicDir.matchesOfTeam(team.name, team.code)).map(DecodedPublicMatch.new).toList();
    } catch (_) {}
    if (!mounted) return;
    PlayerCareer of(String n) => PublicProfiles.playerCareer(team.name, n, decoded, team.code, team.codeOfPlayer(n));
    setState(() {
      _career = of(player);
      _peers = team.players
          .where((p) => p.trim().toLowerCase() != player.toLowerCase())
          .map(of)
          .where((c) => c.matches > 0 || c.runs > 0 || c.wickets > 0)
          .toList()
        ..sort((a, b) => b.runs != a.runs ? b.runs.compareTo(a.runs) : b.wickets.compareTo(a.wickets));
    });
  }

  void _open(PublicMatch m) => Navigator.push(context, MaterialPageRoute(builder: (_) => PublicMatchScreen(docId: m.docId)));

  String _v(String Function(PlayerCareer) f) => _career == null ? '…' : f(_career!);

  @override
  Widget build(BuildContext context) {
    final c = _career;
    final code = team.codeOfPlayer(player);
    return TabbedPage(
      appBar: AppBar(title: Text(player, style: context.tt.titleMedium)),
      tabs: const ['Overview', 'Batting', 'Bowling', 'Matches', 'Compare'],
      header: [
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Avatar64(name: player, data: team.photoOf(player), size: 88),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('PUBLIC SQUAD MEMBER', style: context.tt.labelSmall),
                  Text(player, style: context.tt.headlineSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Row(children: [
                    if (team.logoBase64 != null) ...[Avatar64(name: team.name, data: team.logoBase64, size: 20), const SizedBox(width: 6)],
                    Flexible(child: Text(team.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.bodyMedium)),
                  ]),
                  if (code.isNotEmpty) CopyId(label: 'Player ID', id: code),
                ]),
              ),
            ]),
            if (c != null) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 8, children: [Pill(c.role.toUpperCase()), Pill('${c.matches} ${c.matches == 1 ? 'MATCH' : 'MATCHES'}')]),
            ],
          ]),
        ),
      ],
      builder: (context, tab, go) => [
        ...switch (tab) {
          0 => _overview(go),
          1 => _batting(),
          2 => _bowling(),
          3 => _matches(),
          _ => _compare(),
        },
        const Note("Calculated from this team's publicly shared scorecards. Private matches are not included, and fielding is not recorded."),
      ],
    );
  }

  List<Widget> _overview(void Function(int) go) {
    final c = _career;
    final innings = c?.battingInnings ?? const <PublicInnings>[];
    final shown = innings.length > 30 ? innings.sublist(innings.length - 30) : innings;
    final running = c?.runningAverage ?? const <double?>[];
    final values = _average
        ? [for (final a in running.length > 30 ? running.sublist(running.length - 30) : running) a ?? 0.0]
        : [for (final i in shown) i.runs.toDouble()];
    final best = c?.highest;
    return [
      StatGrid([
        StatItem('Matches', _v((x) => '${x.matches}'), 'Total'),
        StatItem('Runs', _v((x) => '${x.runs}'), 'Total'),
        StatItem('Average', _v((x) => fmtNum(x.average, 2)), 'Batting'),
        StatItem('Strike rate', _v((x) => fmtNum(x.strikeRate, 2)), 'Per 100 balls'),
        StatItem('50s / 100s', _v((x) => '${x.fifties} / ${x.hundreds}')),
        if ((c?.spells ?? 0) > 0) StatItem('Wickets', '${c!.wickets}', '${c.oversText} overs'),
        if ((c?.spells ?? 0) > 0) StatItem('Economy', fmtNum(c!.economy, 2), 'Runs per over'),
        if ((c?.spells ?? 0) > 0) StatItem('Best', c!.bestFigures?.figuresText ?? '—', 'Bowling'),
      ]),
      const SectionHeader('Batting overview'),
      AppCard(
        child: c == null
            ? const LoadingBlock('Loading innings…')
            : innings.isEmpty
                ? Text('No batting innings in public scorecards yet.', style: context.tt.bodySmall)
                : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      flex: 4,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Highest score', style: context.tt.bodySmall),
                        Text(best?.scoreText ?? '—', style: context.tt.displaySmall?.copyWith(color: context.cs.primary)),
                        if (best != null) Text('vs ${best.opponent}\n${shortDate(best.whenMillis)}', style: context.tt.bodySmall),
                      ]),
                    ),
                    Expanded(
                      flex: 6,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Last 5 innings', style: context.tt.bodySmall),
                        const SizedBox(height: 4),
                        for (final i in innings.reversed.take(5))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(children: [
                              SizedBox(width: 48, child: Text(i.scoreText, style: context.tt.titleSmall)),
                              Expanded(child: Text('vs ${i.opponent}', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.bodySmall)),
                            ]),
                          ),
                      ]),
                    ),
                  ]),
      ),
      const SectionHeader('Run timeline'),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [ButtonSegment(value: false, label: Text('Runs')), ButtonSegment(value: true, label: Text('Average'))],
            selected: {_average},
            onSelectionChanged: (s) => setState(() => _average = s.first),
          ),
          const SizedBox(height: 10),
          SeriesChart(
            line: _average,
            values: values,
            startLabel: shown.isEmpty ? null : shortDay(shown.first.whenMillis),
            endLabel: shown.isEmpty ? null : shortDay(shown.last.whenMillis),
          ),
          if (_average && values.isNotEmpty) const Note('Career average after each innings, from the first dismissal.'),
        ]),
      ),
      SectionHeader('Recent matches', action: (c?.lines.length ?? 0) > 5 ? 'View all' : null, onAction: () => go(3)),
      if (c == null)
        const LoadingBlock('Loading match history…')
      else if (c.lines.isEmpty)
        AppCard(child: Text('Matches containing this player in public scorecards will appear here.', style: context.tt.bodySmall))
      else
        _battingTable(c.lines.take(5).toList(), showBowling: false),
    ];
  }

  Widget _battingTable(List<PlayerMatchLine> lines, {required bool showBowling}) => DataTableCard(
        headers: const ['Match', 'R', 'B', 'SR', 'Status'],
        flex: const [26, 8, 8, 11, 12],
        rows: [
          for (final l in lines)
            DataRowItem(
              'vs ${l.opponent}',
              [
                l.batting?.scoreText ?? '—',
                l.batting == null ? '—' : '${l.batting!.balls}',
                fmtNum(l.batting?.strikeRate),
                l.batting == null ? 'DNB' : (l.batting!.out ? 'Out' : 'Not out'),
              ],
              subtitle: '${shortDate(l.whenMillis)}${showBowling && l.bowling != null ? '\nBowled ${l.bowling!.oversText} ov · ${l.bowling!.figuresText}' : ''}',
              onTap: () => _open(l.match),
            ),
        ],
      );

  List<Widget> _batting() {
    final c = _career;
    return [
      const SectionHeader('Batting statistics'),
      StatGrid([
        StatItem('Innings', _v((x) => '${x.innings}'), 'Batted'),
        StatItem('Runs', _v((x) => '${x.runs}'), 'Total'),
        StatItem('Average', _v((x) => fmtNum(x.average, 2)), 'Per dismissal'),
        StatItem('Strike rate', _v((x) => fmtNum(x.strikeRate, 2)), 'Per 100 balls'),
        StatItem('Highest', _v((x) => x.highest?.scoreText ?? '—'), 'Best innings'),
        StatItem('Not outs', _v((x) => '${x.notOuts}'), 'Unbeaten'),
        StatItem('Balls faced', _v((x) => '${x.ballsFaced}'), 'Total'),
        StatItem('Fours', _v((x) => '${x.fours}')),
        StatItem('Sixes', _v((x) => '${x.sixes}')),
        StatItem('50s', _v((x) => '${x.fifties}'), '50 – 99'),
        StatItem('100s', _v((x) => '${x.hundreds}'), '100 or more'),
        StatItem('Ducks', _v((x) => '${x.ducks}'), 'Out for 0'),
      ]),
      const SectionHeader('Innings'),
      if (c == null)
        const LoadingBlock('Loading innings…')
      else if (c.battingInnings.isEmpty)
        AppCard(child: Text('Innings appear once this player has batted in a public scorecard.', style: context.tt.bodySmall))
      else
        _battingTable(c.lines.where((l) => l.batting != null).take(30).toList(), showBowling: false),
    ];
  }

  List<Widget> _bowling() {
    final c = _career;
    return [
      const SectionHeader('Bowling statistics'),
      StatGrid([
        StatItem('Wickets', _v((x) => '${x.wickets}'), 'Total'),
        StatItem('Overs', _v((x) => x.oversText), 'Bowled'),
        StatItem('Economy', _v((x) => fmtNum(x.economy, 2)), 'Runs per over'),
        StatItem('Average', _v((x) => fmtNum(x.bowlingAverage, 2)), 'Runs per wicket'),
        StatItem('Strike rate', _v((x) => fmtNum(x.bowlingStrikeRate, 1)), 'Balls per wicket'),
        StatItem('Best', _v((x) => x.bestFigures?.figuresText ?? '—'), 'Figures'),
        StatItem('Maidens', _v((x) => '${x.maidens}'), 'Overs'),
        StatItem('Runs', _v((x) => '${x.runsConceded}'), 'Conceded'),
        StatItem('3+ wkts', _v((x) => '${x.threeWicketHauls}'), 'Hauls'),
      ]),
      const SectionHeader('Spells'),
      if (c == null)
        const LoadingBlock('Loading spells…')
      else if (c.bowlingSpells.isEmpty)
        AppCard(child: Text('Spells appear once this player has bowled in a public scorecard.', style: context.tt.bodySmall))
      else
        DataTableCard(
          headers: const ['Match', 'O', 'M', 'R', 'W', 'Econ'],
          flex: const [26, 8, 7, 8, 7, 10],
          rows: [
            for (final s in c.bowlingSpells.reversed.take(30))
              DataRowItem('vs ${s.opponent}', [s.oversText, '${s.maidens}', '${s.runsConceded}', '${s.wickets}', fmtNum(s.economy)],
                  subtitle: shortDate(s.whenMillis), onTap: () => _open(s.match)),
          ],
        ),
    ];
  }

  List<Widget> _matches() {
    final c = _career;
    if (c == null) return const [LoadingBlock('Loading match history…')];
    if (c.lines.isEmpty) return const [EmptyState(icon: Icons.sports_cricket_outlined, title: 'No past matches yet')];
    return [
      SectionHeader('${c.lines.length} ${c.lines.length == 1 ? 'appearance' : 'appearances'} in public scorecards'),
      _battingTable(c.lines.take(50).toList(), showBowling: true),
    ];
  }

  List<Widget> _compare() {
    final me = _career;
    if (me == null) return const [LoadingBlock('Loading…')];
    if (_peers.isEmpty || me.matches == 0) {
      return const [EmptyState(icon: Icons.compare_arrows_rounded, title: 'Not enough public data', message: 'More teammates need shared scorecards before a comparison can be shown.')];
    }
    final other = _peers[_peer.clamp(0, _peers.length - 1).toInt()];
    Widget head(PlayerCareer p) => Expanded(
          child: Column(children: [
            Avatar64(name: p.name, data: team.photoOf(p.name), size: 56),
            const SizedBox(height: 6),
            Text(p.name, textAlign: TextAlign.center, maxLines: 2, style: context.tt.titleSmall),
          ]),
        );
    // (label, mine, theirs, my text, their text, higher is better)
    final metrics = <(String, num?, num?, String, String, bool)>[
      ('Matches', me.matches, other.matches, '${me.matches}', '${other.matches}', true),
      ('Runs', me.runs, other.runs, '${me.runs}', '${other.runs}', true),
      ('Wickets', me.wickets, other.wickets, '${me.wickets}', '${other.wickets}', true),
      ('Batting avg', me.average, other.average, fmtNum(me.average, 2), fmtNum(other.average, 2), true),
      ('Strike rate', me.strikeRate, other.strikeRate, fmtNum(me.strikeRate, 2), fmtNum(other.strikeRate, 2), true),
      ('Economy', me.economy, other.economy, fmtNum(me.economy, 2), fmtNum(other.economy, 2), false),
      ('50s / 100s', me.fifties + me.hundreds * 2, other.fifties + other.hundreds * 2, '${me.fifties} / ${me.hundreds}', '${other.fifties} / ${other.hundreds}', true),
    ];
    Widget cell(String text, bool wins) => Expanded(
          flex: 3,
          child: Text(text, textAlign: TextAlign.center, style: context.tt.titleSmall?.copyWith(color: wins ? context.cs.primary : null)),
        );
    return [
      const SectionHeader('Compare with'),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final (i, p) in _peers.indexed)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(label: Text(p.name), selected: other == p, showCheckmark: false, onSelected: (_) => setState(() => _peer = i)),
            ),
        ]),
      ),
      const SizedBox(height: 12),
      AppCard(
        child: Column(children: [
          Row(children: [head(me), Text('VS', style: context.tt.labelMedium), head(other)]),
          const SizedBox(height: 12),
          for (final (label, a, b, at, bt, higher) in metrics) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(children: [
                cell(at, a != null && b != null && a != b && (a > b) == higher),
                Expanded(flex: 4, child: Text(label, textAlign: TextAlign.center, style: context.tt.bodySmall)),
                cell(bt, a != null && b != null && a != b && (b > a) == higher),
              ]),
            ),
          ],
        ]),
      ),
    ];
  }
}
