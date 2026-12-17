import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/bracket.dart';
import '../domain/discover.dart';
import '../domain/session.dart';
import '../domain/stats.dart';
import '../domain/tournament.dart';
import '../domain/tournament_logic.dart';
import '../state/app_controller.dart';
import 'lineup_screen.dart';
import 'match_card.dart';
import 'open_match.dart';
import 'profile_widgets.dart';
import 'public_team_screen.dart';
import 'stats_screen.dart';

const _liveRed = Color(0xFFFF5C6A);

String _teamName(Tournament t, String id) => t.teams.where((x) => x.id == id).firstOrNull?.name ?? '?';
bool _isLive(Fixture f, MatchSession? s) => s != null && !TournamentLogic.isDecided(f, s);

/// A tournament. With [publicTournament] it is the read-only page from Discover.
class TournamentScreen extends StatefulWidget {
  const TournamentScreen({
    super.key,
    this.tournamentId,
    this.publicTournament,
    this.publicOwnerUid = '',
    this.publicSessionOf,
    this.onOpenPublicMatch,
  });
  final String? tournamentId;
  final Tournament? publicTournament;
  final String publicOwnerUid;
  final SessionOf? publicSessionOf;
  final void Function(Fixture)? onOpenPublicMatch;

  @override
  State<TournamentScreen> createState() => _TournamentScreenState();
}

class _TournamentScreenState extends State<TournamentScreen> {
  int _board = 0;
  final Map<String, PublicTeam> _publicTeams = {};

  bool get _readOnly => widget.publicTournament != null;

  @override
  void initState() {
    super.initState();
    if (_readOnly) _loadTeams();
  }

  /// Logos and squads of a public tournament's teams, by id.
  Future<void> _loadTeams() async {
    final dir = context.read<AppController>().publicDir;
    for (final x in widget.publicTournament!.teams) {
      final found = await dir.getTeam(publicDocId(widget.publicOwnerUid, x.id));
      if (!mounted) return;
      if (found != null) setState(() => _publicTeams[x.id] = found);
    }
  }

  Widget _logo(AppController app, String id, String name, double size) => _readOnly
      ? Avatar64(name: name, data: _publicTeams[id]?.logoBase64, size: size)
      : TeamAvatar(name: name, logo: app.images.teamLogo(id), size: size);

