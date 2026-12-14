import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:provider/provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../broadcast/broadcast_service.dart';
import '../broadcast/facebook_live_service.dart';
import '../domain/session.dart';
import '../state/app_controller.dart';

class BroadcastScreen extends StatefulWidget {
  const BroadcastScreen({super.key});
  @override
  State<BroadcastScreen> createState() => _BroadcastScreenState();
}

class _BroadcastScreenState extends State<BroadcastScreen> {
  static const _secure = FlutterSecureStorage();
  final _server = TextEditingController(text: 'rtmps://a.rtmps.youtube.com:443/live2');
  final _key = TextEditingController();
  final _fbTitle = TextEditingController(text: 'Live cricket match');
  final _fbDescription = TextEditingController(text: 'Live cricket action powered by Howzat.');
  StreamSubscription<Map<String, dynamic>>? _events;
  String _quality = '720p';
  String _status = 'Ready';
  String? _error;
  bool _busy = false;
  bool _showKey = false;
  bool _permissionsReady = false;
  bool _fbBusy = false;
  bool _overlayExpanded = false;
  bool _showBatters = true;
  bool _showBowler = true;
  bool _showOver = true;
  double _overlayOpacity = .94;
  String _overlayPreset = 'Classic';
  String _overlayMode = 'Live score';
  String _overlayPosition = 'Bottom';
  String _fbPrivacy = 'EVERYONE';
  String? _fbAccount;
  List<FacebookLiveDestination> _fbDestinations = const [];
  FacebookLiveDestination? _fbDestination;
  FacebookLiveSession? _fbLiveSession;
  MatchSession? _lastOverlaySession;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      SystemChrome.setPreferredOrientations(const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    }
    _load();
    _events = BroadcastService.events.listen((event) {
      if (!mounted) return;
      final status = '${event['status'] ?? 'unknown'}';
      setState(() {
        _status = switch (status) {
          'connected' => 'LIVE · Connected',
          'disconnected' => 'Disconnected',
          'authFailed' => 'Stream key rejected',
          'failed' => 'Connection failed',
          _ => status,
        };
        _error = event['message']?.toString();
      });
    }, onError: (Object e) {
      if (mounted) setState(() => _error = 'Broadcast status unavailable: $e');
    });
  }

  Future<void> _load() async {
    if (Platform.isAndroid) {
      final permissions = await [Permission.camera, Permission.microphone].request();
      _permissionsReady = permissions.values.every((p) => p.isGranted);
      if (!_permissionsReady && mounted) _error = 'Camera and microphone permissions are required to broadcast.';
    } else {
      _permissionsReady = true;
    }
    final prefs = await SharedPreferences.getInstance();
    _server.text = prefs.getString('broadcast_server') ?? _server.text;
    _quality = prefs.getString('broadcast_quality') ?? '720p';
    _overlayPreset = prefs.getString('broadcast_overlay_preset') ?? 'Classic';
    _overlayMode = prefs.getString('broadcast_overlay_mode') ?? 'Live score';
    _overlayPosition = prefs.getString('broadcast_overlay_position') ?? 'Bottom';
    _overlayOpacity = prefs.getDouble('broadcast_overlay_opacity') ?? .94;
    _showBatters = prefs.getBool('broadcast_overlay_batters') ?? true;
    _showBowler = prefs.getBool('broadcast_overlay_bowler') ?? true;
    _showOver = prefs.getBool('broadcast_overlay_over') ?? true;
    _key.text = await _secure.read(key: 'broadcast_stream_key') ?? '';
    _fbAccount = await FacebookLiveService.instance.connectedAccount;
    if (mounted) {
      setState(() {});
      if (Platform.isAndroid && _permissionsReady) {
        try { await BroadcastService.startPreview(_quality); } catch (_) {}
      }
    }
  }

  @override
  void dispose() {
    final live = _fbLiveSession;
    if (live != null) {
      unawaited(BroadcastService.stop().catchError((_) {}));
      unawaited(FacebookLiveService.instance.endLive(live).catchError((_) {}));
    }
    _events?.cancel();
    _server.dispose();
    _key.dispose();
    _fbTitle.dispose();
    _fbDescription.dispose();
    if (Platform.isAndroid) SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    super.dispose();
  }

  Future<void> _saveOverlayPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('broadcast_overlay_preset', _overlayPreset);
    await prefs.setString('broadcast_overlay_mode', _overlayMode);
    await prefs.setString('broadcast_overlay_position', _overlayPosition);
    await prefs.setDouble('broadcast_overlay_opacity', _overlayOpacity);
    await prefs.setBool('broadcast_overlay_batters', _showBatters);
    await prefs.setBool('broadcast_overlay_bowler', _showBowler);
    await prefs.setBool('broadcast_overlay_over', _showOver);
  }

  Future<void> _start({String? serverUrl, String? streamKey, bool rememberDestination = true}) async {
    if (!Platform.isAndroid) return;
    final destinationServer = (serverUrl ?? _server.text).trim();
    final destinationKey = (streamKey ?? _key.text).trim();
    if (!_permissionsReady) { setState(() => _error = 'Grant camera and microphone permissions in Android settings to broadcast.'); return; }
    if (destinationServer.isEmpty || destinationKey.isEmpty) {
      setState(() => _error = 'Enter the RTMP server address and stream key.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      final prefs = await SharedPreferences.getInstance();
      if (rememberDestination) {
        await prefs.setString('broadcast_server', destinationServer);
        await prefs.setString('broadcast_quality', _quality);
        await _secure.write(key: 'broadcast_stream_key', value: destinationKey);
      }
      await BroadcastService.start(serverUrl: destinationServer, streamKey: destinationKey, quality: _quality);
      if (mounted) setState(() => _status = 'Connecting…');
    } on PlatformException catch (e) {
      if (mounted) setState(() => _error = e.message ?? 'Could not start the stream.');
      rethrow;
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not start the stream: $e');
      rethrow;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop() async {
    Object? stopError;
    try { await BroadcastService.stop(); } catch (e) { stopError = e; }
    final live = _fbLiveSession;
    if (live != null) {
      try {
        await FacebookLiveService.instance.endLive(live);
        _fbLiveSession = null;
      } catch (e) { stopError ??= e; }
    }
    if (mounted) {
      setState(() {
        _status = stopError == null ? 'Stopped' : 'Stopped locally · Facebook may still be processing the end request';
        if (stopError != null) _error = 'Could not fully finish the broadcast: $stopError';
      });
    }
  }

  Future<void> _connectFacebook() async {
    setState(() { _fbBusy = true; _error = null; });
    try {
      final name = await FacebookLiveService.instance.connect();
      final destinations = await FacebookLiveService.instance.destinations();
      if (!mounted) return;
      setState(() {
        _fbAccount = name;
        _fbDestinations = destinations;
        _fbDestination = destinations.first;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _fbBusy = false);
    }
  }

  Future<void> _refreshFacebookDestinations() async {
    setState(() { _fbBusy = true; _error = null; });
    try {
      final destinations = await FacebookLiveService.instance.destinations();
      if (mounted) setState(() { _fbDestinations = destinations; _fbDestination = destinations.first; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally { if (mounted) setState(() => _fbBusy = false); }
  }

  Future<void> _disconnectFacebook() async {
    await FacebookLiveService.instance.disconnect();
    if (mounted) setState(() { _fbAccount = null; _fbDestinations = const []; _fbDestination = null; });
  }

  Future<void> _startFacebookLive() async {
    if (!Platform.isAndroid || !_permissionsReady) {
      setState(() => _error = 'Grant camera and microphone permissions before starting Facebook Live.');
      return;
    }
    final destination = _fbDestination;
    if (destination == null) { setState(() => _error = 'Choose a Facebook destination first.'); return; }
    setState(() { _fbBusy = true; _error = null; });
    FacebookLiveSession? live;
    try {
      live = await FacebookLiveService.instance.createLive(
        destination: destination,
        title: _fbTitle.text,
        description: _fbDescription.text,
        privacy: _fbPrivacy,
      );
      _fbLiveSession = live;
      await _start(serverUrl: live.serverUrl, streamKey: live.streamKey, rememberDestination: false);
      if (mounted) setState(() => _status = 'Connecting to Facebook…');
    } catch (e) {
      if (live != null) {
        _fbLiveSession = null;
        try { await FacebookLiveService.instance.endLive(live); } catch (_) {}
      }
      if (mounted) setState(() => _error ??= e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _fbBusy = false);
    }
  }

  Future<void> _syncOverlay(MatchSession? session, {bool force = false}) async {
    if (!Platform.isAndroid || session == null || (!force && identical(session, _lastOverlaySession))) return;
    _lastOverlaySession = session;
    try {
      final record = session.currentInnings;
      final state = record.state;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, 1280, 150));
      final isWorld = _overlayPreset == 'World Cup';
      final isGreen = _overlayPreset == 'Stadium';
      final base = isWorld ? const Color(0xFF211B0C) : (isGreen ? const Color(0xFF09251B) : const Color(0xFF0A2D63));
      final accent = isWorld ? const Color(0xFFE3B64B) : (isGreen ? const Color(0xFF38B879) : const Color(0xFF2386D1));
      final text = Colors.white;
      final alpha = (_overlayOpacity * 255).round().clamp(0, 255).toInt();
      canvas.drawRect(const Rect.fromLTWH(0, 0, 1280, 150), Paint()..color = base.withAlpha(alpha));
      canvas.drawRect(const Rect.fromLTWH(0, 0, 10, 150), Paint()..color = accent);
      void draw(String value, double x, double top, double size, Color color, {bool bold = false, double maxWidth = 580}) {
        if (value.isEmpty) return;
        final painter = TextPainter(
          text: TextSpan(text: value, style: TextStyle(fontFamily: 'sans-serif', fontSize: size, color: color, fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: maxWidth);
        painter.paint(canvas, Offset(x, top));
      }
      const topLine = 18.0;
      if (_overlayMode == 'Match summary') {
        draw('MATCH SUMMARY', 38, 18, 22, accent, bold: true, maxWidth: 420);
        for (var i = 0; i < session.innings.length; i++) {
          final innings = session.innings[i];
          final teamName = innings.setup.battingTeam.name;
          draw(teamName.toUpperCase(), 38, 54.0 + i * 42, 20, text, bold: true, maxWidth: 390);
          draw('${innings.state.totalRuns}/${innings.state.wickets}', 470, 48.0 + i * 42, 34, text, bold: true, maxWidth: 180);
          draw('${innings.state.oversText} OV', 690, 59.0 + i * 42, 18, accent, bold: true, maxWidth: 130);
        }
        draw(session.resultText() ?? (session.target == null ? 'INNINGS IN PROGRESS' : 'TARGET ${session.target}'), 890, 64, 22, const Color(0xFFFFD36A), bold: true, maxWidth: 340);
      } else if (_overlayMode == 'Scorecard') {
        draw('SCORECARD · ${record.setup.battingTeam.name.toUpperCase()}', 38, 15, 21, accent, bold: true, maxWidth: 1050);
        final batters = state.batterStats.entries.toList();
        for (var i = 0; i < batters.length && i < 4; i++) {
          final player = record.setup.battingTeam.playerById(batters[i].key);
          final stats = batters[i].value;
          final x = 38.0 + (i % 2) * 620;
          final y = 54.0 + (i ~/ 2) * 43;
          draw('${player?.name ?? 'Batter'}  ${stats.runs} (${stats.ballsFaced})', x, y, 22, text, bold: i == 0, maxWidth: 570);
        }
        final currentBowlerId = state.bowlerId;
        final bowler = currentBowlerId == null ? null : record.setup.bowlingTeam.playerById(currentBowlerId);
        final figures = currentBowlerId == null ? null : state.bowlerStats[currentBowlerId];
        if (bowler != null && figures != null) draw('BOWLING  ${bowler.name}  ${figures.wickets}-${figures.runsConceded}', 38, 119, 18, accent, bold: true, maxWidth: 900);
      } else {
        draw(record.setup.battingTeam.name.toUpperCase(), 38, topLine, 24, accent, bold: true, maxWidth: 900);
        draw('${state.totalRuns}/${state.wickets}', 38, 54, 52, text, bold: true, maxWidth: 280);
        draw('${state.oversText} OVERS', 320, 73, 25, isWorld ? const Color(0xFFFFD36A) : const Color(0xFFF5C451), bold: true, maxWidth: 240);
        final striker = record.setup.battingTeam.playerById(state.strikerId ?? -1)?.name ?? '';
        final nonStriker = record.setup.battingTeam.playerById(state.nonStrikerId ?? -1)?.name ?? '';
        if (_showBatters) draw([striker, nonStriker].where((s) => s.isNotEmpty).join('  •  '), 540, 58, 23, text, maxWidth: 500);
        if (_showBowler) {
          final bowler = record.setup.bowlingTeam.playerById(state.bowlerId ?? -1)?.name ?? '';
          draw(bowler.isEmpty ? '' : 'BOWLER  $bowler', 540, 94, 18, const Color(0xFFD5E2DB), maxWidth: 500);
        }
        if (_showOver) draw('OVER  ${(state.legalBalls ~/ state.rules.ballsPerOver) + 1}', 38, 119, 18, accent, bold: true, maxWidth: 260);
      }
      draw('HOWZAT', 1080, 24, 22, accent, bold: true, maxWidth: 170);
      final picture = recorder.endRecording();
      final image = await picture.toImage(1280, 150);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      if (data != null) await BroadcastService.setOverlay(base64Encode(data.buffer.asUint8List()), _quality == '1080p' ? 1080 : (_quality == '480p' ? 480 : 720), _overlayPosition.toLowerCase());
    } catch (_) {
      // Overlay refresh must never interrupt scoring or the broadcast.
    }
  }

  Widget _sectionTitle(String title, {Widget? trailing}) => Row(children: [Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)), if (trailing != null) trailing]);

  @override
  Widget build(BuildContext context) {
    final session = context.watch<AppController>().session;
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncOverlay(session));
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Live broadcast'), actions: [
        IconButton(tooltip: 'Switch camera', onPressed: Platform.isAndroid ? () => BroadcastService.switchCamera() : null, icon: const Icon(Icons.cameraswitch_rounded)),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        ClipRRect(borderRadius: BorderRadius.circular(18), child: AspectRatio(aspectRatio: 16 / 9, child: Platform.isAndroid && _permissionsReady
          ? const AndroidView(viewType: 'howzat/broadcast_preview', creationParams: {}, creationParamsCodec: StandardMessageCodec())
          : Container(color: Colors.black, alignment: Alignment.center, child: const Text('Live broadcast is currently supported on Android.', style: TextStyle(color: Colors.white))))),
        const SizedBox(height: 12),
        Row(children: [Icon(Icons.circle, size: 11, color: _status.startsWith('LIVE') ? Colors.red : cs.primary), const SizedBox(width: 8), Expanded(child: Text(_status, style: Theme.of(context).textTheme.titleSmall))]),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: cs.error))),
        const SizedBox(height: 18),
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _sectionTitle('Facebook Live', trailing: _fbAccount == null ? null : TextButton(onPressed: _fbBusy || _fbLiveSession != null ? null : _disconnectFacebook, child: const Text('Disconnect'))),
          const SizedBox(height: 6),
          if (_fbAccount == null) ...[
            const Text('Connect Facebook to choose your profile or a Page and create the Live post automatically.'),
            const SizedBox(height: 10),
            FilledButton.tonalIcon(onPressed: _fbBusy ? null : _connectFacebook, icon: const Icon(Icons.facebook), label: Text(_fbBusy ? 'Connecting…' : 'Connect Facebook')),
          ] else ...[
            Text('Connected as $_fbAccount', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 10),
            if (_fbDestinations.isEmpty)
              OutlinedButton.icon(onPressed: _fbBusy ? null : _refreshFacebookDestinations, icon: const Icon(Icons.refresh), label: const Text('Load profile and Pages'))
            else
              DropdownButtonFormField<FacebookLiveDestination>(
                value: _fbDestination,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Broadcast to'),
                items: _fbDestinations.map((d) => DropdownMenuItem(value: d, child: Text(d.name, overflow: TextOverflow.ellipsis))).toList(),
                onChanged: _fbBusy ? null : (d) => setState(() => _fbDestination = d),
              ),
            const SizedBox(height: 8),
            TextField(controller: _fbTitle, maxLength: 254, decoration: const InputDecoration(labelText: 'Live title')),
            TextField(controller: _fbDescription, maxLines: 2, decoration: const InputDecoration(labelText: 'Description')),
            if (_fbDestination?.isPage != true) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(value: _fbPrivacy, decoration: const InputDecoration(labelText: 'Profile audience'), items: const [
                DropdownMenuItem(value: 'EVERYONE', child: Text('Public')),
                DropdownMenuItem(value: 'ALL_FRIENDS', child: Text('Friends')),
                DropdownMenuItem(value: 'SELF', child: Text('Only me')),
              ], onChanged: (v) => setState(() => _fbPrivacy = v ?? 'EVERYONE')),
            ],
            const SizedBox(height: 10),
            SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _fbBusy || _busy || _fbLiveSession != null || _fbDestination == null ? null : _startFacebookLive, icon: const Icon(Icons.facebook), label: Text(_fbBusy ? 'Preparing Facebook Live…' : 'Go live on Facebook'))),
            TextButton.icon(onPressed: _fbBusy ? null : _refreshFacebookDestinations, icon: const Icon(Icons.refresh), label: const Text('Refresh Pages')),
          ],
          const SizedBox(height: 4),
          Text('Facebook may require a 60-day-old account and 100 followers. Publishing permissions and Meta app review/tester access may also be required.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ]))),
        const SizedBox(height: 12),
        _sectionTitle('Other streaming destinations'),
        const SizedBox(height: 8),
        TextField(controller: _server, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'RTMP / RTMPS server address', hintText: 'rtmps://…')),
        const SizedBox(height: 10),
        TextField(controller: _key, obscureText: !_showKey, decoration: InputDecoration(labelText: 'Stream key', suffixIcon: IconButton(onPressed: () => setState(() => _showKey = !_showKey), icon: Icon(_showKey ? Icons.visibility_off : Icons.visibility)))),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(value: _quality, decoration: const InputDecoration(labelText: 'Video quality'), items: const [
          DropdownMenuItem(value: '480p', child: Text('480p · saves data')),
          DropdownMenuItem(value: '720p', child: Text('720p · recommended')),
          DropdownMenuItem(value: '1080p', child: Text('1080p · needs a strong phone')),
        ], onChanged: _busy ? null : (v) async { if (v == null) return; setState(() => _quality = v); try { await BroadcastService.startPreview(v); await _syncOverlay(context.read<AppController>().session, force: true); } catch (_) {} }),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(child: FilledButton.icon(onPressed: _busy || _fbLiveSession != null ? null : _start, icon: const Icon(Icons.wifi_tethering_rounded), label: Text(_busy ? 'Please wait…' : 'Go live (RTMP)'))),
          const SizedBox(width: 10),
          OutlinedButton.icon(onPressed: _stop, icon: const Icon(Icons.stop_circle_outlined), label: const Text('Stop')),
        ]),
        const SizedBox(height: 18),
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Expanded(child: Text('Score overlay', style: Theme.of(context).textTheme.titleMedium)), IconButton(onPressed: () => setState(() => _overlayExpanded = !_overlayExpanded), icon: Icon(_overlayExpanded ? Icons.expand_less : Icons.tune))]),
          Text('Choose a broadcast look and control which score details appear.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          if (_overlayExpanded) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(value: _overlayPreset, decoration: const InputDecoration(labelText: 'Overlay style'), items: const [
              DropdownMenuItem(value: 'Classic', child: Text('Classic · Blue')),
              DropdownMenuItem(value: 'Stadium', child: Text('Stadium · Green')),
              DropdownMenuItem(value: 'World Cup', child: Text('World Cup · Gold')),
            ], onChanged: (v) async { if (v == null) return; setState(() => _overlayPreset = v); await _saveOverlayPrefs(); await _syncOverlay(session, force: true); }),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(value: _overlayMode, decoration: const InputDecoration(labelText: 'Overlay content'), items: const [
              DropdownMenuItem(value: 'Live score', child: Text('Live score bar')),
              DropdownMenuItem(value: 'Scorecard', child: Text('Compact scorecard')),
              DropdownMenuItem(value: 'Match summary', child: Text('Match summary')),
            ], onChanged: (v) async { if (v == null) return; setState(() => _overlayMode = v); await _saveOverlayPrefs(); await _syncOverlay(session, force: true); }),
            const SizedBox(height: 10),
            SegmentedButton<String>(segments: const [ButtonSegment(value: 'Top', label: Text('Top')), ButtonSegment(value: 'Bottom', label: Text('Bottom'))], selected: {_overlayPosition}, onSelectionChanged: (v) async { setState(() => _overlayPosition = v.first); await _saveOverlayPrefs(); await _syncOverlay(session, force: true); }),
            const SizedBox(height: 10),
            Row(children: [const Text('Overlay opacity'), Expanded(child: Slider(value: _overlayOpacity, min: .35, max: 1, onChanged: (v) => setState(() => _overlayOpacity = v), onChangeEnd: (_) async { await _saveOverlayPrefs(); await _syncOverlay(session, force: true); }))]),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show batters'), value: _showBatters, onChanged: (v) async { setState(() => _showBatters = v); await _saveOverlayPrefs(); await _syncOverlay(session, force: true); }),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show bowler'), value: _showBowler, onChanged: (v) async { setState(() => _showBowler = v); await _saveOverlayPrefs(); await _syncOverlay(session, force: true); }),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show this over'), value: _showOver, onChanged: (v) async { setState(() => _showOver = v); await _saveOverlayPrefs(); await _syncOverlay(session, force: true); }),
          ] else
            Text('$_overlayPreset · $_overlayPosition · ${(_overlayOpacity * 100).round()}% opacity', style: Theme.of(context).textTheme.bodySmall),
        ]))),
        const SizedBox(height: 12),
        Text('Your stream key is stored in encrypted device storage. Use RTMPS wherever the destination supports it. Facebook Live keys are created automatically and are not displayed in the form.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
      ]),
    );
  }
}
