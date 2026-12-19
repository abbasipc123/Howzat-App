import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/discover.dart';
import '../domain/session.dart';
import '../state/app_controller.dart';
import 'match_card.dart';
import 'profile_button.dart';
import 'open_match.dart';
import 'setup_screen.dart';
import 'stats_screen.dart';
import 'manual_entry_screen.dart';
import 'clubs_screen.dart';
import 'matches_screen.dart';
import 'scoring_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onNavigate});
  final void Function(int) onNavigate;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final live = app.liveMatches;
    final cs = context.cs;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
      children: [
        // header
        Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12)),
            clipBehavior: Clip.antiAlias,
            child: Image.asset('assets/images/howzat-icon.png', width: 40, height: 40, fit: BoxFit.cover),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Howzat', style: context.tt.titleLarge?.copyWith(fontWeight: FontWeight.w900, letterSpacing: 1.4)),
              Text('Score every ball.', style: context.tt.bodySmall),
            ]),
          ),
          _Glass(
            radius: 21,
            child: IconButton(
              tooltip: 'Search Discover',
              onPressed: () => onNavigate(2),
              icon: const Icon(Icons.search_rounded),
              style: IconButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: cs.onSurface,
                fixedSize: const Size(42, 42),
              ),
            ),
          ),
          const SizedBox(width: 10),
          const ProfileButton(), // scrolls away with the header, same size as search
        ]),
        const SizedBox(height: 22),

        // hero
        _Glass(
          radius: 28,
          child: AppCard(
          radius: 28,
          padding: const EdgeInsets.all(20),
          color: Colors.transparent,
          borderColor: Colors.transparent,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Ready to\nscore a match?', style: context.tt.headlineMedium?.copyWith(height: 1.1)),
            const SizedBox(height: 8),
            Text('Pick two teams, set the overs, and start scoring ball by ball.', style: context.tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 20),
            PrimaryButton(
              label: 'New match',
              icon: Icons.add_rounded,
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SetupScreen())),
            ),
          ]),
        )),

        const SizedBox(height: 16),
        Row(children: [
          for (final (icon, label, page) in <(IconData, String, Widget Function())>[
            (Icons.bar_chart_rounded, 'Stats', () => const StatsScreen()),
            (Icons.history_edu_rounded, 'Past scores', () => const ManualEntryScreen()),
            (Icons.shield_outlined, 'Clubs', () => const ClubsScreen()),
            (Icons.sports_cricket_outlined, 'Matches', _matchesPage),
          ])
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _Glass(child: AppCard(
                  color: Colors.transparent,
                  borderColor: Colors.transparent,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page())),
                  child: Column(children: [Icon(icon, color: cs.primary), const SizedBox(height: 6), Text(label, style: context.tt.labelMedium?.copyWith(color: cs.onSurface))]),
                )),
              ),
            ),
        ]),

        if (app.scorerInvites.isNotEmpty) ...[
          const SectionHeader('Invited to score'),
          for (final m in app.scorerInvites)
            PublicMatchCard(
              match: m,
              live: true,
              style: PublicCardStyle.home,
              resumeLabel: 'Start scoring',
              onResume: () {
                final err = app.scoreAsSecondPhone(m);
                if (err != null) {
                  showToast(context, err);
                  return;
                }
                Navigator.push(context, MaterialPageRoute(builder: (_) => const ScoringScreen())).then((_) => app.closeMatch());
              },
            ),
        ],

        if (live.isNotEmpty) ...[
          SectionHeader('In progress', action: live.length > 1 ? 'View all' : null, onAction: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _matchesPage()))),
          ...live.take(2).map((m) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: MatchCard(match: m, onTap: () => openMatch(context, m), onDelete: () => _delete(context, app, m.id)),
              )),
        ],

        if (app.publicDir.available)
          // Keyed by user so the feed restarts after signing in or out.
          _LiveNow(key: ValueKey(app.auth.currentUser?.uid), onViewAll: () => onNavigate(2)),
      ],
    );
  }

  /// The Matches screen opened as its own page, with a back button.
  static Widget _matchesPage() => Scaffold(appBar: AppBar(), body: const SafeArea(top: false, child: MatchesScreen()));

  static Future<void> _delete(BuildContext context, AppController app, String id) async {
    if (await confirm(context, title: 'Delete this match?', message: 'This removes it from this phone and your synced account.', ok: 'Delete', danger: true)) {
      app.deleteMatch(id);
    }
  }
}