  void _openTeam(Tournament t, TournamentTeam x) {
    if (_readOnly) {
      final team = _publicTeams[x.id] ??
          PublicTeam(docId: publicDocId(widget.publicOwnerUid, x.id), ownerUid: widget.publicOwnerUid, name: x.name, players: const [], publishedAt: 0);
      Navigator.push(context, MaterialPageRoute(builder: (_) => PublicTeamScreen(team: team)));
    } else {
      Navigator.push(context, MaterialPageRoute(builder: (_) => TournamentTeamScreen(tournamentId: t.id, teamId: x.id)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final t = widget.publicTournament ?? app.tournamentById(widget.tournamentId ?? '');
    if (t == null) return const Scaffold(body: SizedBox.shrink());
    final SessionOf sessionOf = widget.publicSessionOf ?? app.sessionOf;
    final played = t.fixtures.where((f) => TournamentLogic.isDecided(f, sessionOf(f))).length;
    final live = t.fixtures.where((f) => _isLive(f, sessionOf(f))).toList();
    final champ = TournamentLogic.champion(t, sessionOf);

    final appBar = AppBar(
      title: Text(t.name, style: context.tt.titleMedium),
      actions: [
        IconButton(icon: const Icon(Icons.ios_share_rounded), onPressed: () => Share.share(TournamentText.build(t, sessionOf))),
        if (!_readOnly)
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () async {
              if (await confirm(context, title: 'Delete this tournament?', message: 'The matches stay in your match list.', ok: 'Delete', danger: true)) {
                app.deleteTournament(t.id);
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
      ],
    );

    Widget championCard() => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AppCard(
            gradient: LinearGradient(colors: [context.hz.gold.withOpacity(0.22), context.cs.surfaceContainerLow]),
            borderColor: context.hz.gold.withOpacity(0.5),
            child: Row(children: [
              _logo(app, champ!, _teamName(t, champ), 48),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('CHAMPION', style: context.tt.labelSmall),
                  Text(_teamName(t, champ), style: context.tt.titleLarge),
                ]),
              ),
              Icon(Icons.emoji_events_rounded, color: context.hz.gold, size: 30),
            ]),
          ),
        );

    Widget teamGrid({required bool fixturesOnly}) {
      String caption(TournamentTeam x) {
        final mine = t.fixtures.where((f) => f.teamAId == x.id || f.teamBId == x.id);
        final group = t.hasGroups && t.groupOf(x.id) >= 0 ? '${Tournament.groupName(t.groupOf(x.id))} · ' : '';
        return fixturesOnly
            ? '$group${mine.length} fixtures'
            : '$group${mine.where((f) => TournamentLogic.isDecided(f, sessionOf(f))).length} / ${mine.length} played';
      }

      return StatelessGrid(children: [
        for (final x in t.teams)
          AppCard(
            onTap: () => _openTeam(t, x),
            child: Column(children: [
              _logo(app, x.id, x.name, 64),
              const SizedBox(height: 8),
              Text(x.name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: context.tt.titleSmall),
              Text(caption(x), style: context.tt.bodySmall),
            ]),
          ),
      ]);
    }

    Widget table([int? group]) => _PointsTable(
          t: t,
          group: group,
          sessionOf: sessionOf,
          logo: (id, name) => _logo(app, id, name, 24),
        );
    Widget pointsTable() => !t.hasGroups
        ? table()
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var g = 0; g < t.groups.length; g++) ...[SectionHeader(Tournament.groupName(g)), table(g)],
          ]);

    List<Widget> fixtureCards(List<Fixture> list, {bool plain = false}) => [
          for (final f in list)
            _FixtureCard(
              t: t,
              f: f,
              sessionOf: sessionOf,
              readOnly: _readOnly,
              logo: (id, name) => _logo(app, id, name, 46),
              onOpenPublic: widget.onOpenPublicMatch,
              plain: plain,
            ),
        ];

    final knockouts = _readOnly ? const <Fixture>[] : TournamentLogic.nextKnockouts(t, sessionOf);
    Widget? knockoutButton() => knockouts.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: PrimaryButton(
              label: switch (knockouts.first.stage) {
                Stage.finalMatch => 'Add the final',
                Stage.semi1 => 'Add semi-finals',
                _ => 'Add next round',
              },
              icon: Icons.account_tree_rounded,
              onPressed: () => app.addFixtures(t.id, knockouts),
            ),
          );

    final dates = [t.startDate, t.endDate].where((d) => d.isNotEmpty).join(' – ');
    final state = (t.fixtures.isNotEmpty && played == t.fixtures.length) ? 'COMPLETED' : (played > 0 || live.isNotEmpty ? 'IN PROGRESS' : 'UPCOMING');

    Widget details() => AppCard(
          child: Column(children: [
            InfoLine('Name', t.name),
            InfoLine('Format', t.format),
            if (t.hasGroups) InfoLine('Groups', '${t.groups.length}'),
            InfoLine('Venue', t.venue.isEmpty ? 'Not added' : t.venue),
            InfoLine('Starts', t.startDate.isEmpty ? 'Not added' : t.startDate),
            InfoLine('Ends', t.endDate.isEmpty ? 'Not added' : t.endDate),
            InfoLine('Overs', '${t.overs} per innings'),
            InfoLine('Balls per over', '${t.ballsPerOver}'),
            InfoLine('Extras', '${t.widePenaltyRuns} per wide · ${t.noBallPenaltyRuns} per no-ball'),
            InfoLine('Players per team', '${t.playersPerTeam}'),
            InfoLine('Free hit', t.freeHit ? 'Yes' : 'No'),
            InfoLine('Teams', '${t.teams.length}'),
            InfoLine('Fixtures', '${t.fixtures.length}'),
          ]),
        );

    if (_readOnly) {
      return TabbedPage(
        appBar: appBar,
        tabs: const ['Overview', 'Teams', 'Fixtures', 'Points table', 'Details'],
        header: [
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.emoji_events_rounded, size: 36, color: context.hz.gold),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.name, style: context.tt.headlineSmall),
                    Text(state, style: context.tt.labelMedium?.copyWith(color: context.cs.primary)),
                    Text('${t.format} · ${t.overs} overs · ${t.teams.length} teams', style: context.tt.bodySmall),
                  ]),
                ),
              ]),
              if (t.venue.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text('Venue: ${t.venue}', style: context.tt.bodyMedium)),
              if (dates.isNotEmpty) Text(dates, style: context.tt.bodySmall),
              const Note("You're viewing the organizer's public listing. Only the organizer can change it."),
            ]),
          ),
        ],
        builder: (context, tab, go) => switch (tab) {
          0 => [
              if (champ != null) championCard(),
              StatGrid([StatItem('Played', '$played'), StatItem('Fixtures', '${t.fixtures.length}'), StatItem('Teams', '${t.teams.length}')]),
              if (live.isNotEmpty) ...[const SectionHeader('Live matches'), ...fixtureCards(live, plain: true)],
              const SectionHeader('Participating teams'),
              teamGrid(fixturesOnly: true),
            ],
          1 => [SectionHeader('${t.teams.length} participating teams'), teamGrid(fixturesOnly: false)],
          2 => [
              const SizedBox(height: 8),
              if (t.fixtures.isEmpty) const EmptyState(icon: Icons.event_note_rounded, title: 'No fixtures published yet'),
              ...fixtureCards([...t.fixtures]..sort((a, b) => a.number.compareTo(b.number))),
            ],
          3 => [
              pointsTable(),
              if (t.fixtures.any((f) => f.matchId != null) && played == 0)
                const Note('Some match results may not be available publicly, so standings can be incomplete.'),
            ],
          _ => [details()],
        },
      );
    }

    return TabbedPage(
      appBar: appBar,
      tabs: const ['Home', 'Teams', 'Matches', 'Bracket', 'Stats', 'Leaderboards', 'Details'],
      header: [Text('${t.overs} overs · ${t.teams.length} teams · ${t.format}', style: context.tt.bodySmall)],
      builder: (context, tab, go) {
        switch (tab) {
          case 0:
            return [
              AppCard(
                child: Row(children: [
                  ProgressRing(
                    fraction: t.fixtures.isEmpty ? 0 : played / t.fixtures.length,
                    center: '${t.fixtures.isEmpty ? 0 : played * 100 ~/ t.fixtures.length}%',
                    caption: 'complete',
                    size: 96,
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('$played of ${t.fixtures.length} matches played', style: context.tt.titleMedium),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(child: Stat('Teams', '${t.teams.length}', big: true)),
                        Expanded(child: Stat('To play', '${t.fixtures.length - played}', big: true)),
                        Expanded(child: Stat('Live', '${live.length}', big: true)),
                      ]),
                    ]),
                  ),
                ]),
              ),
              if (live.isNotEmpty) ...[const SectionHeader('Live now'), ...fixtureCards(live, plain: true)],
              const SizedBox(height: 12),
              if (champ != null) championCard(),
              Row(children: [
                Expanded(
                  child: GhostButton(
                    label: 'Edit table',
                    icon: Icons.edit_outlined,
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TableEditScreen(tournamentId: t.id))),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: GhostButton(label: 'Detailed stats', icon: Icons.bar_chart_rounded, onPressed: () => go(5))),
              ]),
              const SectionHeader('Points table'),
              pointsTable(),
            ];
          case 1:
            return [SectionHeader('${t.teams.length} participating teams'), teamGrid(fixturesOnly: false)];
          case 2:
            return [
              const SizedBox(height: 4),
              StatGrid(columns: 2, [StatItem('Played', '$played'), StatItem('Remaining', '${t.fixtures.length - played}')]),
              const SizedBox(height: 12),
              if (knockouts.isNotEmpty) knockoutButton()!,
              SectionHeader('Fixtures', action: '+ Add fixture', onAction: () => editFixture(context, t)),
              if (t.fixtures.isEmpty) const EmptyState(icon: Icons.event_note_rounded, title: 'No fixtures yet', message: 'Add scheduled fixtures for this tournament.'),
              ...fixtureCards(t.fixtures),
            ];
          case 3:
            final view = BracketBuilder.build(t, sessionOf);
            return [
              const SizedBox(height: 4),
              if (champ != null) championCard(),
              if (view.leagueRemaining > 0)
                Note('${view.leagueRemaining} league ${view.leagueRemaining == 1 ? 'match' : 'matches'} still to be decided. The line-up is projected from the current table and can change.'),
              const SizedBox(height: 10),
              if (knockouts.isNotEmpty) knockoutButton()!,
              for (final round in view.rounds) ...[
                SectionHeader(round.title),
                for (final m in round.matches) _BracketCard(t: t, m: m, sessionOf: sessionOf, logo: (id, name) => _logo(app, id, name, 30)),
              ],
            ];
          case 4:
            return [
              const SizedBox(height: 4),
              StatGrid([StatItem('Played', '$played'), StatItem('Teams', '${t.teams.length}'), StatItem('Fixtures', '${t.fixtures.length}')]),
              const SectionHeader('Points table'),
              pointsTable(),
            ];
          case 5:
            return _leaderboards(app, t);
          default:
            return [const SizedBox(height: 4), details()];
        }
      },
    );
  }

  List<Widget> _leaderboards(AppController app, Tournament t) {
    final players = app.tournamentStats(t);
    const labels = ['Batting', 'Bowling', 'Fielding', 'MVP', 'Hall of Fame'];
    final rows = <(String, PlayerStats, String, String)>[];
    if (_board == 4) {
      for (final h in HallOfFame.build(players)) {
        final p = players.where((x) => x.key == h.playerKey).firstOrNull;
        if (p != null) rows.add(('★', p, h.value, h.title));
      }
    } else {
      final list = [Leaderboards.batting, Leaderboards.bowling, Leaderboards.fielding, Leaderboards.mvp][_board](players);
      for (final (i, p) in list.take(50).indexed) {
        final (value, detail) = switch (_board) {
          0 => ('${p.runs} runs', '${p.innings} inns, HS ${p.highScoreText}, avg ${Fmt.sig3(p.battingAverage)}, SR ${Fmt.sig3(p.strikeRate)}'),
          1 => ('${p.wickets} wkts', '${p.oversText} ov, ${p.maidens} maidens, econ ${Fmt.opt(p.economy)}, best ${p.bestBowlingText}'),
          2 => ('${p.fielding}', '${p.catches} catches, ${p.stumpings} stumpings, ${p.runOuts} run-outs'),
          _ => ('${p.mvpPoints} pts', '${p.matches} matches, ${p.runs} runs, ${p.wickets} wkts, ${p.fielding} fielding'),
        };
        rows.add(('${i + 1}', p, value, detail));
      }
    }
    return [
      SizedBox(
        height: 48,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final (i, l) in labels.indexed)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(label: Text(l), selected: _board == i, showCheckmark: false, onSelected: (_) => setState(() => _board = i)),
            ),
        ]),
      ),
      if (rows.isEmpty) const EmptyState(icon: Icons.bar_chart_rounded, title: 'No stats yet', message: 'Complete tournament matches to fill these leaderboards.'),
      for (final (rank, p, value, detail) in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PlayerStatsScreen(player: p))),
            child: Row(children: [
              SizedBox(width: 26, child: Text(rank, style: context.tt.titleSmall)),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(p.name, style: context.tt.titleSmall), Text(detail, style: context.tt.bodySmall)])),
              const SizedBox(width: 8),
              Text(value, style: context.tt.titleMedium?.copyWith(color: context.cs.primary)),
            ]),
          ),
        ),
      if (_board == 3 && rows.isNotEmpty)
        const Note('Points: 1 per run, +1 per four, +2 per six, 25 per wicket, 10 per maiden, 10 per catch, stumping or run-out.'),
    ];
  }
}

