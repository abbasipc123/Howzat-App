import 'dart:io' show File;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/tournament.dart';
import '../state/app_controller.dart';

class TeamsScreen extends StatelessWidget {
  const TeamsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final teams = app.teams.where((t) => !t.isImported).toList();
    return Stack(children: [
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 4), child: Text('Teams', style: context.tt.headlineMedium)),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text('Tap a team to edit. Press and hold to delete.', style: context.tt.bodySmall),
        ),
        Expanded(
          child: teams.isEmpty
              ? const EmptyState(icon: Icons.groups_rounded, title: 'No saved teams', message: 'Save a team once and reuse it in every match.')
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 140),
                  itemCount: teams.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final t = teams[i];
                    return AppCard(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TeamEditScreen(team: t))),
                      onLongPress: () async {
                        if (await confirm(context, title: 'Delete this team?', message: 'Matches already played keep their scorecards.', ok: 'Delete', danger: true)) {
                          app.deleteTeam(t.id);
                        }
                      },
                      child: Row(children: [
                        TeamAvatar(name: t.name, logo: app.images.teamLogo(t.id), size: 48),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(t.name, style: context.tt.titleMedium),
                            const SizedBox(height: 2),
                            Text('${t.players.length} players${t.code.isEmpty ? '' : '  ·  ID ${t.code}'}', style: context.tt.bodySmall),
                          ]),
                        ),
                        Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
                      ]),
                    );
                  },
                ),
        ),
      ]),
      Positioned(
        right: 20,
        bottom: 96,
        child: FloatingActionButton.extended(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TeamEditScreen())),
          backgroundColor: context.cs.primary,
          foregroundColor: context.cs.onPrimary,
          icon: const Icon(Icons.add_rounded),
          label: const Text('New team', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      ),
    ]);
  }
}

class TeamEditScreen extends StatefulWidget {
  const TeamEditScreen({super.key, this.team});
  final RegisteredTeam? team;
  @override
  State<TeamEditScreen> createState() => _TeamEditScreenState();
}

class _TeamEditScreenState extends State<TeamEditScreen> {
  late final _name = TextEditingController(text: widget.team?.name ?? '');
  late final _players = TextEditingController(text: widget.team?.players.join('\n') ?? '');
  String? _error;
  late final String _id = widget.team?.id ?? context.read<AppController>().newTeamId();
  bool _logoTouched = false;

  Future<void> _pickLogo() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 512, maxHeight: 512, imageQuality: 90);
    if (x == null) return;
    context.read<AppController>().setTeamLogo(_id, await x.readAsBytes());
    setState(() => _logoTouched = true);
  }

  void _save() {
    final app = context.read<AppController>();
    final err = app.saveTeam(id: _id, name: _name.text, players: _players.text.split('\n'));
    if (err != null) {
      setState(() => _error = err);
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final logo = app.images.teamLogo(_id);
    return Scaffold(
      appBar: AppBar(title: Text(widget.team == null ? 'New team' : 'Edit team')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 40), children: [
        Center(
          child: GestureDetector(
            onTap: _pickLogo,
            child: Stack(children: [
              TeamAvatar(name: _name.text.isEmpty ? 'Team' : _name.text, logo: logo, size: 96),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: context.cs.primary, shape: BoxShape.circle, border: Border.all(color: context.cs.surface, width: 3)),
                  child: Icon(Icons.photo_camera_rounded, size: 16, color: context.cs.onPrimary),
                ),
              ),
            ]),
          ),
        ),
        if (logo != null || _logoTouched)
          Center(
            child: TextButton(
              onPressed: () {
                app.removeTeamLogo(_id);
                setState(() {});
              },
              child: const Text('Remove logo'),
            ),
          ),
        const SizedBox(height: 16),
        TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Team name'), onChanged: (_) => setState(() {})),
        const SizedBox(height: 14),
        TextField(
          controller: _players,
          minLines: 6,
          maxLines: 14,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Players, one name per line (at least 2)', alignLabelWithHint: true),
        ),
        if (widget.team != null) ...[
          const SizedBox(height: 18),
          Text('Player photos', style: context.tt.titleMedium),
          const SizedBox(height: 4),
          Text('Optional photos appear on public team and player profiles.', style: context.tt.bodySmall),
          const SizedBox(height: 8),
          for (var i = 0; i < widget.team!.players.length; i++)
            _PlayerPhotoRow(
              name: widget.team!.players[i],
              code: widget.team!.playerCode(i),
              onPick: (bytes) => context.read<AppController>().savePlayerPhoto(widget.team!.players[i], widget.team!.playerCode(i), bytes),
              onRemove: () => context.read<AppController>().removePlayerPhoto(widget.team!.players[i], widget.team!.playerCode(i)),
            ),
        ],
        if (widget.team != null && widget.team!.code.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text('Team ID ${widget.team!.code} - permanent, even if you rename the team.', style: context.tt.bodySmall),
        ],
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: TextStyle(color: context.cs.error))),
        const SizedBox(height: 22),
        PrimaryButton(label: 'Save team', onPressed: _save),
        if (widget.team != null) ...[
          const SizedBox(height: 10),
          GhostButton(
            label: 'Delete team',
            icon: Icons.delete_outline_rounded,
            danger: true,
            onPressed: () async {
              if (await confirm(context, title: 'Delete this team?', message: 'Matches already played keep their scorecards.', ok: 'Delete', danger: true)) {
                app.deleteTeam(widget.team!.id);
                if (mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ]),
    );
  }
}


class _PlayerPhotoRow extends StatelessWidget {
  const _PlayerPhotoRow({required this.name, required this.code, required this.onPick, required this.onRemove});
  final String name, code;
  final ValueChanged<List<int>> onPick;
  final VoidCallback onRemove;

  String _key() {
    if (code.isNotEmpty) return 'player_c${code.toLowerCase()}';
    var hash = 0;
    for (final unit in name.trim().toLowerCase().codeUnits) { hash = (31 * hash + unit) & 0xffffffff; }
    return 'player_p${hash.toRadixString(16)}';
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final file = app.images.fileForKey(_key());
    final exists = file != null && file.existsSync();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        CircleAvatar(radius: 22, backgroundImage: file != null && file.existsSync() ? FileImage(file) : null, child: exists ? null : Text(name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase())),
        const SizedBox(width: 12),
        Expanded(child: Text(name, style: context.tt.bodyMedium, maxLines: 1, overflow: TextOverflow.ellipsis)),
        TextButton(onPressed: () async {
          final picked = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 256, maxHeight: 256, imageQuality: 62);
          if (picked != null) onPick(await picked.readAsBytes());
        }, child: Text(exists ? 'Change' : 'Add photo')),
        if (exists) IconButton(tooltip: 'Remove photo', onPressed: onRemove, icon: const Icon(Icons.close_rounded, size: 18)),
      ]),
    );
  }
}
