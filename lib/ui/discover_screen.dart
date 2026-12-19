import '../core/friendly_error.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/discover.dart';
import '../domain/scorecard_text.dart';
import '../domain/session.dart';
import '../domain/tournament.dart';
import '../domain/tournament_logic.dart';
import '../state/app_controller.dart';
import 'profile_widgets.dart';
import 'public_player_screen.dart';
import 'public_team_screen.dart';
import 'match_card.dart';
import 'match_tabs.dart';
import 'tournament_screen.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});
  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _q = TextEditingController();
  Timer? _debounce;
  int _tab = 0; // 0 live, 1 matches, 2 teams, 3 tournaments
  PageController _pages = PageController();
  Future<List<PublicMatch>>? _matchesFuture;
  Future<List<PublicTeam>>? _teamsFuture;
  String _query = '';
  bool _searching = false;
  String? _searchError;
  List<PublicMatch> _foundMatches = const [];
  List<PublicTeam> _foundTeams = const [];
  List<(PublicTeam, String, String)> _foundPlayers = const [];

  @override
  void initState() {
    super.initState();
    _q.addListener(_onQueryChanged);
  }

  void _onQueryChanged() {
    final value = _q.text.trim();
    setState(() {
      _query = value;
      _searching = value.isNotEmpty;
      _searchError = null;
    });
    _debounce?.cancel();
    if (value.isEmpty) {
      // Coming back from search: reopen the pager on the tab that was selected.
      if (!_pages.hasClients) {
        _pages.dispose();
        _pages = PageController(initialPage: _tab);
      }
      setState(() {
        _searching = false;
        _searchError = null;
        _foundMatches = const [];
        _foundTeams = const [];
        _foundPlayers = const [];
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () => _search(value));
  }

  Future<void> _search(String query) async {
    final dir = context.read<AppController>().publicDir;
    if (!dir.available || query.trim().isEmpty) return;
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final teamsFuture = dir.searchTeams(query);
      final allTeamsFuture = dir.searchTeams('');
      final matchesFuture = dir.searchMatches(query);
      final teams = await teamsFuture;
      final allTeams = await allTeamsFuture;
      final matches = await matchesFuture;
      final q = query.trim().toLowerCase();
      final sourceTeams = <PublicTeam>{...teams, ...allTeams};
      final players = <(PublicTeam, String, String)>[];
      for (final team in sourceTeams) {
        for (var i = 0; i < team.players.length; i++) {
          final name = team.players[i];
          final code = i < team.playerCodes.length ? team.playerCodes[i] : '';
          final nameMatches = SearchText.matchesAllWords(name, query);
          final codeMatches = code.isNotEmpty && code.toLowerCase().contains(q);
          if (nameMatches || codeMatches) players.add((team, name, code));
        }
      }
      final seenPlayers = <String>{};
      final uniquePlayers = players.where((p) => seenPlayers.add('${p.$1.docId}|${p.$2.toLowerCase()}')).toList();
      if (!mounted || _q.text.trim() != query.trim()) return;
      setState(() {
        _foundTeams = teams;
        _foundMatches = matches;
        _foundPlayers = uniquePlayers;
        _searching = false;
      });
    } catch (e) {
      if (!mounted || _q.text.trim() != query.trim()) return;
      setState(() {
        _searching = false;
        _searchError = friendlyError(e);
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.removeListener(_onQueryChanged);
    _q.dispose();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final dir = app.publicDir;
    if (!dir.available) {
      return const EmptyState(icon: Icons.cloud_off_rounded, title: 'Online features unavailable', message: 'Firebase is not set up on this build.');
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 4), child: Text('Discover', style: context.tt.headlineMedium)),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
        child: TextField(
          controller: _q,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Search teams, players, matches or ID',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(icon: const Icon(Icons.close_rounded), onPressed: _q.clear),
          ),
        ),
      ),
      if (_query.isEmpty) ...[
        SizedBox(
          height: 52,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(20, 8, 20, 8), children: [
            for (final (i, l) in ['Live now', 'Matches', 'Teams', 'Tournaments'].indexed)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(l),
                  selected: _tab == i,
                  showCheckmark: false,
                  onSelected: (_) {
                    if (_pages.hasClients) {
                      _pages.animateToPage(i, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
                    } else {
                      setState(() => _tab = i);
                    }
                  },
                ),
              ),
          ]),
        ),
        // Swipe sideways to move between Live now, Matches, Teams and Tournaments.
        Expanded(
          child: PageView(
            controller: _pages,
            onPageChanged: (i) => setState(() {
              _tab = i;
              if (i == 1) _matchesFuture = null; // look again each time the tab is opened
              if (i == 2) _teamsFuture = null;
            }),
            children: [
              _LiveList(dir: dir),
              _FutureList<PublicMatch>(future: _matchesFuture ??= dir.searchMatches(''), empty: 'No public matches found.', builder: (m) => _MatchTile(m: m)),
              _FutureList<PublicTeam>(future: _teamsFuture ??= dir.searchTeams(''), empty: 'No public teams found.', builder: (t) => _TeamTile(t: t)),
              _TournamentList(dir: dir),
            ],
          ),
        ),
      ] else
        Expanded(child: _SearchResults(
          query: _query,
          searching: _searching,
          error: _searchError,
          matches: _foundMatches,
          teams: _foundTeams,
          players: _foundPlayers,
          tournaments: app.tournaments.where((t) => t.name.toLowerCase().contains(_query.toLowerCase()) || t.teams.any((team) => team.name.toLowerCase().contains(_query.toLowerCase()))).toList(),
        )),
    ]);
  }
}