/// Two-column grid whose cells size themselves.
class StatelessGrid extends StatelessWidget {
  const StatelessGrid({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => Wrap(spacing: 10, runSpacing: 10, children: [for (final c in children) SizedBox(width: (box.maxWidth - 10) / 2, child: c)]),
      );
}

typedef _Logo = Widget Function(String id, String name);

class _PointsTable extends StatelessWidget {
  const _PointsTable({required this.t, required this.sessionOf, required this.logo, this.group});
  final Tournament t;
  final int? group;
  final SessionOf sessionOf;
  final _Logo logo;
  @override
  Widget build(BuildContext context) {
    final rows = group == null ? TournamentLogic.standings(t, sessionOf) : TournamentLogic.groupStandings(t, sessionOf, group!);
    final tt = context.tt;
    Widget c(String s, {double w = 22, TextStyle? style}) => SizedBox(width: w, child: Text(s, textAlign: TextAlign.center, maxLines: 1, style: style ?? tt.bodySmall));
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const SizedBox(width: 18),
          Expanded(child: Text('TEAM', style: tt.labelSmall)),
          for (final h in ['P', 'W', 'L', 'T']) c(h, style: tt.labelSmall),
          c('NRR', w: 50, style: tt.labelSmall),
          c('PTS', w: 32, style: tt.labelSmall),
        ]),
        const Divider(height: 16),
        for (final (i, s) in rows.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              SizedBox(width: 18, child: Text('${i + 1}', style: tt.labelMedium?.copyWith(color: i == 0 ? context.cs.primary : null))),
              Expanded(
                child: Row(children: [
                  logo(s.teamId, _teamName(t, s.teamId)),
                  const SizedBox(width: 6),
                  Expanded(child: Text(_teamName(t, s.teamId), maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.titleSmall?.copyWith(fontSize: 13))),
                ]),
              ),
              c('${s.played}'),
              c('${s.won}'),
              c('${s.lost}'),
              c('${s.tied}'),
              c('${s.netRunRate >= 0 ? '+' : ''}${s.netRunRate.toStringAsFixed(3)}', w: 50),
              c('${s.points}', w: 32, style: tt.titleSmall?.copyWith(color: context.cs.primary)),
            ]),
          ),
        const Divider(height: 16),
        Text('P played · W won · L lost · T tied · NRR net run rate · PTS points', style: tt.labelSmall),
      ]),
    );
  }
}

