import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../state/app_controller.dart';
import '../sync/sync_repository.dart';
import '../sync/auth_repository.dart';
import 'profile_screen.dart';
import 'broadcast_customizer_screen.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 60), children: [
        AppCard(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
          child: Row(children: [
            Icon(Icons.badge_outlined, color: context.cs.primary),
            const SizedBox(width: 12),
            Expanded(child: Text('Your profile (name & photo)', style: context.tt.titleSmall)),
            Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
          ]),
        ),
        const SizedBox(height: 12),
        AppCard(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BroadcastCustomizerScreen())),
          child: Row(children: [
            Icon(Icons.palette_rounded, color: context.cs.primary),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Scoreboard Presets & Customizer', style: context.tt.titleSmall),
              const SizedBox(height: 2),
              Text('Personalize your live broadcast graphics', style: context.tt.bodySmall),
            ])),
            Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
          ]),
        ),
        const SizedBox(height: 12),
        AppCard(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const _AccountPage())),
          child: Row(children: [
            Icon(Icons.person_rounded, color: context.cs.primary),
            const SizedBox(width: 12),
            Expanded(child: Text('Account', style: context.tt.titleSmall)),
            Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
          ]),
        ),
        const SizedBox(height: 12),
        AppCard(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const _AppearancePage())),
          child: Row(children: [
            Icon(Icons.brightness_6_rounded, color: context.cs.primary),
            const SizedBox(width: 12),
            Expanded(child: Text('Appearance', style: context.tt.titleSmall)),
            Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
          ]),
        ),
      ]),
    );
  }
}

class _AccountPage extends StatefulWidget {
  const _AccountPage();
  @override
  State<_AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<_AccountPage> {
  final _email = TextEditingController();
  final _pw = TextEditingController();
  bool _register = false;
  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final user = app.auth.currentUser;
    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: _body(context, app, user),
    );
  }

  Widget _body(BuildContext context, AppController app, AccountUser? user) {
    return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 60), children: [
      if (user == null) _signedOut(context, app) else _signedIn(context, app),
      if (app.accountMessage != null)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: AppCard(
            color: context.cs.primaryContainer.withOpacity(0.5),
            padding: const EdgeInsets.all(14),
            child: Text(app.accountMessage!, style: context.tt.bodyMedium),
          ),
        ),
    ]);
  }

  Widget _signedOut(BuildContext context, AppController app) {
    final busy = app.accountBusy;
    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(_register ? 'Create your account' : 'Sign in to sync', style: context.tt.titleMedium),
        const SizedBox(height: 4),
        Text('Back up matches, teams and tournaments to the cloud and use them on any phone.', style: context.tt.bodySmall),
        const SizedBox(height: 16),
        TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email')),
        const SizedBox(height: 12),
        TextField(
          controller: _pw,
          obscureText: _obscure,
          decoration: InputDecoration(
            labelText: 'Password',
            suffixIcon: IconButton(icon: Icon(_obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded), onPressed: () => setState(() => _obscure = !_obscure)),
          ),
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: busy ? 'Please wait...' : (_register ? 'Create account' : 'Sign in'),
          onPressed: busy ? null : () => _register ? app.signUp(_email.text, _pw.text) : app.signIn(_email.text, _pw.text),
        ),
        const SizedBox(height: 10),
        GhostButton(label: 'Continue with Google', icon: Icons.g_mobiledata_rounded, onPressed: busy ? null : app.signInGoogle),
        const SizedBox(height: 6),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          TextButton(onPressed: () => setState(() => _register = !_register), child: Text(_register ? 'I have an account' : 'Create account')),
          if (!_register) TextButton(onPressed: busy ? null : () => app.resetPassword(_email.text), child: const Text('Forgot password?')),
        ]),
      ]),
    );
  }

  Widget _signedIn(BuildContext context, AppController app) {
    final user = app.auth.currentUser!;
    final st = app.sync.status;
    final busy = app.accountBusy || st.state == SyncState.syncing;
    return Column(children: [
      AppCard(
        child: Row(children: [
          TeamAvatar(name: user.displayName ?? user.email, size: 52),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(user.displayName ?? 'Scorer', style: context.tt.titleMedium),
              Text(user.email, style: context.tt.bodySmall, overflow: TextOverflow.ellipsis),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.cloud_sync_rounded, color: context.cs.primary),
            const SizedBox(width: 10),
            Expanded(child: Text(st.label, style: context.tt.titleSmall)),
            if (st.lastSyncTime != null)
              Text(TimeOfDay.fromDateTime(DateTime.fromMillisecondsSinceEpoch(st.lastSyncTime!)).format(context), style: context.tt.bodySmall),
          ]),
          const SizedBox(height: 14),
          PrimaryButton(label: busy ? 'Syncing...' : 'Sync now', icon: Icons.sync_rounded, onPressed: busy ? null : app.syncNow),
        ]),
      ),
      const SizedBox(height: 12),
      _PublicCard(app: app),
      const SizedBox(height: 12),
      GhostButton(label: 'Sign out', icon: Icons.logout_rounded, onPressed: app.signOut),
      const SizedBox(height: 8),
      TextButton(
        onPressed: () async {
          if (await confirm(context, title: 'Delete account?', message: 'This permanently deletes your login. Matches on this phone stay.', ok: 'Delete', danger: true)) {
            app.deleteAccount();
          }
        },
        child: Text('Delete account', style: TextStyle(color: context.cs.error)),
      ),
    ]);
  }
}

