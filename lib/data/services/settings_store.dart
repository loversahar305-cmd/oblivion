import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/fake_gps.dart';
import '../models/masque_config.dart';
import '../models/tunnel_settings.dart';
import 'psiphon_data.dart';

const List<String> supportedLocaleCodes = <String>['en', 'fa'];

const String fallbackLocaleCode = 'en';

String resolveDeviceLocaleCode() {
  for (final locale in PlatformDispatcher.instance.locales) {
    final code = locale.languageCode.toLowerCase();
    if (supportedLocaleCodes.contains(code)) return code;
  }
  return fallbackLocaleCode;
}

class AppPreferences {
  const AppPreferences({
    this.themeMode = ThemeMode.dark,
    this.localeCode = fallbackLocaleCode,
    this.introSeen = false,
    this.devNoteSeen = false,
  });

  final ThemeMode themeMode;
  final String localeCode;
  final bool introSeen;
  final bool devNoteSeen;

  Locale get locale => Locale(localeCode);

  AppPreferences copyWith({
    ThemeMode? themeMode,
    String? localeCode,
    bool? introSeen,
    bool? devNoteSeen,
  }) {
    return AppPreferences(
      themeMode: themeMode ?? this.themeMode,
      localeCode: localeCode ?? this.localeCode,
      introSeen: introSeen ?? this.introSeen,
      devNoteSeen: devNoteSeen ?? this.devNoteSeen,
    );
  }
}

class SettingsStore {
  SettingsStore(this._prefs);

  final SharedPreferences _prefs;

  static Future<SettingsStore> open() async =>
      SettingsStore(await SharedPreferences.getInstance());

  static const String _prefix = 'core.';
  static const List<String> _coreKeys = <String>[
    'psiphon',
    'tor',
    'psiphonCountry',
    'psiphonMode',
    'psiphonCdnIps',
    'psiphonCdnSni',
    'psiphonCdnSets',
    'psiphonConduitPeers',
    'psiphonRejectCensoredPeers',
    'psiphonBundledList',
    'torRelays',
    'torBridges',
    'torBridgeLines',
    'exitLoc',
    'protocol',
    'transport',
    'scanMode',
    'obfuscation',
    'ipVersion',
    'logLevel',
    'perfProfile',
    'echMode',
    'splitTunnelMode',
    'bypassedApps',
    'endpoint',
    'wgEndpoint',
    'h2Endpoint',
    'wiwOuter',
    'wiwInner',
    'goolPeer',
    'mimInner',
    'masqueSni',
    'echDns',
    'echDomain',
    'tlsGroups',
    'tlsFingerprint',
    'tlsCiphers',
    'grease',
    'apiAddress',
    'socksPort',
    'allowLan',
    'routingMode',
    'tunnelInterface',
    'tunnelMtu',
    'coreMtu',
    'pathMtu',
    'overrideDns',
    'dnsPrimary',
    'dnsSecondary',
    'fragment',
    'fragmentSize',
    'fragmentDelay',
    'quickReconnect',
    'fastFirstConnect',
    'dataCheck',
    'validateSeconds',
    'reconnectSeconds',
    'wgKeepalive',
    'wgProfileRetry',
    'routeBlock',
    'routeDirect',
    'team',
    'accessToken',
    'accessId',
    'accessSecret',
    'accessEmail',
    'gatewayProxy',
  ];

  static const _kThemeMode = 'app.themeMode';
  static const _kLocale = 'app.locale';
  static const _kIntroSeen = 'app.introSeen';
  static const _kDevNoteSeen = 'app.devNoteSeen';
  static const _kPsiphonRegions = 'psiphon.regions';
  static const _kV2rayLinks = 'v2ray.links';
  static const _kV2raySelected = 'v2ray.selected';
  static const _kV2raySniOverride = 'v2ray.sniOverride';
  static const _kV2rayFingerprint = 'v2ray.fingerprintOverride';
  static const _kFakeGpsEnabled = 'fakeGps.enabled';
  static const _kFakeGpsLatitude = 'fakeGps.latitude';
  static const _kFakeGpsLongitude = 'fakeGps.longitude';
  static const _kFakeGpsLabel = 'fakeGps.label';
  static const _kSniCustom = 'sniManager.custom';
  static const _kSniDisabled = 'sniManager.disabled';
  static const _kSniActive = 'sniManager.active';
  static const _kMasqueProfiles = 'masque.profiles';
  static const _kMasqueSelected = 'masque.selected';

  Map<String, Object>? _stored;

  String? _string(String key) => _prefs.getString('$_prefix$key');