String _footer(Tournament t, Fixture f, MatchSession? s, SessionOf sessionOf, bool readOnly) {
  if (f.noResult) return 'No result';
  if (s == null) return (readOnly && f.matchId != null) ? 'Score not available in this public listing' : '';
  if (TournamentLogic.isDecided(f, s)) return s.resultText() ?? 'Match completed';
  final target = s.currentState.setup.target;
  if (s.status != MatchStatus.inningsBreak && target != null) {
    final need = target - s.currentState.totalRuns;
    final left = s.currentState.rules.maxBallsPerInnings - s.currentState.legalBalls;
    return 'Need ${need < 0 ? 0 : need} from ${left < 0 ? 0 : left} balls';
  }
  return 'Match in progress';
}

class _FixtureCard extends StatelessWidget {
  const _FixtureCard({required this.t, required this.f, required this.sessionOf, required this.readOnly, required this.logo, this.onOpenPublic, this.plain = false});
  final Tournament t;
  final Fixture f;
  final SessionOf sessionOf;
  final bool readOnly;
  final _Logo logo;
  final void Function(Fixture)? onOpenPublic;

  /// A live-match card without edit buttons (the "Live matches" strip at the top).
  final bool plain;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppController>();
    final s = sessionOf(f);
    final decided = TournamentLogic.isDecided(f, s);
    final live = _isLive(f, s);
    final winner = TournamentLogic.fixtureWinnerIn(t, f, sessionOf);
    final autoFinal = f.noResult && f.stage == Stage.finalMatch && f.winnerOverride == null;
    final nameA = _teamName(t, f.teamAId), nameB = _teamName(t, f.teamBId);
    final stateText = f.noResult ? 'No result' : (s == null ? 'Not started' : (decided ? 'Completed' : 'In progress'));
    final status = f.noResult ? MatchCardStatus.completed : (s == null ? MatchCardStatus.upcoming : (decided ? MatchCardStatus.completed : MatchCardStatus.live));
    final group = f.stage == Stage.league && t.hasGroups ? t.groupOf(f.teamAId) : -1;
    final stage = f.stage != Stage.league ? ' · ${f.stage}' : (group >= 0 ? ' · ${Tournament.groupName(group)}' : '');
    final label = 'Match ${f.number}$stage · $stateText';
    final venue = f.venue.trim();

