import 'package:flutter/services.dart';

/// Bridge to the original app's native broadcast code (see MainActivity.kt).
class BroadcastService {
  static const MethodChannel _methods = MethodChannel('howzat/broadcast');
  static const EventChannel _events = EventChannel('howzat/broadcast_events');

  static Stream<Map<String, dynamic>> get events => _events.receiveBroadcastStream().map(
        (event) => Map<String, dynamic>.from(event as Map),
      );

  static Future<void> startPreview() => _methods.invokeMethod('startPreview');
  static Future<void> switchCamera() => _methods.invokeMethod('switchCamera');

  /// Returns why the server address or key was refused, or null when the stream is starting.
  static Future<String?> start(String server, String key) => _methods.invokeMethod<String>('start', {'server': server, 'key': key});
  static Future<void> stop() => _methods.invokeMethod('stop');
  static Future<void> dismissError() => _methods.invokeMethod('dismissError');
  static Future<void> clearNotice() => _methods.invokeMethod('clearNotice');
  static Future<void> setQuality(String name) => _methods.invokeMethod('setQuality', {'name': name});
  static Future<void> setOverlayMode(String name) => _methods.invokeMethod('setOverlayMode', {'name': name});
  static Future<void> updateSnapshot(Map<String, Object?>? snapshot, Map<String, String> logos) =>
      _methods.invokeMethod('updateSnapshot', {'snapshot': snapshot, 'logos': logos});

  static Future<GraphicsSettings> getSettings() => _settings('getSettings');
  static Future<GraphicsSettings> loadPreset(int slot) => _settings('loadPreset', {'slot': slot});
  static Future<GraphicsSettings> applyLayout(String name) => _settings('applyLayout', {'name': name});
  static Future<GraphicsSettings> applyGraphics(Map<String, Object?> values) => _settings('applyGraphics', {'values': values});
  static Future<GraphicsSettings> savePreset(int slot, Map<String, Object?> values) => _settings('savePreset', {'slot': slot, 'values': values});

  static Future<Uint8List?> renderPreview({
    required Map<String, Object?> snapshot,
    required Map<String, Object?> values,
    required String mode,
    String? previousMode,
    double progress = 1,
    String? groundPath,
  }) =>
      _methods.invokeMethod<Uint8List>('renderPreview', {
        'snapshot': snapshot,
        'values': values,
        'mode': mode,
        'previousMode': previousMode,
        'progress': progress,
        'ground': groundPath,
      });

  static Future<GraphicsSettings> _settings(String method, [Map<String, Object?>? args]) async {
    final map = await _methods.invokeMapMethod<String, Object?>(method, args);
    return GraphicsSettings(map ?? const {});
  }
}

/// The overlay settings and presets, which are stored on the Android side exactly as in the original app.
class GraphicsSettings {
  const GraphicsSettings(this._map);
  final Map<String, Object?> _map;

  Map<String, Object?> get values => Map<String, Object?>.from(_map['values'] as Map? ?? const {});
  int get activePresetSlot => _map['activePresetSlot'] as int? ?? 0;
  List<int> get savedSlots => (_map['savedSlots'] as List?)?.cast<int>() ?? const [];
  String get serverUrl => _map['serverUrl'] as String? ?? youtubeRtmps;
  String get platform => _map['platform'] as String? ?? 'YOUTUBE';
  String get quality => _map['quality'] as String? ?? 'P720';

  static const youtubeRtmps = 'rtmps://a.rtmps.youtube.com:443/live2';
  static const youtubeRtmp = 'rtmp://a.rtmp.youtube.com/live2';
  static const facebookRtmps = 'rtmps://live-api-s.facebook.com:443/rtmp';

  /// Slot 0 is Default, 1-3 are the user's own, 4-6 are built in.
  static const builtInNames = {4: 'Fox Sports', 5: 'Sky Sports', 6: 'World Cup'};
  static String presetName(int slot) => slot == 0 ? 'Default' : (builtInNames[slot] ?? 'Preset $slot');
  bool isAvailable(int slot) => slot == 0 || builtInNames.containsKey(slot) || savedSlots.contains(slot);
}
