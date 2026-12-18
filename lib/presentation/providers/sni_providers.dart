import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/sni_scan.dart';
import '../../data/services/settings_store.dart';
import 'app_providers.dart';

/// Unified SNI manager state: one list feeding Aether (--masque-sni),
/// the V2Ray outbound (sniOverride) and Psiphon CDN fronting
/// (psiphonCdnSni). Built-in presets and the Psiphon names already in
/// settings are merged with the user's own additions; each entry can be
/// switched on/off for the scanner and the Psiphon list, and one entry
/// is the active SNI.
class SniManagerState {
  const SniManagerState({
    this.custom = const <String>[],
    this.disabled = const <String>{},
    this.active = '',
  });

  /// Domains the user added by hand.
  final List<String> custom;

  /// Domains switched off. Everything else in the merged list is on.
  final Set<String> disabled;

  /// The active SNI, or empty for the Aether default.
  final String active;

  /// The full merged list: presets, then Psiphon CDN names from
  /// settings, then custom additions, de-duplicated.
  List<String> domains({String psiphonSniText = ''}) =>
      mergeSniDomains(psiphon: parseSniLines(psiphonSniText), custom: custom);

  bool isEnabled(String domain) => !disabled.contains(domain);

  List<String> enabledDomains({String psiphonSniText = ''}) => <String>[
    for (final domain in domains(psiphonSniText: psiphonSniText))
      if (isEnabled(domain)) domain,
  ];

  SniManagerState copyWith({
    List<String>? custom,
    Set<String>? disabled,
    String? active,
  }) {
    return SniManagerState(
      custom: custom ?? this.custom,
      disabled: disabled ?? this.disabled,
      active: active ?? this.active,
    );
  }
}

class SniManagerController extends StateNotifier<SniManagerState> {
  SniManagerController(this._store)
    : super(
        SniManagerState(
          custom: _store.readSniCustom(),
          disabled: _store.readSniDisabled().toSet(),
          active: _store.readSniActive(),
        ),
      );

  final SettingsStore _store;

  Future<void> _persist() => _store.writeSniManager(
    custom: state.custom,
    disabled: state.disabled.toList()..sort(),
    active: state.active,
  );

  Future<void> setEnabled(String domain, bool enabled) async {
    final disabled = <String>{...state.disabled};
    if (enabled) {
      disabled.remove(domain);
    } else {
      disabled.add(domain);
    }
    state = state.copyWith(disabled: disabled);
    await _persist();
  }

  /// Adds a user domain. Returns false when it was already listed.
  Future<bool> addCustom(String domain) async {
    final value = domain.trim().toLowerCase();
    if (value.isEmpty) return false;
    if (state.domains().contains(value)) {
      // Already known: just make sure it is switched on.
      await setEnabled(value, true);
      return false;
    }
    state = state.copyWith(
      custom: <String>[...state.custom, value],
      disabled: <String>{...state.disabled}..remove(value),
    );
    await _persist();
    return true;
  }

  Future<void> removeCustom(String domain) async {
    state = state.copyWith(
      custom: <String>[
        for (final entry in state.custom)
          if (entry != domain) entry,
      ],
      disabled: <String>{...state.disabled}..remove(domain),
      active: state.active == domain ? '' : state.active,
    );
    await _persist();
  }

  Future<void> setActive(String domain) async {
    state = state.copyWith(active: domain.trim().toLowerCase());
    await _persist();
  }
}

final sniManagerProvider =
    StateNotifierProvider<SniManagerController, SniManagerState>((ref) {
      return SniManagerController(ref.watch(settingsStoreProvider));
    });