class _SearchResults extends StatelessWidget {
  const _SearchResults({required this.query, required this.searching, required this.error, required this.matches, required this.teams, required this.players, required this.tournaments});
  final String query;
  final bool searching;
  final String? error;
  final List<PublicMatch> matches;
  final List<PublicTeam> teams;
  final List<(PublicTeam, String, String)> players;
  final List<Tournament> tournaments;

  @override
  Widget build(BuildContext context) {
    final hasResults = matches.isNotEmpty || teams.isNotEmpty || players.isNotEmpty || tournaments.isNotEmpty;
    if (searching && !hasResults) return const Center(child: CircularProgressIndicator());
    if (error != null && !hasResults) return EmptyState(icon: Icons.error_outline_rounded, title: 'Could not search', message: error!);
    if (!searching && !hasResults) return const EmptyState(icon: Icons.search_off_rounded, title: 'Nothing found', message: 'Try another player name, player ID, team or match.');
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
      children: [
        Text('Results for “$query”', style: context.tt.titleMedium),
        if (searching) const LinearProgressIndicator(),
        if (players.isNotEmpty) ...[
          const SectionHeader('Players'),
          ...players.take(8).map((p) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PublicPlayerScreen(team: p.$1, player: p.$2))),
              child: Row(children: [
                Avatar64(name: p.$2, data: p.$1.photoOf(p.$2), size: 48),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.$2, style: context.tt.titleMedium),
                  Text(p.$1.name, style: context.tt.bodySmall),
                  if (p.$3.isNotEmpty) Text('ID: ${p.$3}', style: context.tt.labelSmall?.copyWith(color: context.cs.primary)),
                ])),
                Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
              ]),
            ),
          )),
        ],
        if (teams.isNotEmpty) ...[
          const SectionHeader('Teams'),
          ...teams.map((t) => Padding(padding: const EdgeInsets.only(bottom: 10), child: _TeamTile(t: t))),
        ],
        if (matches.isNotEmpty) ...[
          const SectionHeader('Matches'),
          ...matches.map((m) => Padding(padding: const EdgeInsets.only(bottom: 10), child: _MatchTile(m: m))),
        ],
        if (tournaments.isNotEmpty) ...[
          const SectionHeader('Your tournaments'),
          ...tournaments.map((t) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TournamentScreen(tournamentId: t.id))),
              child: Row(children: [
                Icon(Icons.emoji_events_rounded, color: context.hz.gold),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.name, style: context.tt.titleMedium),
                  Text('${t.teams.length} teams · ${t.overs} overs', style: context.tt.bodySmall),
                ])),
                Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
              ]),
            ),
          )),
        ],
      ],
    );
  }
}

