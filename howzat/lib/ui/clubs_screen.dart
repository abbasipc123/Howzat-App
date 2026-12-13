import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/tournament.dart';
import '../state/app_controller.dart';
import 'stats_screen.dart';

class ClubsScreen extends StatelessWidget {
  const ClubsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    return Scaffold(
      appBar: AppBar(title: const Text('Clubs')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ClubEditScreen())),
        backgroundColor: context.cs.primary,
        foregroundColor: context.cs.onPrimary,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New club', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: app.clubs.isEmpty
          ? const EmptyState(icon: Icons.shield_outlined, title: 'No clubs yet', message: 'Group several teams into a club to see combined stats.')
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
              itemCount: app.clubs.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final c = app.clubs[i];
                return AppCard(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StatsScreen(clubName: c.name, clubTeams: c.teamNames.toSet()))),
                  child: Row(children: [
                    TeamAvatar(name: c.name, size: 46),
                    const SizedBox(width: 14),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c.name, style: context.tt.titleMedium),
                      Text('${c.teamNames.length} teams · tap for club stats', style: context.tt.bodySmall),
                    ])),
                    IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ClubEditScreen(club: c)))),
                  ]),
                );
              },
            ),
    );
  }
}

class ClubEditScreen extends StatefulWidget {
  const ClubEditScreen({super.key, this.club});
  final Club? club;
  @override
  State<ClubEditScreen> createState() => _ClubEditScreenState();
}

class _ClubEditScreenState extends State<ClubEditScreen> {
  late final _name = TextEditingController(text: widget.club?.name ?? '');
  late final Set<String> _sel = {...?widget.club?.teamNames};
  String? _error;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final teams = app.teams.where((t) => !t.isImported).toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.club == null ? 'New club' : 'Edit club')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 40), children: [
        TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Club name')),
        const SectionHeader('Teams in this club'),
        if (teams.isEmpty)
          AppCard(child: Text('You have no saved teams yet. Create them under Teams first.', style: context.tt.bodySmall))
        else
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in teams)
              FilterChip(label: Text(t.name), selected: _sel.contains(t.name), showCheckmark: false, onSelected: (v) => setState(() => v ? _sel.add(t.name) : _sel.remove(t.name))),
          ]),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: TextStyle(color: context.cs.error))),
        const SizedBox(height: 22),
        PrimaryButton(
          label: 'Save club',
          onPressed: () {
            final err = app.saveClub(id: widget.club?.id, name: _name.text, teamNames: _sel.toList());
            if (err != null) {
              setState(() => _error = err);
            } else {
              Navigator.pop(context);
            }
          },
        ),
        if (widget.club != null) ...[
          const SizedBox(height: 10),
          GhostButton(
            label: 'Delete club',
            icon: Icons.delete_outline_rounded,
            danger: true,
            onPressed: () async {
              if (await confirm(context, title: 'Delete this club?', message: 'Teams and matches are not deleted.', ok: 'Delete', danger: true)) {
                app.deleteClub(widget.club!.id);
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ]),
    );
  }
}