    String? resultText;
    var showLiveProgress = false;
    if (plain) {
      resultText = s == null ? null : _footer(t, f, s, sessionOf, readOnly);
      showLiveProgress = true;
    } else if (readOnly) {
      final head = decided && winner != null
          ? '${_teamName(t, winner)} won'
          : (f.matchId != null && s == null ? 'Score not available in this public listing' : null);
      resultText = head != null ? [head, venue].where((x) => x.isNotEmpty).join('\n') : (venue.isEmpty ? null : venue);
    }

    final VoidCallback? onClick = readOnly
        ? ((f.matchId != null && onOpenPublic != null) ? () => onOpenPublic!(f) : null)
        : ((s != null || !f.noResult) ? () => _play(context, app) : null);

    Widget? footer;
    if (!readOnly && !plain) {
      footer = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (venue.isNotEmpty) Text('Venue: $venue', style: context.tt.bodySmall),
        Row(children: [
          IconButton(tooltip: 'Edit date, time and venue', icon: const Icon(Icons.edit_calendar_outlined), onPressed: () => editFixture(context, t, f)),
          TextButton(
            onPressed: () async {
              if (f.noResult) {
                app.setNoResult(t.id, f.number, false);
              } else if (await confirm(context, title: 'Mark as no result?', message: 'Both teams get 1 point and the match does not count towards net run rate.', ok: 'Mark')) {
                app.setNoResult(t.id, f.number, true);
              }
            },
            child: Text(f.noResult ? 'Undo no result' : 'No result'),
          ),
          const Spacer(),
          FilledButton(
            onPressed: (f.noResult && s == null) ? null : () => _play(context, app),
            child: Text(s == null ? 'Start' : (decided ? 'Scorecard' : 'Continue')),
          ),
        ]),
        if (f.stage != Stage.league && decided) ...[
          if (autoFinal && winner != null) Text('Winner is the table topper. Tap a team to change it.', style: context.tt.bodySmall),
          if (winner == null || f.winnerOverride != null || autoFinal) ...[
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 6, children: [
              for (final id in [f.teamAId, f.teamBId])
                ChoiceChip(
                  label: Text('Winner: ${_teamName(t, id)}'),
                  selected: winner == id,
                  showCheckmark: false,
                  onSelected: (_) => app.setWinnerOverride(t.id, f.number, f.winnerOverride == id ? null : id),
                ),
            ]),
          ],
        ],
      ]);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MatchCardView(
      status: status,
      statusLabel: label,
      teamA: nameA,
      teamB: nameB,
      logoA: logo(f.teamAId, nameA),
      logoB: logo(f.teamBId, nameB),
      dateText: f.scheduledDate.isEmpty ? null : f.scheduledDate,
      timeText: f.scheduledTime.isEmpty ? null : f.scheduledTime,
      formatText: matchFormatLabel(t.overs),
      subtitleA: fixtureScore(s, nameA),
      subtitleB: fixtureScore(s, nameB),
      firstBattingTeamName: s?.setup.firstBattingTeam.name,
      winnerA: winner != null && winner == f.teamAId,
      winnerB: winner != null && winner == f.teamBId,
      resultText: resultText,
      showLiveProgressText: showLiveProgress,
      compact: true,
      hasResumeScoring: !readOnly && !plain,
      onClick: onClick,
      washActive: readOnly ? true : null,
      footer: footer,
      showFooter: footer != null,
    ));
  }

  void _play(BuildContext context, AppController app) => playFixture(context, app, t, f);
}

