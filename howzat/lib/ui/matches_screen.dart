import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/session.dart';
import '../state/app_controller.dart';
import 'match_card.dart';
import 'open_match.dart';

class MatchesScreen extends StatefulWidget {
  const MatchesScreen({super.key});
  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen> {
  int _filter = 0; // 0 all, 1 live, 2 completed

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final all = app.savedMatches;
    final list = switch (_filter) {
      1 => all.where((m) => m.session.status != MatchStatus.complete).toList(),
      2 => all.where((m) => m.session.status == MatchStatus.complete).toList(),
      _ => all,
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 4), child: Text('Matches', style: context.tt.headlineMedium)),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: Row(children: [
          for (final (i, label) in ['All', 'In progress', 'Completed'].indexed)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(label: Text(label), selected: _filter == i, onSelected: (_) => setState(() => _filter = i), showCheckmark: false),
            ),
        ]),
      ),
      Expanded(
        child: list.isEmpty
            ? const EmptyState(icon: Icons.sports_cricket, title: 'Nothing here yet', message: 'Start a match from Home and it will appear here.')
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (_, i) {
                  final m = list[i];
                  return MatchCard(
                    match: m,
                    onTap: () => openMatch(context, m),
                    onLongPress: () async {
                      if (await confirm(context, title: 'Delete this match?', ok: 'Delete', danger: true)) app.deleteMatch(m.id);
                    },
                  );
                },
              ),
      ),
    ]);
  }
}
