import 'dart:async';
import 'dart:collection';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/geo_endpoint.dart';
import '../../data/models/masque_config.dart';
import '../../data/models/tunnel_settings.dart';
import '../../data/models/tunnel_status.dart';
import '../../data/models/v2ray_config.dart';
import '../../data/services/geo_service.dart';
import '../../data/services/psiphon_data.dart';
import '../../data/services/settings_store.dart';
import '../../data/services/tunnel_channel.dart';
import 'app_providers.dart';
import 'masque_providers.dart';

/// Label of the running core when it is not plain Aether (e.g.
/// "V2RAY · sing-box"), so the home screen badge tells the truth.
/// Null means the regular Aether session label applies.
final activeCoreLabelProvider = StateProvider<String?>((ref) => null);

class TunnelSettingsController extends StateNotifier<TunnelSettings> {
  TunnelSettingsController(this._store) : super(_store.readTunnelSettings());

  final SettingsStore _store;

  Future<void> update(TunnelSettings Function(TunnelSettings) transform) async {
    state = transform(state);
    await _store.writeTunnelSettings(state);
  }

  Future<void> reset() async {
    await _store.resetTunnelSettings();
    state = _store.readTunnelSettings();
  }

  Future<void> toggleBypassedApp(String packageName) async {
    final next = state.bypassedApps.toSet();
    if (!next.remove(packageName)) next.add(packageName);
    await update((s) => s.copyWith(bypassedApps: next));
  }
}

final tunnelSettingsProvider =
    StateNotifierProvider<TunnelSettingsController, TunnelSettings>((ref) {
      return TunnelSettingsController(ref.watch(settingsStoreProvider));
    });

final sessionSettingsProvider = StateProvider<TunnelSettings?>((ref) => null);

class GeoSnapshot {
  const GeoSnapshot({
    this.origin,
    this.exit,
    this.loadingExit = false,
    this.refreshing = false,
  });

  final GeoEndpoint? origin;
  final GeoEndpoint? exit;
  final bool loadingExit;
  final bool refreshing;

  GeoEndpoint? get active => exit ?? origin;

  GeoSnapshot copyWith({
    GeoEndpoint? origin,
    GeoEndpoint? exit,
    bool? loadingExit,
    bool? refreshing,
    bool clearExit = false,
  }) {
    return GeoSnapshot(
      origin: origin ?? this.origin,
      exit: clearExit ? null : (exit ?? this.exit),
      loadingExit: loadingExit ?? this.loadingExit,
      refreshing: refreshing ?? this.refreshing,
    );
  }
}

class GeoController extends StateNotifier<GeoSnapshot> {
  GeoController(this._geo) : super(const GeoSnapshot()) {
    refreshOrigin();
  }

  final GeoService _geo;
  int _generation = 0;

  static const int _exitAttempts = 3;
  static const Duration _exitRetryDelay = Duration(seconds: 5);

  Future<void> refreshOrigin() async {
    final endpoint = await _geo.lookupDirect();
    if (!mounted || endpoint == null) return;
    state = state.copyWith(origin: endpoint);
  }

  Future<void> resolveExit(int httpProxyPort) async {
    final generation = ++_generation;
    state = state.copyWith(loadingExit: true, clearExit: true);

    for (var attempt = 0; attempt < _exitAttempts; attempt++) {
      final endpoint = await _geo.lookupThroughProxy(httpProxyPort);
      if (!mounted || generation != _generation) return;

      if (endpoint != null) {
        state = GeoSnapshot(
          origin: state.origin,
          exit: endpoint,
          loadingExit: false,
        );
        return;
      }

      if (attempt == _exitAttempts - 1) break;
      await Future<void>.delayed(_exitRetryDelay);
      if (!mounted || generation != _generation) return;
    }

    state = GeoSnapshot(origin: state.origin, loadingExit: false);
  }

  Future<void> refreshAll({
    required int httpProxyPort,
    required bool tunnelActive,
  }) async {
    if (state.refreshing) return;
    state = state.copyWith(refreshing: true);

    await refreshOrigin();
    if (tunnelActive) {
      await resolveExit(httpProxyPort);
    }

    if (!mounted) return;
    state = state.copyWith(refreshing: false);
  }

  void clearExit() {
    _generation++;
    state = state.copyWith(loadingExit: false, clearExit: true);
  }
}

final geoProvider = StateNotifierProvider<GeoController, GeoSnapshot>((ref) {
  return GeoController(ref.watch(geoServiceProvider));
});

class TunnelController extends StateNotifier<TunnelStatus> {
  TunnelController(this._ref, this._channel) : super(TunnelStatus.initial) {
    _subscription = _channel.statusStream.listen(_onStatus);
    _logSubscription = _channel.logStream.listen(_onLog);
    _syncInitialStatus();
  }

