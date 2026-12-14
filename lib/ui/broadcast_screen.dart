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
  StreamSubscription<Map<String, dynamic>>? _events;
  String _quality = '720p';
  String _status = 'Ready';
  String? _error;
  bool _busy = false;
  bool _showKey = false;
  bool _permissionsReady = false;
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
    _key.text = await _secure.read(key: 'broadcast_stream_key') ?? '';
    if (mounted) {
      setState(() {});
      if (Platform.isAndroid && _permissionsReady) {
        try { await BroadcastService.startPreview(_quality); } catch (_) {}
      }
    }
  }

  @override
  void dispose() {
    _events?.cancel();
    _server.dispose();
    _key.dispose();
    if (Platform.isAndroid) {
      SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    }
    super.dispose();
  }

  Future<void> _start() async {
    if (!Platform.isAndroid) return;
    if (!_permissionsReady) { setState(() => _error = 'Grant camera and microphone permissions in Android settings to broadcast.'); return; }
    if (_server.text.trim().isEmpty || _key.text.trim().isEmpty) {
      setState(() => _error = 'Enter the RTMP server address and stream key.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('broadcast_server', _server.text.trim());
      await prefs.setString('broadcast_quality', _quality);
      await _secure.write(key: 'broadcast_stream_key', value: _key.text.trim());
      await BroadcastService.start(serverUrl: _server.text.trim(), streamKey: _key.text.trim(), quality: _quality);
      if (mounted) setState(() => _status = 'Connecting…');
    } on PlatformException catch (e) {
      if (mounted) setState(() => _error = e.message ?? 'Could not start the stream.');
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not start the stream: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop() async {
    try { await BroadcastService.stop(); if (mounted) setState(() => _status = 'Stopped'); }
    catch (e) { if (mounted) setState(() => _error = 'Could not stop stream: $e'); }
  }

  Future<void> _syncOverlay(MatchSession? session) async {
    if (!Platform.isAndroid || session == null || identical(session, _lastOverlaySession)) return;
    _lastOverlaySession = session;
    try {
      final record = session.currentInnings;
      final state = record.state;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, 1280, 150));
      final bg = Paint()..color = const Color(0xE90B1712);
      canvas.drawRect(const Rect.fromLTWH(0, 0, 1280, 150), bg);
      final accent = Paint()..color = const Color(0xFF3DDC84);
      canvas.drawRect(const Rect.fromLTWH(0, 0, 10, 150), accent);
      void draw(String text, double x, double y, double size, Color color, {bool bold = false}) {
        final tp = TextPainter(
          text: TextSpan(text: text, style: TextStyle(fontFamily: 'sans-serif', fontSize: size, color: color, fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: 1180 - x);
        tp.paint(canvas, Offset(x, y));
      }
      draw(record.setup.battingTeam.name.toUpperCase(), 42, 18, 30, const Color(0xFF9FB3A8), bold: true);
      draw('${state.totalRuns}/${state.wickets}', 42, 55, 52, Colors.white, bold: true);
      draw('${state.oversText} OVERS', 360, 73, 27, const Color(0xFFF5C451), bold: true);
      final striker = record.setup.battingTeam.playerById(state.strikerId ?? -1)?.name ?? '';
      final nonStriker = record.setup.battingTeam.playerById(state.nonStrikerId ?? -1)?.name ?? '';
      draw([striker, nonStriker].where((s) => s.isNotEmpty).join('  •  '), 600, 58, 26, Colors.white);
      draw('HOWZAT', 1090, 18, 22, const Color(0xFF3DDC84), bold: true);
      final picture = recorder.endRecording();
      final image = await picture.toImage(1280, 150);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      if (data != null) await BroadcastService.setOverlay(base64Encode(data.buffer.asUint8List()), _quality == '1080p' ? 1080 : (_quality == '480p' ? 480 : 720));
    } catch (_) {
      // Overlay refresh must never interrupt scoring or the broadcast.
    }
  }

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
        Text('Streaming destination', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(controller: _server, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'RTMP / RTMPS server address', hintText: 'rtmps://…')),
        const SizedBox(height: 10),
        TextField(controller: _key, obscureText: !_showKey, decoration: InputDecoration(labelText: 'Stream key', suffixIcon: IconButton(onPressed: () => setState(() => _showKey = !_showKey), icon: Icon(_showKey ? Icons.visibility_off : Icons.visibility)))),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(value: _quality, decoration: const InputDecoration(labelText: 'Video quality'), items: const [
          DropdownMenuItem(value: '480p', child: Text('480p · saves data')),
          DropdownMenuItem(value: '720p', child: Text('720p · recommended')),
          DropdownMenuItem(value: '1080p', child: Text('1080p · needs a strong phone')),
        ], onChanged: _busy ? null : (v) async { if (v == null) return; setState(() => _quality = v); try { await BroadcastService.startPreview(v); } catch (_) {} }),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(child: FilledButton.icon(onPressed: _busy ? null : _start, icon: const Icon(Icons.wifi_tethering_rounded), label: Text(_busy ? 'Please wait…' : 'Go live'))),
          const SizedBox(width: 10),
          OutlinedButton.icon(onPressed: _stop, icon: const Icon(Icons.stop_circle_outlined), label: const Text('Stop')),
        ]),
        const SizedBox(height: 12),
        Text('Your stream key is stored in encrypted device storage and is never shown in logs. Use the stream key supplied by YouTube, Facebook Live Producer, or another RTMP provider.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
      ]),
    );
  }
}