class _FutureList<T> extends StatelessWidget {
  const _FutureList({required this.future, required this.builder, required this.empty});
  final Future<List<T>>? future;
  final Widget Function(T) builder;
  final String empty;
  @override
  Widget build(BuildContext context) {
    if (future == null) return const EmptyState(icon: Icons.search_rounded, title: 'Search the public directory');
    return FutureBuilder<List<T>>(
      future: future,
      builder: (c, snap) {
        if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snap.hasError) return EmptyState(icon: Icons.error_outline_rounded, title: 'Could not search', message: friendlyError(snap.error!));
        final l = snap.data ?? [];
        if (l.isEmpty) return EmptyState(icon: Icons.search_off_rounded, title: empty);
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 120),
          itemCount: l.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) => builder(l[i]),
        );
      },
    );
  }
}

class _LiveList extends StatefulWidget {
  const _LiveList({required this.dir});
  final dynamic dir;
  @override
  State<_LiveList> createState() => _LiveListState();
}

class _LiveListState extends State<_LiveList> {
  late final Stream<List<PublicMatch>> _stream = widget.dir.observeLive() as Stream<List<PublicMatch>>;

  // The live listener alone can miss matches, so the same recent matches the Matches tab
  // shows are fetched too (and refreshed) and merged in.
  List<PublicMatch> _recent = const [];
  Timer? _poll;

  Future<void> _fetchRecent() async {
    try {
      final l = await widget.dir.searchMatches('') as List<PublicMatch>;
      if (mounted) setState(() => _recent = l);
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    _fetchRecent();
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => _fetchRecent());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<PublicMatch>>(
      stream: _stream,
      builder: (c, snap) {
        final now = DateTime.now().millisecondsSinceEpoch;
        if (snap.hasError && _recent.isEmpty) {
          return EmptyState(
            icon: Icons.error_outline_rounded,
            title: 'Could not load live matches',
            message: friendlyError(snap.error!),
          );
        }
        if (!snap.hasData && _recent.isEmpty) return const Center(child: CircularProgressIndicator());
        final byId = <String, PublicMatch>{for (final m in _recent) m.docId: m};
        for (final m in snap.data ?? const <PublicMatch>[]) {
          byId[m.docId] = m; // the live listener's copy is the newest
        }
        final l = byId.values.where((m) => m.isLiveNow(now)).toList()..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
        if (l.isEmpty) return const EmptyState(icon: Icons.sensors_off_rounded, title: 'No live matches right now', message: 'Matches appear here while someone is scoring.');
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 120),
          itemCount: l.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) => _MatchTile(m: l[i]),
        );
      },
    );
  }
}

class _MatchTile extends StatelessWidget {
  const _MatchTile({required this.m});
  final PublicMatch m;
  @override
  Widget build(BuildContext context) => PublicMatchCard(match: m, live: m.isLiveNow(DateTime.now().millisecondsSinceEpoch));
}

class _TeamTile extends StatelessWidget {
  const _TeamTile({required this.t});
  final PublicTeam t;
  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PublicTeamScreen(team: t))),
      child: Row(children: [
        Avatar64(name: t.name, data: t.logoBase64, size: 48),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t.name, style: context.tt.titleMedium),
          Text('${t.players.length} players${t.code.isEmpty ? '' : ' · ID ${t.code}'}', style: context.tt.bodySmall),
        ])),
        Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
      ]),
    );
  }
}

