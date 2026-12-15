import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../broadcast/broadcast_hub.dart';
import '../broadcast/broadcast_service.dart';
import '../broadcast/facebook_live_service.dart';
import '../core/theme/app_theme.dart';

/// Server, stream key and quality, then Go live. Facebook can instead connect the account once and
/// pick a profile or Page, so no key is typed. "Use a stream key instead" stays as a fallback.
class GoLiveDialog extends StatefulWidget {
  const GoLiveDialog({super.key, required this.defaultTitle});
  final String defaultTitle;
  @override
  State<GoLiveDialog> createState() => _GoLiveDialogState();
}

class _GoLiveDialogState extends State<GoLiveDialog> {
  static const _secure = FlutterSecureStorage();
  static const _qualities = [('P480', '480p · saves data'), ('P720', '720p · recommended'), ('P1080', '1080p · needs a strong phone')];
  static const _privacyOptions = [('ALL_FRIENDS', 'Friends'), ('EVERYONE', 'Public'), ('SELF', 'Only me')];

  final _server = TextEditingController(text: GraphicsSettings.youtubeRtmps);
  final _key = TextEditingController();
  late final _title = TextEditingController(text: widget.defaultTitle);
  SharedPreferences? _prefs;
  String _platform = 'YOUTUBE';
  String _savedKey = '';
  bool _saveKey = true;
  bool _useKeyInstead = false;
  bool _busy = false;
  String? _problem;
  String? _fbName;
  List<FacebookLiveDestination>? _destinations; // null = still loading
  String _selectedId = '';
  String _privacy = 'ALL_FRIENDS';