/// Opens a fixture's match, or asks who bats first and starts it.
void playFixture(BuildContext context, AppController app, Tournament t, Fixture f) {
  final id = f.matchId;
  if (id != null) {
    final m = app.savedMatches.where((x) => x.id == id).firstOrNull;
    if (m != null) {
      openMatch(context, m);
    } else {
      showToast(context, "That match isn't on this phone. Sync to get it.");
    }
    return;
  }
  showModalBottomSheet<void>(
    context: context,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Who bats first?', style: c.tt.titleLarge),
          const SizedBox(height: 14),
          for (final (label, bFirst) in [(_teamName(t, f.teamAId), false), (_teamName(t, f.teamBId), true)])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PrimaryButton(
                label: label,
                onPressed: () {
                  Navigator.pop(c);
                  final err = app.startFixture(t.id, f.number, teamBBatsFirst: bFirst);
                  if (err != null) {
                    showToast(context, err);
                    return;
                  }
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const LineupScreen(secondInnings: false)));
                },
              ),
            ),
        ]),
      ),
    ),
  );
}

/// Add a scheduled fixture, or edit one's date, time and venue.
Future<void> editFixture(BuildContext context, Tournament t, [Fixture? f]) async {
  final app = context.read<AppController>();
  var a = f?.teamAId ?? t.teams.first.id;
  var b = f?.teamBId ?? t.teams[1].id;
  var date = f?.scheduledDate ?? '';
  var time = f?.scheduledTime ?? '';
  final venue = TextEditingController(text: f?.venue ?? '');
  String? error;
  await showDialog<void>(
    context: context,
    builder: (c) => StatefulBuilder(builder: (c, set) {
      Widget pick(String label, String value, String? exclude, ValueChanged<String> on) => DropdownButtonFormField<String>(
            key: ValueKey('$label-$value-$exclude'),
            value: value == exclude ? null : value,
            isExpanded: true,
            decoration: InputDecoration(labelText: label),
            items: [for (final x in t.teams.where((x) => x.id != exclude)) DropdownMenuItem(value: x.id, child: Text(x.name, overflow: TextOverflow.ellipsis))],
            onChanged: (v) => set(() => on(v!)),
          );
      return AlertDialog(
        title: Text(f == null ? 'Add fixture' : 'Edit fixture'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (f == null || f.matchId == null) ...[
              pick('Team A', a, null, (v) => a = v),
              const SizedBox(height: 10),
              pick('Team B', b, a, (v) => b = v),
            ] else
              Text('${_teamName(t, f.teamAId)} v ${_teamName(t, f.teamBId)}', style: c.tt.titleSmall),
            const SizedBox(height: 10),
            PickerField(
              label: 'Date',
              value: date,
              onTap: () async {
                final now = DateTime.now();
                final d = await showDatePicker(context: c, initialDate: DateTime.tryParse(date) ?? now, firstDate: DateTime(2000), lastDate: DateTime(2100));
                if (d != null) set(() => date = DateFormat('yyyy-MM-dd').format(d));
              },
              onClear: () => set(() => date = ''),
            ),
            const SizedBox(height: 10),
            PickerField(
              label: 'Start time',
              value: time,
              onTap: () async {
                final v = await showTimePicker(context: c, initialTime: TimeOfDay.now());
                if (v != null) set(() => time = '${v.hour.toString().padLeft(2, '0')}:${v.minute.toString().padLeft(2, '0')}');
              },
              onClear: () => set(() => time = ''),
            ),
            const SizedBox(height: 10),
            TextField(controller: venue, decoration: const InputDecoration(labelText: 'Venue')),
            if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: TextStyle(color: c.cs.error))),
          ]),
        ),
        actions: [
          if (f != null)
            TextButton(
              onPressed: () {
                if (f.matchId != null) {
                  set(() => error = 'This fixture is linked to a match and cannot be deleted.');
                  return;
                }
                app.removeFixture(t.id, f.number);
                Navigator.pop(c);
              },
              child: Text('Delete', style: TextStyle(color: c.cs.error)),
            ),
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              final err = app.saveFixture(t.id, number: f?.number, teamAId: a, teamBId: a == b ? '' : b, date: date, time: time, venue: venue.text);
              if (err == null) {
                Navigator.pop(c);
              } else {
                set(() => error = err);
              }
            },
            child: const Text('Save'),
          ),
        ],
      );
    }),
  );
}

