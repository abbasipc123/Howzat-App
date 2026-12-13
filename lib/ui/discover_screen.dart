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
import 'public_team_screen.dart';
import 'match_tabs.dart';
import 'tournament_screen.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});
  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _q = TextEditingController();
  int _tab = 0; // 0 live, 1 matches, 2 teams, 3 tournaments
  Future<List<PublicMatch>>? _matches;
  Future<List<PublicTeam>>? _teams;

  void _search() {
    final dir = context.read<AppController>().publicDir;
    setState(() {
      _matches = dir.searchMatches(_q.text);
      _teams = dir.searchTeams(_q.text);
    });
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
          onSubmitted: (_) => _search(),
          decoration: InputDecoration(
            hintText: 'Search teams, matches or team ID',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward_rounded), onPressed: _search),
          ),
        ),
      ),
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
                  setState(() => _tab = i);
                  if ((i == 1 || i == 2) && _matches == null) _search();
                },
              ),
            ),
        ]),
      ),
      Expanded(child: switch (_tab) {
        0 => _LiveList(dir: dir),
        1 => _FutureList<PublicMatch>(future: _matches, empty: 'No public matches found.', builder: (m) => _MatchTile(m: m)),
        2 => _FutureList<PublicTeam>(future: _teams, empty: 'No public teams found.', builder: (t) => _TeamTile(t: t)),
        _ => _TournamentList(dir: dir),
      }),
    ]);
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
        if (snap.hasError) return EmptyState(icon: Icons.error_outline_rounded, title: 'Could not search', message: '${snap.error}');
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

class _LiveList extends StatelessWidget {
  const _LiveList({required this.dir});
  final dynamic dir;
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<PublicMatch>>(
      stream: dir.observeLive() as Stream<List<PublicMatch>>,
      builder: (c, snap) {
        final now = DateTime.now().millisecondsSinceEpoch;
        final l = (snap.data ?? []).where((m) => m.isLiveNow(now)).toList()..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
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
  Widget build(BuildContext context) {
    final live = m.isLiveNow(DateTime.now().millisecondsSinceEpoch);
    final detail = m.details.summary;
    return AppCard(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PublicMatchScreen(docId: m.docId))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (live) const Pill('LIVE', dot: true, color: Color(0xFFFF5C6A)) else const Pill('RESULT'),
          const Spacer(),
          if (detail != null) Flexible(child: Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.bodySmall)),
        ]),
        const SizedBox(height: 10),
        Text(m.title, style: context.tt.titleMedium),
        const SizedBox(height: 4),
        Text(m.summary, style: context.tt.bodySmall?.copyWith(color: context.cs.primary)),
      ]),
    );
  }
}

class _TeamTile extends StatelessWidget {
  const _TeamTile({required this.t});
  final PublicTeam t;
  @override
  Widget build(BuildContext context) {
    return AppCard(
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
            return AppCard(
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