  static const String _legacyTorModeKey = 'torMode';
  static const String _legacyCoreKey = 'core';
  static const String _defaultsKey = 'defaults';
  static const int _currentDefaults = 2;

  void _forgetOldDefaults() {
    if ((_prefs.getInt('$_prefix$_defaultsKey') ?? 1) >= _currentDefaults) {
      return;
    }
    if (_prefs.getInt('${_prefix}tunnelMtu') == 8500) {
      unawaited(_prefs.remove('${_prefix}tunnelMtu'));
    }
    if (_string('ipVersion') == IpVersion.v4.wire) {
      unawaited(_prefs.remove('${_prefix}ipVersion'));
    }
    unawaited(_prefs.setInt('$_prefix$_defaultsKey', _currentDefaults));
  }

  (CarrierMode, CarrierMode) _carriers() {
    final legacyTorMode = _string(_legacyTorModeKey);
    final legacyCore = _string(_legacyCoreKey);
    if (legacyTorMode == null && legacyCore == null) {
      return (
        CarrierMode.fromWire(_string('psiphon')),
        CarrierMode.fromWire(_string('tor')),
      );
    }

    final (psiphon, tor) = CarrierMode.fromLegacyCore(
      legacyCore,
      legacyTorMode,
    );
    unawaited(_prefs.setString('${_prefix}psiphon', psiphon.wire));
    unawaited(_prefs.setString('${_prefix}tor', tor.wire));
    unawaited(_prefs.remove('$_prefix$_legacyCoreKey'));
    unawaited(_prefs.remove('$_prefix$_legacyTorModeKey'));
    return (psiphon, tor);
  }

