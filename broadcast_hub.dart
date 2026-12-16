import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../domain/session.dart';
import '../state/app_controller.dart';
import 'broadcast_service.dart';
import 'facebook_live_service.dart';
import 'overlay_snapshot.dart';

/// Where the broadcast is right now, as reported by the Android side.
class BroadcastStatus {
  const BroadcastStatus({
    this.state = 'idle',
    this.error,
    this.detail,
    this.reconnecting = false,
    this.liveSince,
    this.notice,
    this.quality = 'P720',
    this.overlayMode = 'LIVE_SCORE',
  });

  factory BroadcastStatus.fromMap(Map<String, dynamic> m) => BroadcastStatus(
        state: m['state'] as String? ?? 'idle',
        error: m['error'] as String?,
        detail: m['detail'] as String?,
        reconnecting: m['reconnecting'] as bool? ?? false,
        liveSince: m['liveSince'] as int?,
        notice: m['notice'] as String?,
        quality: m['quality'] as String? ?? 'P720',
        overlayMode: m['overlayMode'] as String? ?? 'LIVE_SCORE',
      );

  final String state, quality, overlayMode;
  final String? error, detail, notice;
  final bool reconnecting;
  final int? liveSince;

  bool get isActive => state == 'preparing' || state == 'connecting' || state == 'live' || state == 'stopping';
  bool get isFailed => state == 'failed';
}

/// Lives as long as the app. It keeps the score graphic up to date on every screen while live,
/// so leaving the broadcast screen never stops or freezes a running stream.
class BroadcastHub extends ChangeNotifier {
  BroadcastHub(this.app) {
    if (!Platform.isAndroid) return;
    _events = BroadcastService.events.listen(_onStatus, onError: (_) {});
    app.addListener(_onApp);
  }

  final AppController app;
  BroadcastStatus status = const BroadcastStatus();
  StreamSubscription<Map<String, dynamic>>? _events;
  MatchSession? _sent;
  int _screens = 0;
  FacebookLiveSession? _facebook;
  String? _commandBusy;

  bool get isActive => status.isActive;

  void screenOpened() {
    _screens++;
    pushSnapshot(force: true);
    _applyRemoteCommand();
  }

  void screenClosed() => _screens--;

  /// Starts the stream. Returns why it was refused, or null.
  Future<String?> start(String server, String key, {FacebookLiveSession? facebook}) async {
    pushSnapshot(force: true);
    final problem = await BroadcastService.start(server, key);
    if (problem != null) {
      if (facebook != null) _endFacebook(facebook);
      return problem;
    }
    _facebook = facebook;
    _endFacebookIfOver();
    return null;
  }

  void pushSnapshot({bool force = false}) {
    if (!Platform.isAndroid || (!isActive && _screens == 0)) return;
    final session = app.session;
    if (session == null || (!force && identical(session, _sent))) return;
    _sent = session;
    final logos = <String, String>{};
    for (final team in app.teams) {
      final file = app.images.teamLogo(team.id);
      if (file != null) logos[team.name] = file.path;
    }
    BroadcastService.updateSnapshot(buildOverlaySnapshot(session), logos).catchError((_) {});
  }

  void _onStatus(Map<String, dynamic> event) {
    status = BroadcastStatus.fromMap(event);
    _endFacebookIfOver();
    notifyListeners();
  }

  /// When the broadcast ends or fails, tell Facebook so the post becomes a normal video at once.
  void _endFacebookIfOver() {
    final live = _facebook;
    if (live == null || (status.state != 'idle' && !status.isFailed)) return;
    _facebook = null;
    _endFacebook(live);
  }

  void _endFacebook(FacebookLiveSession live) => FacebookLiveService.instance.endLive(live).catchError((_) {});

  void _onApp() {
    // No match open means nothing to broadcast.
    if (app.session == null) {
      _sent = null;
      if (isActive) BroadcastService.stop().catchError((_) {});
      return;
    }
    pushSnapshot();
    _applyRemoteCommand();
  }

  /// Commands from the second scorer: graphics, presets and overlay mode only. Applied while the
  /// camera phone is on the broadcast screen.
  Future<void> _applyRemoteCommand() async {
    final command = app.pendingBroadcastCommand;
    if (_screens == 0 || command == null) return;
    final id = command['id'];
    if (id is! String || id == _commandBusy) return;
    _commandBusy = id;
    final payload = command['payload'] is Map ? Map<String, Object?>.from(command['payload'] as Map) : <String, Object?>{};
    try {
      switch (command['type']) {
        case 'preset':
          final slot = payload['slot'];
          if (slot is num && (await BroadcastService.getSettings()).isAvailable(slot.toInt())) {
            await BroadcastService.loadPreset(slot.toInt());
          }
        case 'overlay_mode':
          final mode = payload['mode'];
          if (mode is String) await BroadcastService.setOverlayMode(mode);
        case 'graphics':
          await BroadcastService.applyGraphics(payload);
      }
    } catch (_) {
      // A bad remote command must never disturb the broadcast.
    }
    app.consumeRemoteBroadcastCommand(id);
    notifyListeners();
  }

  @override
  void dispose() {
    _events?.cancel();
    app.removeListener(_onApp);
    super.dispose();
  }
}