  static final RegExp _noEchKey = RegExp(
    r'ECH is on but there is no ECH key to offer',
  );

  final Ref _ref;
  final TunnelChannel _channel;
  StreamSubscription<TunnelStatus>? _subscription;
  StreamSubscription<String>? _logSubscription;
  Timer? _ticker;
  bool _connecting = false;

  void _onLog(String line) {
    if (_noEchKey.hasMatch(line)) {
      _ref.read(echKeyMissingProvider.notifier).state = true;
    }
    final regions = PsiphonServerList.reportedRegions(line);
    if (regions != null) {
      unawaited(_ref.read(psiphonRegionsProvider.notifier).remember(regions));
    }
  }

  Future<void> _syncInitialStatus() async {
    try {
      _onStatus(await _channel.currentStatus());
    } catch (_) {}
  }

  void _onStatus(TunnelStatus status) {
    final previous = state;
    state = status;

    if (status.stage == TunnelStage.connected &&
        previous.stage != TunnelStage.connected) {
      _startTicker();
      final port = _ref.read(tunnelSettingsProvider).httpProxyPort;
      _ref.read(geoProvider.notifier).resolveExit(port);
    }

    if (status.stage != TunnelStage.connected &&
        previous.stage == TunnelStage.connected) {
      _stopTicker();
      _ref.read(geoProvider.notifier).clearExit();
    }

    if (status.stage.isIdle) {
      _stopTicker();
      _ref.read(geoProvider.notifier).clearExit();
      _ref.read(activeCoreLabelProvider.notifier).state = null;
      if (previous.stage.isActive || previous.stage.isBusy) {
        _ref.read(sessionSettingsProvider.notifier).state = null;
      }
    }
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      state = state.copyWith();
    });
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  /// Applies an active user MASQUE profile over the tunnel settings:
  /// protocol/transport/endpoint/SNI come from the profile, everything
  /// else stays as configured.
  TunnelSettings _withMasqueProfile(
    TunnelSettings settings,
    MasqueProfile profile,
  ) {
    return settings.copyWith(
      protocol: CoreProtocol.masque,
      transport: profile.usesHttp2
          ? MasqueTransport.http2
          : MasqueTransport.http3,
      endpoint: profile.usesHttp2 ? settings.endpoint : profile.endpoint,
      h2Endpoint: profile.usesHttp2 ? profile.endpoint : settings.h2Endpoint,
      masqueSni: profile.sni.isNotEmpty ? profile.sni : settings.masqueSni,
    );
  }

  Future<bool> connect() async {
    if (_connecting) return false;
    _connecting = true;

    try {
      final profile = _ref.read(masqueProvider).active;
      var settings = _ref.read(tunnelSettingsProvider);
      if (profile != null) settings = _withMasqueProfile(settings, profile);

      if (!settings.proxyOnly) {
        final granted = await _channel.prepare();
        if (!granted) return false;
      }

      _ref.read(sessionSettingsProvider.notifier).state = settings;
      _ref.read(activeCoreLabelProvider.notifier).state = profile == null
          ? null
          : 'MASQUE ${profile.usesHttp2 ? 'H2' : 'H3'} · ${profile.name}';
      _ref.read(echKeyMissingProvider.notifier).state = false;
      state = state.copyWith(stage: TunnelStage.connecting, clearMessage: true);
      final entries = settings.usesPsiphon && settings.psiphonBundledList
          ? await _ref.read(psiphonDataProvider).serverEntries()
          : null;
      await _channel.connect(
        settings,
        psiphonServerEntries: entries,
        masqueIdentityToml: profile?.identityToml,
      );

      unawaited(_channel.requestNotifications());
      return true;
    } finally {
      _connecting = false;
    }
  }

  /// Connects with a V2Ray config through the sing-box core. sing-box
  /// serves the same local SOCKS/HTTP ports as Aether, so the tun
  /// routing, split tunnel and DNS settings apply unchanged. Starting
  /// this replaces any running Aether session (one VPN at a time).
  Future<bool> connectSingBox(
    V2rayConfig config, {
    String sniOverride = '',
    String fingerprintOverride = '',
  }) async {
    if (_connecting) return false;
    _connecting = true;

    try {
      final settings = _ref.read(tunnelSettingsProvider);

      if (!settings.proxyOnly) {
        final granted = await _channel.prepare();
        if (!granted) return false;
      }

      final dns = settings.dnsPrimary.trim();
      final configJson = config.singBoxConfigJson(
        socksPort: settings.socksPort,
        httpPort: settings.httpProxyPort,
        sniOverride: sniOverride.isEmpty ? null : sniOverride,
        fingerprintOverride: fingerprintOverride.isEmpty
            ? null
            : fingerprintOverride,
        dnsServer: _isIpLiteral(dns) ? dns : '1.1.1.1',
      );

      _ref.read(sessionSettingsProvider.notifier).state = settings;
      _ref.read(activeCoreLabelProvider.notifier).state =
          'V2RAY · ${config.name}';
      _ref.read(echKeyMissingProvider.notifier).state = false;
      state = state.copyWith(stage: TunnelStage.connecting, clearMessage: true);
      await _channel.connect(
        settings,
        singBoxConfigJson: configJson,
        singBoxLabel: 'V2RAY · ${config.name}',
      );

      unawaited(_channel.requestNotifications());
      return true;
    } finally {
      _connecting = false;
    }
  }

  static bool _isIpLiteral(String value) =>
      RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(value) ||
      (value.contains(':') && RegExp(r'^[0-9a-fA-F:]+$').hasMatch(value));

  Future<void> disconnect() async {
    state = state.copyWith(
      stage: TunnelStage.disconnecting,
      clearMessage: true,
    );
    await _channel.disconnect();
  }

  Future<bool> toggle() async {
    if (state.stage.isActive || state.stage.isBusy) {
      await disconnect();
      return true;
    }
    return connect();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _logSubscription?.cancel();
    _stopTicker();
    super.dispose();
  }
}

