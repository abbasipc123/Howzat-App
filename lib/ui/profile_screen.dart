import 'dart:io' show File;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/stats.dart';
import '../state/app_controller.dart';
import 'stats_screen.dart';
import 'broadcast_customizer_screen.dart';

/// Your own name and photo (kept on this phone only) plus your stats if a player matches your name.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final _name = TextEditingController(text: context.read<AppController>().profileName);

  Future<void> _pick() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800, maxHeight: 800, imageQuality: 88);
    if (x == null || !mounted) return;
    context.read<AppController>().saveProfilePhoto(await x.readAsBytes());
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final photo = app.profilePhoto;
    final display = app.profileName.isEmpty ? (app.auth.currentUser?.displayName ?? '') : app.profileName;
    final mine = display.isEmpty
        ? null
        : StatsCalculator.compute(app.myMatchInputs, app.manualEntries).where((p) => p.name.toLowerCase() == display.toLowerCase()).firstOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Your profile')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 40), children: [
        Center(
          child: GestureDetector(
            onTap: _pick,
            child: Stack(children: [
              photo != null
                  ? CircleAvatar(radius: 52, backgroundImage: FileImage(File(photo.path)))
                  : TeamAvatar(name: display.isEmpty ? 'LC' : display, size: 104),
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
        if (photo != null) Center(child: TextButton(onPressed: app.removeProfilePhoto, child: const Text('Remove photo'))),
        const SizedBox(height: 14),
        TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Your name'), onChanged: app.saveProfileName),
        const SizedBox(height: 8),
        Text('Your name and photo stay on this phone only.', style: context.tt.bodySmall),
        const SectionHeader('Live streaming'),
        AppCard(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BroadcastCustomizerScreen())),
          child: Row(children: [
            const Icon(Icons.palette_rounded),
            const SizedBox(width: 12),
            Expanded(child: Text('Scoreboard Presets & Customizer', style: context.tt.titleSmall)),
            const Icon(Icons.chevron_right_rounded),
          ]),
        ),
        const SectionHeader('Your stats'),
        if (mine == null)
          AppCard(child: Text('Stats appear once a player in your matches has the same name as you.', style: context.tt.bodySmall))
        else
          AppCard(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PlayerStatsScreen(player: mine))),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
              Stat('Matches', '${mine.matches}', big: true, align: CrossAxisAlignment.center),
              Stat('Runs', '${mine.runs}', big: true, align: CrossAxisAlignment.center),
              Stat('Wickets', '${mine.wickets}', big: true, align: CrossAxisAlignment.center),
              Stat('MVP', '${mine.mvpPoints}', big: true, align: CrossAxisAlignment.center),
            ]),
          ),
      ]),
    );
  }
}
