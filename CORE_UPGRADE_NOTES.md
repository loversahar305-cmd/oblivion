# Core upgrade notes (audit 2026-12-17)

App version 8.1.0+810, fork HEAD = upstream bepass-org/oblivion `bd8d2ac`
(2026-10-15). Cores are **built from source at build time**, not bundled
binaries: `android/aether-vpn/build.gradle.kts` compiles the `aetherproject`
submodule (Rust `aether` binary, `--features tor`) plus its
`psiphon-build.sh` / `pt-build.sh` transports per ABI, and
`hev-socks5-tunnel` (tun2socks) via ndk-build.

| Core | Pinned in fork | Upstream latest (2026-12-17) | Behind |
| --- | --- | --- | --- |
| Aether (CluvexStudio/aether) | `577a4c8` (2026-10-13) | v2.5.0, HEAD `88393a6` (2026-12-12) | 171 commits |
| hev-socks5-tunnel | `180cda8` (2026-07-26) | 2.21.0 (2026-12-08), HEAD `f07a248` | 133 commits |
| sing-box (not present yet) | — | v1.14.9 (2026-12-11) | new |

Submodules are not initialized in this clone. Updating a core = bump the
submodule pointer, then verify the CLI flags the app passes
(`lib/data/models/tunnel_settings.dart` builds core args, e.g.
`--masque-sni`) still exist in the new core, then build per ABI. That needs
Flutter + Android SDK/NDK + Rust + Go, none of which are on the current VM,
so no core bump was done blind in this pass.

## Done in this pass

- `lib/data/models/v2ray_config.dart` — pure-Dart vmess/vless/trojan share
  link parser (incl. base64 subscriptions), sing-box outbound JSON
  generation, and an SNI-override hook for SNI spoofing.
- `lib/data/models/sni_scan.dart` — default SNI candidates + probe-result
  ranking (`bestSni`).
- `test/v2ray_config_test.dart` — unit tests for the above.

## Remaining stages

1. Core bumps (Aether, hev) with flag-compatibility check + ABI builds.
2. sing-box: bundle/build `libsing-box.so` per ABI, launcher next to
   `AetherCore.kt`, feed it the outbound JSON from `v2ray_config.dart`,
   route TUN through hev-socks5-tunnel as today.
3. SNI spoofing: TLS probe in the platform layer using `sni_scan.dart`
   candidates; apply winner via `sniOverride` (V2Ray) and the existing
   `--masque-sni` setting (Aether).
4. V2Ray import UI + persistence (settings store), protocol picker entry.
5. WARP endpoint scanner: reuse existing scan modes/GatewayScan plumbing,
   surface fastest-endpoint result in UI.
6. Fake GPS: Android mock-location provider + manual toggle; with Magisk
   root it can be set system-wide, otherwise the app must be chosen as the
   mock location app in Developer Options.

## Stage 2 (2026-12-18)

- Submodules bumped: Aether `577a4c8` -> v2.5.0 (`88393a6`),
  hev-socks5-tunnel `180cda8` -> 2.21.0 (`74a76b9`).
- Flag compatibility checked against source: all 50 `--flags` the app
  passes in `tunnel_settings.dart` exist in Aether v2.5.0 `aether/src`
  (same as pinned); `psiphon-build.sh` / `pt-build.sh`, `--bin aether`
  and the `tor` cargo feature are unchanged. All hev YAML keys the app
  writes (`TunnelConfig.hevYaml`) and the `TProxy*` JNI surface exist
  in hev 2.21.0. No app code adaptation needed.
- Wired in: `SettingsStore` v2ray link/selection/SNI-override storage,
  `lib/presentation/providers/v2ray_providers.dart`, new
  `lib/presentation/screens/v2ray_screen.dart` (import/select/delete
  configs, SNI picker feeding both the config override and
  `--masque-sni`), entry row in `settings_screen.dart`.
- Verified locally with standalone Dart: format clean, analyze clean on
  the pure-Dart models, 9/9 unit tests pass (run via a plain-Dart
  harness; `flutter test` runs in CI). No Flutter/Android toolchain on
  this VM, so no local APK build; CI on push to `main` builds the
  arm64 debug APK artifact. See BUILD_APK.md.
- Still remaining: sing-box bundling + launcher (configs do not connect
  yet), TLS SNI probe, WARP endpoint scanner UI, Fake GPS.