  bool get _isFacebook => _platform == 'FACEBOOK';
  bool get _facebookAuto => _isFacebook && !_useKeyInstead;
  FacebookLiveDestination? get _selected => _destinations?.where((d) => d.id == _selectedId).firstOrNull;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _server.dispose();
    _key.dispose();
    _title.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    var saved = '';
    try {
      saved = await _secure.read(key: 'broadcast_stream_key') ?? '';
    } catch (_) {}
    String? name;
    try {
      name = await FacebookLiveService.instance.connectedAccount;
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _prefs = prefs;
      _savedKey = saved;
      _platform = prefs.getString('broadcast_platform') ?? 'YOUTUBE';
      _saveKey = prefs.getBool('broadcast_remember_key') ?? true;
      _selectedId = prefs.getString('fb_destination') ?? '';
      _privacy = prefs.getString('fb_privacy') ?? 'ALL_FRIENDS';
      _fbName = name;
      // Facebook keys work once, so they are never saved or pre-filled.
      _server.text = _isFacebook ? GraphicsSettings.facebookRtmps : (prefs.getString('broadcast_server') ?? GraphicsSettings.youtubeRtmps);
      _key.text = _isFacebook ? '' : saved;
    });
    if (name != null && _isFacebook) _loadDestinations();
  }

  Future<void> _loadDestinations() async {
    setState(() => _destinations = null);
    try {
      final list = await FacebookLiveService.instance.destinations();
      if (!mounted) return;
      setState(() {
        _destinations = list;
        if (!list.any((d) => d.id == _selectedId)) _selectedId = list.isEmpty ? '' : list.first.id;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _destinations = const [];
        _problem = _clean(e);
      });
    }
  }

  String _clean(Object e) => e.toString().replaceFirst('Exception: ', '');

  Future<void> _connect() async {
    setState(() {
      _problem = null;
      _busy = true;
    });
    try {
      final name = await FacebookLiveService.instance.connect();
      if (!mounted) return;
      setState(() => _fbName = name);
      await _loadDestinations();
    } catch (e) {
      if (mounted) setState(() => _problem = _clean(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disconnect() async {
    try {
      await FacebookLiveService.instance.disconnect();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _fbName = null;
        _destinations = null;
        _problem = null;
      });
    }
  }

  void _choosePlatform(String platform) {
    if (_busy) return;
    setState(() {
      _platform = platform;
      _problem = null;
      switch (platform) {
        case 'YOUTUBE':
          _server.text = GraphicsSettings.youtubeRtmps;
          _key.text = _savedKey;
        case 'FACEBOOK':
          _server.text = GraphicsSettings.facebookRtmps;
          _key.text = '';
        default:
          if (!_server.text.trim().startsWith('rtmp')) _server.text = 'rtmp://';
          _key.text = _savedKey;
      }
    });
    if (platform == 'FACEBOOK' && _fbName != null) _loadDestinations();
  }

  Future<void> _go() async {
    final hub = context.read<BroadcastHub>();
    final navigator = Navigator.of(context);
    final prefs = _prefs;
    if (prefs == null) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      String? problem;
      if (_facebookAuto) {
        final destination = _selected!;
        final live = await FacebookLiveService.instance.createLive(destination: destination, title: _title.text, description: '', privacy: _privacy);
        await prefs.setString('broadcast_platform', 'FACEBOOK');
        await prefs.setString('fb_destination', destination.id);
        await prefs.setString('fb_privacy', _privacy);
        problem = await hub.start(live.serverUrl, live.streamKey, facebook: live);
      } else {
        problem = await hub.start(_server.text, _key.text);
        if (problem == null) {
          await prefs.setString('broadcast_platform', _platform);
          // A Facebook key is one-time: remember nothing and keep any saved key as it was.
          if (!_isFacebook) {
            await prefs.setString('broadcast_server', _server.text.trim());
            await prefs.setBool('broadcast_remember_key', _saveKey);
            if (_saveKey) {
              await _secure.write(key: 'broadcast_stream_key', value: _key.text.trim());
            } else {
              await _secure.delete(key: 'broadcast_stream_key');
            }
          }
        }
      }
      if (problem == null) {
        navigator.pop();
        return;
      }
      if (mounted) setState(() => _problem = problem);
    } catch (e) {
      if (mounted) setState(() => _problem = _clean(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _option(String text, bool selected, VoidCallback onTap) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    return selected
        ? FilledButton(style: FilledButton.styleFrom(shape: shape, minimumSize: const Size(0, 44)), onPressed: onTap, child: Text(text, textAlign: TextAlign.center))
        : OutlinedButton(
            style: OutlinedButton.styleFrom(shape: shape, minimumSize: const Size(0, 44), foregroundColor: context.cs.onSurface),
            onPressed: onTap,
            child: Text(text, textAlign: TextAlign.center),
          );
  }

  Widget _wide(Widget child) => SizedBox(width: double.infinity, child: child);

  List<Widget> _facebookFields() {
    final choices = _destinations;
    return [
      if (_fbName == null) ...[
        Text('Connect your Facebook account once. After that you can go live with one tap, with no stream key to copy.', style: context.tt.bodySmall),
        _wide(FilledButton(onPressed: _busy ? null : _connect, child: const Text('Connect Facebook'))),
      ] else ...[
        Row(children: [
          Expanded(child: Text('Connected as $_fbName', style: context.tt.bodySmall)),
          TextButton(onPressed: _busy ? null : _disconnect, child: const Text('Disconnect')),
        ]),
        if (choices == null)
          Text('Loading your profile and Pages…', style: context.tt.bodySmall)
        else if (choices.isEmpty)
          _wide(OutlinedButton(onPressed: _busy ? null : _connect, child: const Text('Connect again')))
        else ...[
          Text('Show the match on', style: context.tt.labelLarge),
          for (final d in choices) _wide(_option(d.name, _selectedId == d.id, () => setState(() => _selectedId = d.id))),
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'Title of the live video'), onChanged: (_) => setState(() => _problem = null)),
          if (_selected != null && !_selected!.isPage) ...[
            Text('Who can watch', style: context.tt.labelLarge),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (value, label) in _privacyOptions) _option(label, _privacy == value, () => setState(() => _privacy = value)),
            ]),
          ],
        ],
      ],
      TextButton(onPressed: _busy ? null : () => setState(() => _useKeyInstead = true), child: const Text('Use a stream key instead')),
    ];
  }

  List<Widget> _keyFields() => [
        Text(
          switch (_platform) {
            'YOUTUBE' => 'In YouTube Studio choose Go live, then copy the stream key and paste it here.',
            'FACEBOOK' => 'In Facebook Live Producer choose Streaming software, copy the stream key and paste it here. '
                'Facebook keys work once, so get a new one for each match. After connecting, press Go Live in Facebook too.',
            _ => 'Enter your RTMP server address and stream key.',
          },
          style: context.tt.bodySmall,
        ),
        TextField(controller: _key, obscureText: true, autocorrect: false, enableSuggestions: false, decoration: const InputDecoration(labelText: 'Stream key')),
        if (!_isFacebook)
          Row(children: [
            Switch(value: _saveKey, onChanged: (v) => setState(() => _saveKey = v)),
            const SizedBox(width: 10),
            Expanded(child: Text('Remember the key on this phone (stored encrypted)', style: context.tt.bodySmall)),
          ]),
        TextField(controller: _server, enabled: !_isFacebook, autocorrect: false, decoration: const InputDecoration(labelText: 'Server address')),
        if (_platform == 'YOUTUBE')
          Wrap(spacing: 8, children: [
            _option('Secure (rtmps)', _server.text.trim().startsWith('rtmps://'), () => setState(() => _server.text = GraphicsSettings.youtubeRtmps)),
            _option('Standard (rtmp)', _server.text.trim().startsWith('rtmp://'), () => setState(() => _server.text = GraphicsSettings.youtubeRtmp)),
          ]),
        if (_isFacebook) TextButton(onPressed: () => setState(() => _useKeyInstead = false), child: const Text('Use my Facebook account instead')),
      ];

  @override
  Widget build(BuildContext context) {
    final quality = context.watch<BroadcastHub>().status.quality;
    final name = const {'YOUTUBE': 'YouTube', 'FACEBOOK': 'Facebook', 'CUSTOM': 'Other (RTMP)'}[_platform];
    final screen = MediaQuery.of(context);
    final canGo = !_busy && _prefs != null && (!_facebookAuto || (_selected != null && _title.text.trim().isNotEmpty));
    final right = <Widget>[
      ...(_facebookAuto ? _facebookFields() : _keyFields()),
      Text('Quality', style: context.tt.labelLarge),
      for (final (value, label) in _qualities) _wide(_option(label, quality == value, () => BroadcastService.setQuality(value))),
      if (_problem != null) Text(_problem!, style: context.tt.bodySmall?.copyWith(color: context.cs.error)),
    ];

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: SizedBox(
        width: (screen.size.width * 0.85).clamp(0, 600).toDouble(),
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 14, 20, 8 + screen.viewInsets.bottom * 0.2),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Go live on $name', style: context.tt.titleLarge),
            const SizedBox(height: 10),
            Flexible(
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  flex: 32,
                  child: SingleChildScrollView(
                    child: Column(children: [
                      for (final (value, label) in const [('YOUTUBE', 'YouTube'), ('FACEBOOK', 'Facebook'), ('CUSTOM', 'Other')])
                        Padding(padding: const EdgeInsets.only(bottom: 8), child: _wide(_option(label, _platform == value, () => _choosePlatform(value)))),
                    ]),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  flex: 68,
                  child: SingleChildScrollView(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      for (final child in right) Padding(padding: const EdgeInsets.only(bottom: 10), child: child),
                    ]),
                  ),
                ),
              ]),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
                onPressed: canGo ? _go : null,
                child: Text(_busy ? 'Starting…' : 'Go live'),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
