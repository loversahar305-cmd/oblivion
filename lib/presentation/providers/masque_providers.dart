import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/masque_config.dart';
import '../../data/services/settings_store.dart';
import 'app_providers.dart';

/// User-added MASQUE profiles. [selectedIndex] -1 means no profile is
/// active: Aether connects with its own provisioned identity and the
/// regular tunnel settings.
class MasqueState {
  const MasqueState({
    this.profiles = const <MasqueProfile>[],
    this.selectedIndex = -1,
  });

  final List<MasqueProfile> profiles;
  final int selectedIndex;

  MasqueProfile? get active =>
      selectedIndex >= 0 && selectedIndex < profiles.length
      ? profiles[selectedIndex]
      : null;

  MasqueState copyWith({List<MasqueProfile>? profiles, int? selectedIndex}) {
    return MasqueState(
      profiles: profiles ?? this.profiles,
      selectedIndex: selectedIndex ?? this.selectedIndex,
    );
  }
}

class MasqueController extends StateNotifier<MasqueState> {
  MasqueController(this._store)
    : super(
        MasqueState(
          profiles: _store.readMasqueProfiles(),
          selectedIndex: _store.readMasqueSelected(),
        ),
      );

  final SettingsStore _store;

  Future<void> _persist() =>
      _store.writeMasqueProfiles(state.profiles, state.selectedIndex);

  Future<void> add(MasqueProfile profile) async {
    state = state.copyWith(
      profiles: <MasqueProfile>[...state.profiles, profile],
      selectedIndex: state.profiles.length,
    );
    await _persist();
  }

  /// [index] -1 deactivates every profile.
  Future<void> select(int index) async {
    if (index < -1 || index >= state.profiles.length) return;
    state = state.copyWith(selectedIndex: index);
    await _persist();
  }

  Future<void> remove(int index) async {
    if (index < 0 || index >= state.profiles.length) return;
    final next = <MasqueProfile>[...state.profiles]..removeAt(index);
    var selected = state.selectedIndex;
    if (selected == index) {
      selected = -1;
    } else if (selected > index) {
      selected--;
    }
    state = state.copyWith(profiles: next, selectedIndex: selected);
    await _persist();
  }
}

final masqueProvider = StateNotifierProvider<MasqueController, MasqueState>((
  ref,
) {
  return MasqueController(ref.watch(settingsStoreProvider));
});
