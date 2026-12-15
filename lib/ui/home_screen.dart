import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/session.dart';
import '../state/app_controller.dart';
import 'match_card.dart';
import 'open_match.dart';
import 'setup_screen.dart';
import 'stats_screen.dart';
import 'manual_entry_screen.dart';
import 'clubs_screen.dart';
import 'profile_screen.dart';
import 'scoring_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onNavigate});
  final void Function(int) onNavigate;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final live = app.liveMatches;
    final done = app.finishedMatches.take(5).toList();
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
              Text('HOWZAT', style: context.tt.titleLarge?.copyWith(fontWeight: FontWeight.w900, letterSpacing: 1.4)),
              Text('Score every ball.', style: context.tt.bodySmall),
            ]),
          ),
          IconButton(
            tooltip: 'Search Discover',
            onPressed: () => onNavigate(3),
            icon: const Icon(Icons.search_rounded),
            style: IconButton.styleFrom(
              backgroundColor: cs.surfaceContainer,
              foregroundColor: cs.onSurface,
              fixedSize: const Size(42, 42),
            ),
          ),
          const SizedBox(width: 52), // room for the profile button
        ]),
        const SizedBox(height: 22),

        // hero
        AppCard(
          radius: 28,
          padding: const EdgeInsets.all(20),
          color: cs.surfaceContainerLow,
          borderColor: cs.outlineVariant,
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
        ),

        const SizedBox(height: 16),
        Row(children: [
          for (final (icon, label, page) in <(IconData, String, Widget Function())>[
            (Icons.bar_chart_rounded, 'Stats', () => const StatsScreen()),
            (Icons.history_edu_rounded, 'Past scores', () => const ManualEntryScreen()),
            (Icons.shield_outlined, 'Clubs', () => const ClubsScreen()),
            (Icons.person_outline_rounded, 'Profile', () => const ProfileScreen()),
          ])
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page())),
                  child: Column(children: [Icon(icon, color: cs.primary), const SizedBox(height: 6), Text(label, style: context.tt.labelMedium?.copyWith(color: cs.onSurface))]),
                ),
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
          SectionHeader('In progress', action: live.length > 1 ? 'View all' : null, onAction: () => onNavigate(1)),
          ...live.take(2).map((m) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: MatchCard(match: m, onTap: () => openMatch(context, m), onDelete: () => _delete(context, app, m.id)),
              )),
        ],

        SectionHeader('Past scores', action: done.isEmpty ? null : 'View all', onAction: () => onNavigate(1)),
        if (done.isEmpty && live.isEmpty)
          const AppCard(child: EmptyState(icon: Icons.history_rounded, title: 'No matches yet', message: 'Finished matches will show up here.'))
        else
          ...done.map((m) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: MatchCard(match: m, onTap: () => openMatch(context, m), onDelete: () => _delete(context, app, m.id)),
              )),
      ],
    );
  }

  static Future<void> _delete(BuildContext context, AppController app, String id) async {
    if (await confirm(context, title: 'Delete this match?', message: 'This removes it from this phone and your synced account.', ok: 'Delete', danger: true)) {
      app.deleteMatch(id);
    }
  }
}