/// Same glass background as the dock.
class _Glass extends StatelessWidget {
  const _Glass({required this.child, this.radius = 20});
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final on = dark ? Colors.white : context.cs.onSurface;
    final r = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(dark ? 0.35 : 0.10), blurRadius: 24, spreadRadius: -4, offset: const Offset(0, 8))],
      ),
      child: ClipRRect(
        borderRadius: r,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: (dark ? const Color(0xFF1C1C1E) : Colors.white).withOpacity(dark ? 0.68 : 0.74),
              borderRadius: r,
              border: Border.all(color: on.withOpacity(0.14)),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Up to five public matches being scored right now, swiped one at a time.
class _LiveNow extends StatefulWidget {
  const _LiveNow({super.key, required this.onViewAll});
  final VoidCallback onViewAll;
  @override
  State<_LiveNow> createState() => _LiveNowState();
}

class _LiveNowState extends State<_LiveNow> {
  static const _max = 5;
  late final Stream<List<PublicMatch>> _stream = context.read<AppController>().publicDir.observeLive();
  final _scroll = ScrollController();
  int _page = 0;
  double _width = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_width <= 0) return;
      final page = (_scroll.offset / _width).round();
      if (page != _page) setState(() => _page = page);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// A live match that belongs to this account can be scored again from here.
  Widget _liveCard(BuildContext context, PublicMatch m) {
    final app = context.read<AppController>();
    if (app.ownLocalId(m) == null) return PublicMatchCard(match: m, live: true, style: PublicCardStyle.home);
    return PublicMatchCard(
      match: m,
      live: true,
      style: PublicCardStyle.home,
      onResume: () {
        final saved = app.restoreOwnMatch(m);
        if (saved == null) {
          showToast(context, 'This match could not be opened for scoring.');
          return;
        }
        openMatch(context, saved);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<PublicMatch>>(
      stream: _stream,
      builder: (c, snap) {
        final now = DateTime.now().millisecondsSinceEpoch;
        final list = (snap.data ?? const <PublicMatch>[]).where((m) => m.isLiveNow(now)).take(_max).toList();
        final page = list.isEmpty ? 0 : _page.clamp(0, list.length - 1).toInt();

        final Widget body;
        if (snap.hasError) {
          body = const AppCard(child: EmptyState(icon: Icons.cloud_off_rounded, title: 'Could not load live matches'));
        } else if (!snap.hasData) {
          body = const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
        } else if (list.isEmpty) {
          body = const _Glass(
            child: AppCard(
              color: Colors.transparent,
              borderColor: Colors.transparent,
              child: EmptyState(icon: Icons.sensors_off_rounded, title: 'No live matches right now', message: 'Matches appear here while someone is scoring.'),
            ),
          );
        } else {
          body = Column(children: [
            LayoutBuilder(builder: (c, box) {
              _width = box.maxWidth;
              return SingleChildScrollView(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                physics: const PageScrollPhysics(),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final m in list)
                    SizedBox(
                      key: ValueKey(m.docId),
                      width: box.maxWidth,
                      child: _liveCard(context, m),
                    ),
                ]),
              );
            }),
            if (list.length > 1) ...[
              const SizedBox(height: 10),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < list.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == page ? 18 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: i == page ? context.cs.primary : context.cs.outlineVariant,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
              ]),
            ],
          ]);
        }

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionHeader('Live Now', action: list.isEmpty ? null : 'View all', onAction: widget.onViewAll),
          body,
        ]);
      },
    );
  }
}