final echKeyMissingProvider = StateProvider<bool>((ref) => false);

class PsiphonRegionsController extends StateNotifier<Set<String>> {
  PsiphonRegionsController(this._store, this._data)
    : _reported = _store.readPsiphonRegions(),
      super(SplayTreeSet<String>.of(_store.readPsiphonRegions())) {
    unawaited(_loadBundled());
  }

  final SettingsStore _store;
  final PsiphonData _data;
  Set<String> _reported;
  Set<String> _bundled = const <String>{};

  Future<void> _loadBundled() async {
    final regions = await _data.bundledRegions();
    if (!mounted) return;
    _bundled = regions;
    _publish();
  }

  Future<void> remember(List<String> regions) async {
    _reported = regions.where(PsiphonServerList.isCountryCode).toSet();
    _publish();
    await _store.writePsiphonRegions(_reported);
  }

  Future<void> forget() async {
    _reported = <String>{};
    _publish();
    await _store.writePsiphonRegions(_reported);
  }

  void _publish() {
    if (!mounted) return;
    state = SplayTreeSet<String>.of(<String>{..._reported, ..._bundled});
  }
}

final psiphonRegionsProvider =
    StateNotifierProvider<PsiphonRegionsController, Set<String>>((ref) {
      return PsiphonRegionsController(
        ref.watch(settingsStoreProvider),
        ref.watch(psiphonDataProvider),
      );
    });

final tunnelProvider = StateNotifierProvider<TunnelController, TunnelStatus>((
  ref,
) {
  return TunnelController(ref, ref.watch(tunnelChannelProvider));
});

final tunnelLogsProvider = StreamProvider<String>((ref) {
  return ref.watch(tunnelChannelProvider).logStream;
});

class LoginCodeRequest {
  const LoginCodeRequest({required this.email, required this.attempt});

  final String email;
  final int attempt;

  bool get isRetry => attempt > 1;
}

class LoginCodeController extends StateNotifier<LoginCodeRequest?> {
  LoginCodeController(this._channel) : super(null) {
    _subscription = _channel.logStream.listen(_onLine);
  }

  static final RegExp _marker = RegExp(
    r'login-code-needed\s+attempt=(\d+)\s+email=(\S+)',
  );

  final TunnelChannel _channel;
  StreamSubscription<String>? _subscription;

  void _onLine(String line) {
    final match = _marker.firstMatch(line);
    if (match == null) return;

    state = LoginCodeRequest(
      email: match.group(2) ?? '',
      attempt: int.tryParse(match.group(1) ?? '') ?? 1,
    );
  }

  Future<bool> submit(String code) async {
    final accepted = await _channel.submitLoginCode(code);
    if (accepted && mounted) state = null;
    return accepted;
  }

  void dismiss() {
    if (mounted) state = null;
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

final loginCodeProvider =
    StateNotifierProvider<LoginCodeController, LoginCodeRequest?>((ref) {
      return LoginCodeController(ref.watch(tunnelChannelProvider));
    });

final tunnelCapabilityProvider = FutureProvider<TunnelCapability>((ref) {
  return ref.watch(tunnelChannelProvider).capability();
});