class _AppearancePage extends StatelessWidget {
  const _AppearancePage();
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Appearance')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 60), children: const [_Appearance()]),
    );
  }
}

class _Appearance extends StatelessWidget {
  const _Appearance();
  @override
  Widget build(BuildContext context) {
    final t = context.watch<ThemeController>();
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('MODE', style: context.tt.labelSmall),
        const SizedBox(height: 8),
        SegmentedButton<ThemeMode>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: ThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode_rounded, size: 18)),
            ButtonSegment(value: ThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode_rounded, size: 18)),
            ButtonSegment(value: ThemeMode.system, label: Text('Auto'), icon: Icon(Icons.brightness_auto_rounded, size: 18)),
          ],
          selected: {t.mode},
          onSelectionChanged: (s) => t.setMode(s.first),
        ),
        const SizedBox(height: 18),
        Text('ACCENT COLOUR', style: context.tt.labelSmall),
        const SizedBox(height: 12),
        Wrap(spacing: 12, runSpacing: 12, children: [
          for (final p in Palette.values)
            GestureDetector(
              onTap: () => t.setPalette(p),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: p.color,
                    shape: BoxShape.circle,
                    border: Border.all(color: t.palette == p ? context.cs.onSurface : Colors.transparent, width: 2.5),
                  ),
                  child: t.palette == p ? Icon(Icons.check_rounded, color: p.color.computeLuminance() > 0.4 ? Colors.black : Colors.white) : null,
                ),
                const SizedBox(height: 4),
                SizedBox(width: 56, child: Text(p.label, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.labelMedium)),
              ]),
            ),
        ]),
      ]),
    );
  }
}

class _PublicCard extends StatefulWidget {
  const _PublicCard({required this.app});
  final AppController app;
  @override
  State<_PublicCard> createState() => _PublicCardState();
}

class _PublicCardState extends State<_PublicCard> {
  final _name = TextEditingController();
  @override
  void initState() {
    super.initState();
    widget.app.refreshUsername();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Share my teams and matches'),
          subtitle: const Text('Others can find and follow them in Discover.'),
          value: app.sharingEnabled,
          onChanged: (v) => app.setSharing(v),
        ),
        const Divider(height: 24),
        Text('USERNAME', style: context.tt.labelSmall),
        const SizedBox(height: 8),
        if (app.myUsername != null)
          Text('@${app.myUsername}', style: context.tt.titleMedium)
        else
          Row(children: [
            Expanded(child: TextField(controller: _name, decoration: const InputDecoration(hintText: 'Pick a username (blank = suggest)', isDense: true))),
            const SizedBox(width: 10),
            FilledButton(onPressed: () => app.saveUsername(_name.text), child: const Text('Save')),
          ]),
        if (app.usernameMessage != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(app.usernameMessage!, style: context.tt.bodySmall)),
      ]),
    );
  }
}