  TunnelSettings readTunnelSettings() {
    const fallback = TunnelSettings();

    _forgetOldDefaults();
    final (psiphon, tor) = _carriers();

    final settings = TunnelSettings(
      psiphon: psiphon,
      tor: tor,
      psiphonCountry: _string('psiphonCountry') ?? fallback.psiphonCountry,
      psiphonMode: PsiphonMode.fromWire(_string('psiphonMode')),
      psiphonCdnIps: _string('psiphonCdnIps') ?? fallback.psiphonCdnIps,
      psiphonCdnSni: _string('psiphonCdnSni') ?? fallback.psiphonCdnSni,
      psiphonCdnSets:
          (_prefs.getStringList('${_prefix}psiphonCdnSets') ?? const <String>[])
              .where(psiphonCdnSetNames.contains)
              .toSet(),
      psiphonConduitPeers: ConduitPeers.fromWire(
        _string('psiphonConduitPeers'),
      ),
      psiphonRejectCensoredPeers:
          _prefs.getBool('${_prefix}psiphonRejectCensoredPeers') ??
          fallback.psiphonRejectCensoredPeers,
      psiphonBundledList:
          _prefs.getBool('${_prefix}psiphonBundledList') ??
          fallback.psiphonBundledList,
      torRelays: TorRelays.fromWire(_string('torRelays')),
      torBridges: TorBridges.fromWire(_string('torBridges')),
      torBridgeLines: _string('torBridgeLines') ?? fallback.torBridgeLines,
      exitLoc: _string('exitLoc') ?? '',
      protocol: CoreProtocol.fromWire(_string('protocol')),
      transport: MasqueTransport.fromWire(_string('transport')),
      scanMode: ScanMode.fromWire(_string('scanMode')),
      obfuscation: ObfuscationProfile.fromWire(_string('obfuscation')),
      ipVersion: IpVersion.fromWire(_string('ipVersion')),
      logLevel: CoreLogLevel.fromWire(_string('logLevel')),
      perfProfile: PerfProfile.fromWire(_string('perfProfile')),
      echMode: EchMode.fromWire(_string('echMode')),
      splitTunnelMode: SplitTunnelMode.fromName(_string('splitTunnelMode')),
      bypassedApps:
          (_prefs.getStringList('${_prefix}bypassedApps') ?? const <String>[])
              .toSet(),
      endpoint: _string('endpoint') ?? fallback.endpoint,
      wgEndpoint: _string('wgEndpoint') ?? fallback.wgEndpoint,
      h2Endpoint: _string('h2Endpoint') ?? fallback.h2Endpoint,
      wiwOuter: _string('wiwOuter') ?? fallback.wiwOuter,
      wiwInner: _string('wiwInner') ?? fallback.wiwInner,
      goolPeer: _string('goolPeer') ?? fallback.goolPeer,
      mimInner: _string('mimInner') ?? fallback.mimInner,
      masqueSni: _string('masqueSni') ?? fallback.masqueSni,
      echDns: _string('echDns') ?? fallback.echDns,
      echDomain: _string('echDomain') ?? fallback.echDomain,
      tlsGroups: _string('tlsGroups') ?? fallback.tlsGroups,
      tlsFingerprint: _fingerprint(),
      tlsCiphers: _string('tlsCiphers') ?? fallback.tlsCiphers,
      grease: _prefs.getBool('${_prefix}grease') ?? fallback.grease,
      apiAddress: _string('apiAddress') ?? fallback.apiAddress,
      socksPort: _prefs.getInt('${_prefix}socksPort') ?? fallback.socksPort,
      allowLan: _prefs.getBool('${_prefix}allowLan') ?? fallback.allowLan,
      routingMode: RoutingMode.fromWire(_string('routingMode')),
      tunnelInterface:
          _prefs.getString('${_prefix}tunnelInterface') ??
          fallback.tunnelInterface,
      tunnelMtu: _prefs.getInt('${_prefix}tunnelMtu') ?? fallback.tunnelMtu,
      coreMtu: _prefs.getInt('${_prefix}coreMtu') ?? fallback.coreMtu,
      pathMtu: _prefs.getInt('${_prefix}pathMtu') ?? fallback.pathMtu,
      overrideDns:
          _prefs.getBool('${_prefix}overrideDns') ?? fallback.overrideDns,
      dnsPrimary:
          _prefs.getString('${_prefix}dnsPrimary') ?? fallback.dnsPrimary,
      dnsSecondary:
          _prefs.getString('${_prefix}dnsSecondary') ?? fallback.dnsSecondary,
      fragment: _prefs.getBool('${_prefix}fragment') ?? fallback.fragment,
      fragmentSize: _string('fragmentSize') ?? fallback.fragmentSize,
      fragmentDelay: _string('fragmentDelay') ?? fallback.fragmentDelay,
      quickReconnect:
          _prefs.getBool('${_prefix}quickReconnect') ?? fallback.quickReconnect,
      fastFirstConnect:
          _prefs.getBool('${_prefix}fastFirstConnect') ??
          fallback.fastFirstConnect,
      dataCheck: _prefs.getBool('${_prefix}dataCheck') ?? fallback.dataCheck,
      validateSeconds:
          _prefs.getInt('${_prefix}validateSeconds') ??
          fallback.validateSeconds,
      reconnectSeconds:
          _prefs.getInt('${_prefix}reconnectSeconds') ??
          fallback.reconnectSeconds,
      wgKeepalive:
          _prefs.getInt('${_prefix}wgKeepalive') ?? fallback.wgKeepalive,
      wgProfileRetry:
          _prefs.getBool('${_prefix}wgProfileRetry') ?? fallback.wgProfileRetry,
      routeBlock: _string('routeBlock') ?? fallback.routeBlock,
      routeDirect: _string('routeDirect') ?? fallback.routeDirect,
      team: _string('team') ?? fallback.team,
      accessToken: _string('accessToken') ?? fallback.accessToken,
      accessId: _string('accessId') ?? fallback.accessId,
      accessSecret: _string('accessSecret') ?? fallback.accessSecret,
      accessEmail: _string('accessEmail') ?? fallback.accessEmail,
      gatewayProxy:
          _prefs.getBool('${_prefix}gatewayProxy') ?? fallback.gatewayProxy,
    );

    _stored = _snapshot(settings);
    return settings;
  }

  TlsFingerprint _fingerprint() {
    final stored = _string('tlsFingerprint');
    if (stored != null) return TlsFingerprint.fromWire(stored);
    final ciphers = _string('tlsCiphers') ?? '';
    final grease = _prefs.getBool('${_prefix}grease') ?? true;
    return ciphers.trim().isNotEmpty || !grease
        ? TlsFingerprint.custom
        : TlsFingerprint.chrome;
  }