class _TournamentList extends StatelessWidget {
  const _TournamentList({required this.dir});
  final dynamic dir;
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<(String, Tournament)>>(
      stream: dir.observePublicTournaments() as Stream<List<(String, Tournament)>>,
      builder: (c, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final l = snap.data!;
        if (l.isEmpty) return const EmptyState(icon: Icons.emoji_events_outlined, title: 'No public tournaments yet');
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 120),
          itemCount: l.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) {
            final t = l[i].$2;
            return GlassCard(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PublicTournamentScreen(tournament: t, ownerUid: l[i].$1))),
              child: Row(children: [
                Icon(Icons.emoji_events_rounded, color: context.hz.gold),
                const SizedBox(width: 14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.name, style: context.tt.titleMedium),
                  Text('${t.teams.length} teams · ${t.overs} overs', style: context.tt.bodySmall),
                ])),
              ]),
            );
          },
        );
      },
    );
  }
}

/// Follows one public match live, with the same tabs as the original app:
/// Summary, Scorecard, Stats, Balls, Head-to-Head and Match Details.
class PublicMatchScreen extends StatelessWidget {
  const PublicMatchScreen({super.key, required this.docId});
  final String docId;
  @override
  Widget build(BuildContext context) {
    final dir = context.read<AppController>().publicDir;
    return StreamBuilder<PublicMatch?>(
      stream: dir.observeMatch(docId),
      builder: (c, snap) {
        final m = snap.data;
        final s = m?.session;
        if (m == null || s == null) {
          return Scaffold(appBar: AppBar(), body: snap.connectionState == ConnectionState.waiting ? const Center(child: CircularProgressIndicator()) : const EmptyState(icon: Icons.link_off_rounded, title: 'This match is no longer available'));
        }
        final complete = s.status == MatchStatus.complete;
        final isLive = m.isLiveNow(DateTime.now().millisecondsSinceEpoch);
        final first = s.innings.first.setup.battingTeam.name;
        final second = s.innings.length > 1 ? s.innings[1].setup.battingTeam.name : s.currentInnings.setup.bowlingTeam.name;
        return MatchTabsScaffold(
          title: complete ? 'Match result' : s.currentInnings.setup.battingTeam.name,
          subtitle: complete ? '$first vs $second' : 'vs ${s.currentInnings.setup.bowlingTeam.name}',
          tabs: const ['Summary', 'Scorecard', 'Stats', 'Balls', 'Head-to-Head', 'Match Details'],
          pages: [
            MatchSummaryPage(session: s, isLive: isLive),
            MatchScorecardPage(session: s),
            MatchStatsPage(session: s),
            MatchCommentaryPage(session: s),
            MatchHeadToHeadPage(session: s, match: m, loader: () => dir.searchMatches('')),
            MatchDetailsPage(session: s),
          ],
        );
      },
    );
  }
}

/// A public tournament, with each linked match followed live.
class PublicTournamentScreen extends StatefulWidget {
  const PublicTournamentScreen({super.key, required this.tournament, required this.ownerUid});
  final Tournament tournament;
  final String ownerUid;
  @override
  State<PublicTournamentScreen> createState() => _PublicTournamentScreenState();
}

class _PublicTournamentScreenState extends State<PublicTournamentScreen> {
  final Map<String, MatchSession?> _sessions = {};
  final List<StreamSubscription<PublicMatch?>> _subs = [];

  @override
  void initState() {
    super.initState();
    final dir = context.read<AppController>().publicDir;
    for (final f in widget.tournament.fixtures) {
      final id = f.matchId;
      if (id == null) continue;
      _subs.add(dir.observeMatch(id).listen((m) {
        if (mounted) setState(() => _sessions[id] = m?.session);
      }));
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TournamentScreen(
        publicTournament: widget.tournament,
        publicOwnerUid: widget.ownerUid,
        publicSessionOf: (f) => f.matchId == null ? null : _sessions[f.matchId],
        onOpenPublicMatch: (f) {
          if (f.matchId != null) Navigator.push(context, MaterialPageRoute(builder: (_) => PublicMatchScreen(docId: f.matchId!)));
        },
      );
}
