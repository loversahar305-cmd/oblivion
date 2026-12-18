import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/v2ray_config.dart';
import '../../data/services/settings_store.dart';
import 'app_providers.dart';

/// Imported V2Ray configs plus the SNI-spoofing override.
///
/// The configs are stored as raw share links and re-parsed here, so a
/// stored link that no longer parses is dropped instead of crashing.
class V2rayState {
  const V2rayState({
    this.configs = const <V2rayConfig>[],
    this.selectedIndex = 0,
    this.sniOverride = '',
    this.fingerprintOverride = '',
  });

  final List<V2rayConfig> configs;
  final int selectedIndex;

  /// Empty means no spoofing: each config keeps its own SNI.
  final String sniOverride;

  /// Empty means each config keeps its own uTLS fingerprint (`fp`).
  final String fingerprintOverride;

  V2rayConfig? get selected {
    if (configs.isEmpty) return null;
    final index = selectedIndex.clamp(0, configs.length - 1);
    return configs[index];
  }

  V2rayState copyWith({
    List<V2rayConfig>? configs,
    int? selectedIndex,
    String? sniOverride,
    String? fingerprintOverride,
  }) {
    return V2rayState(
      configs: configs ?? this.configs,
      selectedIndex: selectedIndex ?? this.selectedIndex,
      sniOverride: sniOverride ?? this.sniOverride,
      fingerprintOverride: fingerprintOverride ?? this.fingerprintOverride,
    );
  }
}

class V2rayController extends StateNotifier<V2rayState> {
  V2rayController(this._store)
    : super(
        V2rayState(
          configs: <V2rayConfig>[
            for (final link in _store.readV2rayLinks())
              ...V2rayConfig.parseMany(link),
          ],
          selectedIndex: _store.readV2raySelected(),
          sniOverride: _store.readV2raySniOverride(),
          fingerprintOverride: _store.readV2rayFingerprintOverride(),
        ),
      );

  final SettingsStore _store;

  Future<void> _persist() async {
    await _store.writeV2rayLinks(<String>[
      for (final config in state.configs) config.rawLink,
    ]);
    await _store.writeV2raySelected(state.selectedIndex);
    await _store.writeV2raySniOverride(state.sniOverride);
    await _store.writeV2rayFingerprintOverride(state.fingerprintOverride);
  }

  /// Imports every parseable link in [text] (one per line or a base64
  /// subscription). Returns how many configs were added.
  Future<int> importLinks(String text) async {
    final parsed = V2rayConfig.parseMany(text);
    if (parsed.isEmpty) return 0;
    final known = state.configs.map((c) => c.rawLink).toSet();
    final fresh = parsed.where((c) => !known.contains(c.rawLink)).toList();
    if (fresh.isEmpty) return 0;
    state = state.copyWith(
      configs: <V2rayConfig>[...state.configs, ...fresh],
      selectedIndex: state.configs.length,
    );
    await _persist();
    return fresh.length;
  }

  Future<void> select(int index) async {
    if (index < 0 || index >= state.configs.length) return;
    state = state.copyWith(selectedIndex: index);
    await _persist();
  }

  Future<void> remove(int index) async {
    if (index < 0 || index >= state.configs.length) return;
    final next = <V2rayConfig>[...state.configs]..removeAt(index);
    var selected = state.selectedIndex;
    if (selected >= next.length) selected = next.isEmpty ? 0 : next.length - 1;
    state = state.copyWith(configs: next, selectedIndex: selected);
    await _persist();
  }

  Future<void> setSniOverride(String sni) async {
    state = state.copyWith(sniOverride: sni.trim());
    await _persist();
  }

  Future<void> setFingerprintOverride(String fingerprint) async {
    state = state.copyWith(fingerprintOverride: fingerprint.trim());
    await _persist();
  }
}

final v2rayProvider = StateNotifierProvider<V2rayController, V2rayState>((ref) {
  return V2rayController(ref.watch(settingsStoreProvider));
});
