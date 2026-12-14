import 'dart:async';
import 'package:flutter/services.dart';

/// Android bridge to the native RootEncoder camera/RTMP engine.
class BroadcastService {
  static const MethodChannel _methods = MethodChannel('howzat/broadcast');
  static const EventChannel _events = EventChannel('howzat/broadcast_events');
  static Stream<Map<String, dynamic>> get events => _events.receiveBroadcastStream().map(
        (event) => Map<String, dynamic>.from(event as Map),
      );

  static Future<void> startPreview(String quality) async {
    await _methods.invokeMethod('startPreview', {'quality': quality});
  }

  static Future<void> start({required String serverUrl, required String streamKey, required String quality}) async {
    await _methods.invokeMethod('startStream', {
      'serverUrl': serverUrl,
      'streamKey': streamKey,
      'quality': quality,
    });
  }

  static Future<void> stop() => _methods.invokeMethod('stopStream');
  static Future<void> switchCamera() => _methods.invokeMethod('switchCamera');
  static Future<void> setOverlay(String pngBase64, int streamHeight, String position) => _methods.invokeMethod('setOverlay', {
        'png': pngBase64,
        'streamHeight': streamHeight,
        'position': position,
      });
}