/// A tap-to-pick value styled like a text field.
class PickerField extends StatelessWidget {
  const PickerField({super.key, required this.label, required this.value, required this.onTap, required this.onClear});
  final String label, value;
  final VoidCallback onTap, onClear;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: InputDecorator(
          isEmpty: value.isEmpty,
          decoration: InputDecoration(labelText: label, suffixIcon: value.isEmpty ? null : IconButton(icon: const Icon(Icons.close_rounded), onPressed: onClear)),
          child: Text(value),
        ),
      );
}

class _BracketCard extends StatelessWidget {
  const _BracketCard({required this.t, required this.m, required this.sessionOf, required this.logo});
  final Tournament t;
  final BracketMatch m;
  final SessionOf sessionOf;
  final _Logo logo;
  @override
  Widget build(BuildContext context) {
    final app = context.read<AppController>();
    Widget slot(BracketSlot s) {
      final dim = s.teamId == null || (m.decided && !s.isWinner);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          s.teamId == null ? CircleAvatar(radius: 15, backgroundColor: context.cs.outlineVariant) : logo(s.teamId!, s.teamName ?? ''),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.teamName ?? s.label, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: context.tt.titleSmall?.copyWith(color: dim ? context.cs.onSurfaceVariant : null)),
              if (s.teamId != null && s.label.isNotEmpty) Text('${s.label} in the table', style: context.tt.labelSmall),
            ]),
          ),
          if (s.score != null) Text(s.score!, style: context.tt.bodyMedium),
          if (s.isWinner) Padding(padding: const EdgeInsets.only(left: 8), child: Text('WON', style: context.tt.labelSmall?.copyWith(color: context.cs.primary))),
        ]),
      );
    }

    final f = t.fixtures.where((x) => x.number == m.fixtureNumber).firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(m.title, style: context.tt.titleSmall)),
            Pill(m.projected ? 'PROJECTED' : (m.decided ? 'COMPLETED' : 'SCHEDULED'), color: m.projected ? context.cs.onSurfaceVariant : null),
          ]),
          slot(m.a),
          const Divider(height: 1),
          slot(m.b),
          if (f != null) Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => playFixture(context, app, t, f), child: const Text('Open match'))),
        ]),
      ),
    );
  }
}

