import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/fake_gps.dart';

/// Outcome of a mock-location call to the Android side.
enum FakeGpsResult {
  ok,

  /// Oblivion is not selected as the mock location app in Developer
  /// options (Android throws SecurityException from addTestProvider).
  notSelected,

  /// Fine/coarse location permission is missing.
  noPermission,

  /// Not Android, or the platform side is unavailable.
  unsupported,

  /// Anything else; see [FakeGpsStatus.message].
  error,
}

class FakeGpsStatus {
  const FakeGpsStatus(this.result, {this.running = false, this.message});

  final FakeGpsResult result;
  final bool running;
  final String? message;

  bool get ok => result == FakeGpsResult.ok;
}

/// Talks to MockLocationManager (Kotlin) over the existing tunnel method
/// channel. Android-only: on other platforms every call reports
/// [FakeGpsResult.unsupported] instead of pretending to work.
class FakeGpsChannel {
  FakeGpsChannel._();

  static final FakeGpsChannel instance = FakeGpsChannel._();

  static const MethodChannel _methods = MethodChannel(
    'org.bepass.oblivion/tunnel',
  );

  static bool get isSupported => !kIsWeb && Platform.isAndroid;

  Future<FakeGpsStatus> start(FakeGpsCoords coords) async {
    if (!isSupported) return const FakeGpsStatus(FakeGpsResult.unsupported);
    try {
      final raw = await _methods.invokeMethod<Map<dynamic, dynamic>>(
        'fakeGpsStart',
        <String, dynamic>{
          'latitude': coords.latitude,
          'longitude': coords.longitude,
        },
      );
      return _parse(raw);
    } on PlatformException catch (e) {
      return FakeGpsStatus(FakeGpsResult.error, message: e.message);
    } on MissingPluginException {
      return const FakeGpsStatus(FakeGpsResult.unsupported);
    }
  }

  Future<FakeGpsStatus> stop() async {
    if (!isSupported) return const FakeGpsStatus(FakeGpsResult.unsupported);
    try {
      final raw = await _methods.invokeMethod<Map<dynamic, dynamic>>(
        'fakeGpsStop',
      );
      return _parse(raw);
    } on PlatformException catch (e) {
      return FakeGpsStatus(FakeGpsResult.error, message: e.message);
    } on MissingPluginException {
      return const FakeGpsStatus(FakeGpsResult.unsupported);
    }
  }

  Future<FakeGpsStatus> status() async {
    if (!isSupported) return const FakeGpsStatus(FakeGpsResult.unsupported);
    try {
      final raw = await _methods.invokeMethod<Map<dynamic, dynamic>>(
        'fakeGpsStatus',
      );
      return _parse(raw);
    } on PlatformException catch (e) {
      return FakeGpsStatus(FakeGpsResult.error, message: e.message);
    } on MissingPluginException {
      return const FakeGpsStatus(FakeGpsResult.unsupported);
    }
  }

  /// Asks for ACCESS_FINE_LOCATION; true when granted (or not needed).
  Future<bool> requestLocationPermission() async {
    if (!isSupported) return false;
    try {
      return await _methods.invokeMethod<bool>('requestLocationPermission') ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static FakeGpsStatus _parse(Map<dynamic, dynamic>? raw) {
    if (raw == null) return const FakeGpsStatus(FakeGpsResult.error);
    final running = raw['running'] == true;
    final message = raw['message'] as String?;
    switch (raw['error'] as String?) {
      case null:
        return FakeGpsStatus(
          FakeGpsResult.ok,
          running: running,
          message: message,
        );
      case 'not_selected':
        return FakeGpsStatus(
          FakeGpsResult.notSelected,
          running: running,
          message: message,
        );
      case 'no_permission':
        return FakeGpsStatus(
          FakeGpsResult.noPermission,
          running: running,
          message: message,
        );
      default:
        return FakeGpsStatus(
          FakeGpsResult.error,
          running: running,
          message: message,
        );
    }
  }
}