  Map<String, Object> _snapshot(TunnelSettings s) => <String, Object>{
    'psiphon': s.psiphon.wire,
    'tor': s.tor.wire,
    'psiphonCountry': s.psiphonCountry,
    'psiphonMode': s.psiphonMode.wire,
    'psiphonCdnIps': s.psiphonCdnIps,
    'psiphonCdnSni': s.psiphonCdnSni,
    'psiphonCdnSets': s.psiphonCdnSetList,
    'psiphonConduitPeers': s.psiphonConduitPeers.wire,
    'psiphonRejectCensoredPeers': s.psiphonRejectCensoredPeers,
    'psiphonBundledList': s.psiphonBundledList,
    'torRelays': s.torRelays.wire,
    'torBridges': s.torBridges.wire,
    'torBridgeLines': s.torBridgeLines,
    'exitLoc': s.exitLoc,
    'protocol': s.protocol.wire,
    'transport': s.transport.wire,
    'scanMode': s.scanMode.wire,
    'obfuscation': s.obfuscation.wire,
    'ipVersion': s.ipVersion.wire,
    'logLevel': s.logLevel.wire,
    'perfProfile': s.perfProfile.wire,
    'echMode': s.echMode.wire,
    'splitTunnelMode': s.splitTunnelMode.name,
    'bypassedApps': s.bypassedApps.toList(),
    'endpoint': s.endpoint,
    'wgEndpoint': s.wgEndpoint,
    'h2Endpoint': s.h2Endpoint,
    'wiwOuter': s.wiwOuter,
    'wiwInner': s.wiwInner,
    'goolPeer': s.goolPeer,
    'mimInner': s.mimInner,
    'masqueSni': s.masqueSni,
    'echDns': s.echDns,
    'echDomain': s.echDomain,
    'tlsGroups': s.tlsGroups,
    'tlsFingerprint': s.tlsFingerprint.wire,
    'tlsCiphers': s.tlsCiphers,
    'grease': s.grease,
    'apiAddress': s.apiAddress,
    'socksPort': s.socksPort,
    'allowLan': s.allowLan,
    'routingMode': s.routingMode.wire,
    'tunnelInterface': s.tunnelInterface,
    'tunnelMtu': s.tunnelMtu,
    'coreMtu': s.coreMtu,
    'pathMtu': s.pathMtu,
    'overrideDns': s.overrideDns,
    'dnsPrimary': s.dnsPrimary,
    'dnsSecondary': s.dnsSecondary,
    'fragment': s.fragment,
    'fragmentSize': s.fragmentSize,
    'fragmentDelay': s.fragmentDelay,
    'quickReconnect': s.quickReconnect,
    'fastFirstConnect': s.fastFirstConnect,
    'dataCheck': s.dataCheck,
    'validateSeconds': s.validateSeconds,
    'reconnectSeconds': s.reconnectSeconds,
    'wgKeepalive': s.wgKeepalive,
    'wgProfileRetry': s.wgProfileRetry,
    'routeBlock': s.routeBlock,
    'routeDirect': s.routeDirect,
    'team': s.team,
    'accessToken': s.accessToken,
    'accessId': s.accessId,
    'accessSecret': s.accessSecret,
    'accessEmail': s.accessEmail,
    'gatewayProxy': s.gatewayProxy,
  };

  static bool _unchanged(Object? stored, Object next) {
    if (stored is List<String> && next is List<String>) {
      if (stored.length != next.length) return false;
      for (var i = 0; i < stored.length; i++) {
        if (stored[i] != next[i]) return false;
      }
      return true;
    }
    return stored == next;
  }

  Future<void> _put(String key, Object value) async {
    final name = '$_prefix$key';
    switch (value) {
      case final String text:
        await _prefs.setString(name, text);
      case final int number:
        await _prefs.setInt(name, number);
      case final bool flag:
        await _prefs.setBool(name, flag);
      case final List<String> items:
        await _prefs.setStringList(name, items);
    }
  }

  Future<void> writeTunnelSettings(TunnelSettings settings) async {
    final next = _snapshot(settings);
    final stored = _stored;
    _stored = next;

    for (final entry in next.entries) {
      if (stored != null && _unchanged(stored[entry.key], entry.value)) {
        continue;
      }
      await _put(entry.key, entry.value);
    }
  }

  Future<void> resetTunnelSettings() async {
    _stored = null;
    for (final key in _coreKeys) {
      await _prefs.remove('$_prefix$key');
    }
    await _prefs.remove('$_prefix$_legacyTorModeKey');
    await _prefs.remove('$_prefix$_legacyCoreKey');
  }

  AppPreferences readAppPreferences() {
    final themeName = _prefs.getString(_kThemeMode);
    return AppPreferences(
      themeMode: ThemeMode.values.firstWhere(
        (mode) => mode.name == themeName,
        orElse: () => ThemeMode.dark,
      ),
      localeCode: _prefs.getString(_kLocale) ?? resolveDeviceLocaleCode(),
      introSeen: _prefs.getBool(_kIntroSeen) ?? false,
      devNoteSeen: _prefs.getBool(_kDevNoteSeen) ?? false,
    );
  }

