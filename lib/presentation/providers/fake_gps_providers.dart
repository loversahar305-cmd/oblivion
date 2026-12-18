import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/fake_gps.dart';
import '../../data/services/fake_gps_channel.dart';
import '../../data/services/settings_store.dart';
import 'app_providers.dart';

class FakeGpsState {
  const FakeGpsState({
    this.enabled = false,
    this.coords,
    this.running = false,
    this.busy = false,
    this.lastResult,
    this.lastMessage,
  });

  /// The user's switch position, persisted across launches.
  final bool enabled;

  /// Coordinates the mock location is (or will be) set to.
  final FakeGpsCoords? coords;

  /// Whether the Android test providers are actually running.
  final bool running;

  final bool busy;

  /// Result of the last start attempt, for showing guidance in the UI.
  final FakeGpsResult? lastResult;
  final String? lastMessage;

  FakeGpsState copyWith({
    bool? enabled,
    FakeGpsCoords? coords,
    bool? running,
    bool? busy,
    FakeGpsResult? lastResult,
    String? lastMessage,
    bool clearResult = false,
  }) {
    return FakeGpsState(
      enabled: enabled ?? this.enabled,
      coords: coords ?? this.coords,
      running: running ?? this.running,
      busy: busy ?? this.busy,
      lastResult: clearResult ? null : (lastResult ?? this.lastResult),
      lastMessage: clearResult ? null : (lastMessage ?? this.lastMessage),
    );
  }
}

class FakeGpsController extends StateNotifier<FakeGpsState> {
  FakeGpsController(this._store, this._channel)
    : super(
        FakeGpsState(
          enabled: _store.readFakeGpsEnabled(),
          coords: _store.readFakeGpsCoords(),
        ),
      ) {
    // Re-apply on app launch when the switch was left on. Mock providers
    // die with the process, so without this the location would silently
    // go back to the real one.
    if (state.enabled && state.coords != null) {
      unawaited(_start(state.coords!));
    }
  }

  final SettingsStore _store;
  final FakeGpsChannel _channel;

  /// Turns Fake GPS on/off. Returns the platform result so the UI can
  /// show the right guidance; the switch stays on even when starting
  /// fails (e.g. mock app not selected yet) so it applies once fixed.
  Future<FakeGpsResult> setEnabled(bool enabled) async {
    state = state.copyWith(enabled: enabled, clearResult: true);
    await _store.writeFakeGps(enabled: enabled, coords: state.coords);
    if (!enabled) {
      final status = await _channel.stop();
      if (mounted) {
        state = state.copyWith(running: false, lastResult: status.result);
      }
      return status.result;
    }
    final coords = state.coords;
    if (coords == null) return FakeGpsResult.error;
    return _start(coords);
  }

  /// Saves new coordinates and applies them immediately when enabled.
  Future<FakeGpsResult?> setCoords(FakeGpsCoords coords) async {
    state = state.copyWith(coords: coords, clearResult: true);
    await _store.writeFakeGps(enabled: state.enabled, coords: coords);
    if (!state.enabled) return null;
    return _start(coords);
  }

  Future<FakeGpsResult> _start(FakeGpsCoords coords) async {
    if (mounted) state = state.copyWith(busy: true);
    var status = await _channel.start(coords);
    if (status.result == FakeGpsResult.noPermission) {
      final granted = await _channel.requestLocationPermission();
      if (granted) status = await _channel.start(coords);
    }
    if (mounted) {
      state = state.copyWith(
        busy: false,
        running: status.running,
        lastResult: status.result,
        lastMessage: status.message,
      );
    }
    return status.result;
  }
}

final fakeGpsProvider = StateNotifierProvider<FakeGpsController, FakeGpsState>((
  ref,
) {
  return FakeGpsController(
    ref.watch(settingsStoreProvider),
    FakeGpsChannel.instance,
  );
});