/// One team inside your tournament: record and fixtures.
class TournamentTeamScreen extends StatelessWidget {
  const TournamentTeamScreen({super.key, required this.tournamentId, required this.teamId});
  final String tournamentId, teamId;
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final t = app.tournamentById(tournamentId);
    if (t == null) return const Scaffold(body: SizedBox.shrink());
    final name = _teamName(t, teamId);
    final group = t.hasGroups ? t.groupOf(teamId) : -1;
    final table = group >= 0 ? TournamentLogic.groupStandings(t, app.sessionOf, group) : TournamentLogic.standings(t, app.sessionOf);
    final st = table.where((s) => s.teamId == teamId).firstOrNull;
    final fixtures = t.fixtures.where((f) => f.teamAId == teamId || f.teamBId == teamId).toList();
    final squad = app.teams.where((x) => x.id == teamId).firstOrNull;
    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 40), children: [
        AppCard(
          child: Row(children: [
            TeamAvatar(name: name, logo: app.images.teamLogo(teamId), size: 68),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: context.tt.headlineSmall),
                Text('${fixtures.length} fixtures in ${t.name}', style: context.tt.bodySmall),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        StatGrid([
          StatItem('Played', '${st?.played ?? 0}'),
          StatItem('Won', '${st?.won ?? 0}'),
          StatItem('Points', '${st?.points ?? 0}'),
          StatItem('Runs for', '${st?.runsFor ?? 0}'),
          StatItem('Runs against', '${st?.runsAgainst ?? 0}'),
          StatItem('NRR', (st?.netRunRate ?? 0).toStringAsFixed(3)),
        ]),
        const SectionHeader('Tournament record'),
        AppCard(
          child: Column(children: [
            InfoLine('Position', '${table.indexWhere((s) => s.teamId == teamId) + 1} of ${table.length}${group >= 0 ? ' in ${Tournament.groupName(group)}' : ''}'),
            InfoLine('Lost', '${st?.lost ?? 0}'),
            InfoLine('Tied', '${st?.tied ?? 0}'),
            InfoLine('No results', '${st?.noResults ?? 0}'),
          ]),
        ),
        if (squad != null) ...[
          const SectionHeader('Squad'),
          AppCard(child: Wrap(spacing: 8, runSpacing: 8, children: [for (final p in squad.players) Chip(label: Text(p))])),
        ],
        const SectionHeader('Fixtures'),
        for (final f in fixtures)
          _FixtureCard(t: t, f: f, sessionOf: app.sessionOf, readOnly: false, logo: (id, n) => TeamAvatar(name: n, logo: app.images.teamLogo(id), size: 46)),
      ]),
    );
  }
}

/// Manual corrections to points and net run rate.
class TableEditScreen extends StatefulWidget {
  const TableEditScreen({super.key, required this.tournamentId});
  final String tournamentId;
  @override
  State<TableEditScreen> createState() => _TableEditScreenState();
}

class _TableEditScreenState extends State<TableEditScreen> {
  late final Tournament? _t = context.read<AppController>().tournamentById(widget.tournamentId);
  late final Map<String, (TextEditingController, TextEditingController)> _fields = {
    for (final x in _t?.teams ?? const <TournamentTeam>[])
      x.id: (
        TextEditingController(text: '${_t!.adjustments[x.id]?.points ?? 0}'),
        TextEditingController(text: _t!.adjustments[x.id]?.netRunRate?.toString() ?? ''),
      ),
  };

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppController>();
    final t = _t;
    if (t == null) return const Scaffold(body: SizedBox.shrink());
    return Scaffold(
      appBar: AppBar(title: const Text('Edit points table')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 40), children: [
        const Note('The points adjustment is added to the automatic points (use a minus sign to deduct). Leave net run rate blank to keep the automatic value.'),
        const SizedBox(height: 12),
        for (final x in t.teams)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: AppCard(
              child: Column(children: [
                Row(children: [TeamAvatar(name: x.name, logo: app.images.teamLogo(x.id), size: 34), const SizedBox(width: 10), Expanded(child: Text(x.name, style: context.tt.titleMedium))]),
                const SizedBox(height: 12),
                TextField(controller: _fields[x.id]!.$1, keyboardType: const TextInputType.numberWithOptions(signed: true), decoration: const InputDecoration(labelText: 'Points adjustment, like 2 or -1')),
                const SizedBox(height: 10),
                TextField(controller: _fields[x.id]!.$2, keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true), decoration: const InputDecoration(labelText: 'Net run rate (blank = automatic)')),
              ]),
            ),
          ),
        PrimaryButton(
          label: 'Save table',
          onPressed: () {
            for (final x in t.teams) {
              app.setAdjustment(t.id, x.id, int.tryParse(_fields[x.id]!.$1.text.trim()) ?? 0, double.tryParse(_fields[x.id]!.$2.text.trim()));
            }
            Navigator.pop(context);
          },
        ),
      ]),
    );
  }
}