  Future<void> writeAppPreferences(AppPreferences prefs) async {
    await _prefs.setString(_kThemeMode, prefs.themeMode.name);
    await _prefs.setBool(_kIntroSeen, prefs.introSeen);
    await _prefs.setBool(_kDevNoteSeen, prefs.devNoteSeen);
  }

  bool get hasLocaleOverride => _prefs.getString(_kLocale) != null;

  Set<String> readPsiphonRegions() => <String>{
    for (final code
        in _prefs.getStringList(_kPsiphonRegions) ?? const <String>[])
      if (PsiphonServerList.isCountryCode(code)) code,
  };

  Future<void> writePsiphonRegions(Set<String> regions) async {
    await _prefs.setStringList(_kPsiphonRegions, regions.toList()..sort());
  }

  Future<void> writeLocaleOverride(String code) async {
    await _prefs.setString(_kLocale, code);
  }

  /// Imported V2Ray share links, stored verbatim so they re-parse on launch.
  List<String> readV2rayLinks() =>
      _prefs.getStringList(_kV2rayLinks) ?? const <String>[];

  Future<void> writeV2rayLinks(List<String> links) async {
    await _prefs.setStringList(_kV2rayLinks, links);
  }

  int readV2raySelected() => _prefs.getInt(_kV2raySelected) ?? 0;

  Future<void> writeV2raySelected(int index) async {
    await _prefs.setInt(_kV2raySelected, index);
  }

  /// SNI-spoofing override shared by the V2Ray outbound and --masque-sni.
  String readV2raySniOverride() => _prefs.getString(_kV2raySniOverride) ?? '';

  Future<void> writeV2raySniOverride(String sni) async {
    await _prefs.setString(_kV2raySniOverride, sni);
  }

  /// Forced uTLS fingerprint for V2Ray configs; empty keeps the config's.
  String readV2rayFingerprintOverride() =>
      _prefs.getString(_kV2rayFingerprint) ?? '';

  Future<void> writeV2rayFingerprintOverride(String fingerprint) async {
    await _prefs.setString(_kV2rayFingerprint, fingerprint);
  }

  /// Fake GPS (mock location) switch and coordinates.
  bool readFakeGpsEnabled() => _prefs.getBool(_kFakeGpsEnabled) ?? false;

  FakeGpsCoords? readFakeGpsCoords() {
    final latitude = _prefs.getDouble(_kFakeGpsLatitude);
    final longitude = _prefs.getDouble(_kFakeGpsLongitude);
    if (latitude == null || longitude == null) return null;
    final coords = FakeGpsCoords(
      latitude,
      longitude,
      label: _prefs.getString(_kFakeGpsLabel) ?? '',
    );
    return coords.isValid ? coords : null;
  }

  Future<void> writeFakeGps({
    required bool enabled,
    FakeGpsCoords? coords,
  }) async {
    await _prefs.setBool(_kFakeGpsEnabled, enabled);
    if (coords != null) {
      await _prefs.setDouble(_kFakeGpsLatitude, coords.latitude);
      await _prefs.setDouble(_kFakeGpsLongitude, coords.longitude);
      await _prefs.setString(_kFakeGpsLabel, coords.label);
    }
  }

  /// Unified SNI manager: user-added domains, the ones switched off
  /// (everything else in the merged list is on), and the active SNI
  /// shared by Aether (--masque-sni) and the V2Ray outbound.
  List<String> readSniCustom() =>
      _prefs.getStringList(_kSniCustom) ?? const <String>[];

  List<String> readSniDisabled() =>
      _prefs.getStringList(_kSniDisabled) ?? const <String>[];

  String readSniActive() => _prefs.getString(_kSniActive) ?? '';

  Future<void> writeSniManager({
    required List<String> custom,
    required List<String> disabled,
    required String active,
  }) async {
    await _prefs.setStringList(_kSniCustom, custom);
    await _prefs.setStringList(_kSniDisabled, disabled);
    await _prefs.setString(_kSniActive, active);
  }

  /// User-added MASQUE profiles; selected index -1 means none active
  /// (the core's own provisioned identity and settings are used).
  List<MasqueProfile> readMasqueProfiles() =>
      MasqueProfile.decodeList(_prefs.getString(_kMasqueProfiles) ?? '');

  int readMasqueSelected() => _prefs.getInt(_kMasqueSelected) ?? -1;

  Future<void> writeMasqueProfiles(
    List<MasqueProfile> profiles,
    int selected,
  ) async {
    await _prefs.setString(
      _kMasqueProfiles,
      MasqueProfile.encodeList(profiles),
    );
    await _prefs.setInt(_kMasqueSelected, selected);
  }
}
