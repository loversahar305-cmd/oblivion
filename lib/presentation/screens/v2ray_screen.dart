import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/fake_gps.dart';
import '../../data/models/sni_scan.dart';
import '../../data/models/tunnel_settings.dart';
import '../../data/models/v2ray_config.dart';
import '../../data/services/fake_gps_channel.dart';
import '../providers/fake_gps_providers.dart';
import '../providers/tunnel_providers.dart';
import '../providers/v2ray_providers.dart';
import '../widgets/pickers.dart';
import '../widgets/screen_header.dart';
import '../widgets/settings_list.dart';

/// V2Ray config import + SNI-spoofing selection.
///
/// Imported configs are parsed and stored now; running them needs the
/// sing-box core, which is not bundled yet, so this screen says so plainly
/// instead of pretending to connect. The SNI choice already feeds the
/// Aether core through --masque-sni.
class V2rayScreen extends ConsumerWidget {
  const V2rayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final fa = Localizations.localeOf(context).languageCode == 'fa';
    final state = ref.watch(v2rayProvider);
    final controller = ref.read(v2rayProvider.notifier);
    final tunnel = ref.watch(tunnelSettingsProvider);
    final tunnelController = ref.read(tunnelSettingsProvider.notifier);
    final selected = state.selected;

    String t(String faText, String enText) => fa ? faText : enText;

    Future<void> importConfigs() {
      return showTextEditorSheet(
        context: context,
        title: t('افزودن کانفیگ V2Ray', 'Import V2Ray configs'),
        description: t(
          'لینک vmess / vless / trojan رو بچسبون؛ چند لینک یا اشتراک '
              'base64 هم قبول می‌کنه.',
          'Paste vmess / vless / trojan links, one per line, or a base64 '
              'subscription body.',
        ),
        initial: '',
        placeholder: 'vless://…',
        multiline: true,
        cancelLabel: t('لغو', 'Cancel'),
        saveLabel: t('افزودن', 'Import'),
        validator: (value) => V2rayConfig.parseMany(value).isEmpty
            ? t('کانفیگ معتبری پیدا نشد', 'No valid config found')
            : null,
        onSaved: (value) async {
          final added = await controller.importLinks(value);
          if (!context.mounted) return;
          await showNoticeDialog(
            context: context,
            title: t('کانفیگ V2Ray', 'V2Ray configs'),
            message: t(
              '$added کانفیگ اضافه شد. هسته sing-box هنوز داخل برنامه '
                  'نیست، پس فعلاً فقط ذخیره و انتخاب می‌شن.',
              'Added $added config(s). The sing-box core is not bundled '
                  'yet, so configs are stored and selectable for now.',
            ),
            dismissLabel: t('باشه', 'OK'),
          );
        },
      );
    }

    Future<void> pickSni() {
      return showChoiceSheet<String>(
        context: context,
        title: t('SNI جعلی (اسپوفینگ)', 'Spoofed SNI'),
        message: t(
          'این SNI هم روی کانفیگ V2Ray اعمال می‌شه، هم به هسته Aether '
              'با --masque-sni داده می‌شه.',
          'Applied to the V2Ray outbound and passed to the Aether core '
              'as --masque-sni.',
        ),
        selected: state.sniOverride,
        reportReselect: true,
        options: <PickerOption<String>>[
          PickerOption(
            value: '',
            title: t('خاموش', 'Off'),
            subtitle: t(
              'هر کانفیگ SNI خودش رو نگه می‌داره',
              'Each config keeps its own SNI',
            ),
          ),
          for (final domain in defaultSniCandidates)
            PickerOption(value: domain, title: domain),
        ],
        onSelected: (value) async {
          await controller.setSniOverride(value);
          await tunnelController.update((s) => s.copyWith(masqueSni: value));
        },
      );
    }

    Future<void> pickFingerprint() {
      return showChoiceSheet<String>(
        context: context,
        title: t('فینگرپرینت TLS (uTLS)', 'TLS fingerprint (uTLS)'),
        message: t(
          'اثر انگشت TLS کانفیگ‌های V2Ray رو عوض می‌کنه تا شبیه مرورگر '
              'واقعی دیده بشه. وقتی هسته sing-box وصل بشه اعمال می‌شه.',
          'Changes the TLS fingerprint of V2Ray configs so they look '
              'like a real browser. Applies once the sing-box core connects.',
        ),
        selected: state.fingerprintOverride,
        reportReselect: true,
        options: <PickerOption<String>>[
          PickerOption(
            value: '',
            title: t('پیش‌فرض کانفیگ', 'Config default'),
            subtitle: t(
              'هر کانفیگ فینگرپرینت خودش رو نگه می‌داره',
              'Each config keeps its own fingerprint',
            ),
          ),
          for (final fp in utlsFingerprintOptions)
            PickerOption(value: fp, title: fp),
        ],
        onSelected: (value) => controller.setFingerprintOverride(value),
      );
    }

    return CupertinoPageScaffold(
      backgroundColor: palette.canvas,
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: <Widget>[
                ScreenHeader(title: t('کانفیگ V2Ray و SNI', 'V2Ray & SNI')),
                const _ManualSection(),
                SettingsGroup(
                  header: t('فرگمنت و فینگرپرینت', 'Fragment & fingerprint'),
                  children: <Widget>[
                    SettingsRow(
                      title: t('فرگمنت', 'Fragment'),
                      subtitle: t(
                        'هندشیک TLS رو تکه‌تکه می‌فرسته تا فیلترینگ SNI '
                            'رو رد کنه (هسته Aether، --fragment). بعد از قطع '
                            'و وصل مجدد اعمال می‌شود.',
                        'Splits the TLS handshake to slip past SNI '
                            'filtering (Aether core, --fragment). Applies '
                            'after reconnecting.',
                      ),
                      value: tunnel.fragment
                          ? '${tunnel.fragmentSize} · ${tunnel.fragmentDelay}ms'
                          : null,
                      trailing: AppSwitch(
                        value: tunnel.fragment,
                        onChanged: (v) => tunnelController.update(
                          (s) => s.copyWith(fragment: v),
                        ),
                      ),
                    ),
                    SettingsRow(
                      title: t(
                        'فینگرپرینت TLS کانفیگ V2Ray',
                        'V2Ray TLS fingerprint (uTLS)',
                      ),
                      subtitle: t(
                        'chrome / firefox / safari و…؛ با اتصال هسته '
                            'sing-box روی کانفیگ اعمال می‌شود',
                        'chrome / firefox / safari…; applied to configs '
                            'once the sing-box core connects',
                      ),
                      value: state.fingerprintOverride.isEmpty
                          ? t('پیش‌فرض کانفیگ', 'Config default')
                          : state.fingerprintOverride,
                      onTap: pickFingerprint,
                    ),
                  ],
                ),
                const _FakeGpsSection(),
                _ConfigsSection(onImport: importConfigs),
                SettingsGroup(
                  header: t('SNI اسپوفینگ', 'SNI spoofing'),
                  children: <Widget>[
                    SettingsRow(
                      title: t('SNI جعلی', 'Spoofed SNI'),
                      subtitle: t(
                        'برای رد شدن از فیلترینگ DPI',
                        'To slip past DPI filtering',
                      ),
                      value: state.sniOverride.isEmpty
                          ? t('خاموش', 'Off')
                          : state.sniOverride,
                      onTap: pickSni,
                    ),
                    SettingsRow(
                      title: t('SNI فعلی Aether', 'Current Aether SNI'),
                      subtitle: '--masque-sni ${tunnel.masqueServerName}',
                    ),
                    if (selected != null)
                      SettingsRow(
                        title: t('SNI کانفیگ انتخابی', 'Selected config SNI'),
                        subtitle: selected.effectiveSni(
                          sniOverride: state.sniOverride.isEmpty
                              ? null
                              : state.sniOverride,
                        ),
                      ),
                  ],
                ),
                SettingsGroup(
                  children: <Widget>[
                    SettingsRow(
                      title: t('وضعیت هسته sing-box', 'sing-box core'),
                      subtitle: t(
                        'هنوز داخل برنامه نیست؛ کانفیگ‌ها ذخیره می‌شن و '
                            'با اضافه‌شدن هسته قابل اتصال می‌شن.',
                        'Not bundled yet; configs are stored and become '
                            'connectable once the core ships.',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Saved configs with a TCP ping test per config.
///
/// Pinging opens a plain TCP socket to the config's host:port (resolving
/// the host first when it is a domain) and reports the connect time.
/// Results live only in this screen's memory, keyed by the raw link, so
/// they survive reordering but are gone when the screen closes.
class _ConfigsSection extends ConsumerStatefulWidget {
  const _ConfigsSection({required this.onImport});

  final VoidCallback onImport;

  @override
  ConsumerState<_ConfigsSection> createState() => _ConfigsSectionState();
}

class _ConfigsSectionState extends ConsumerState<_ConfigsSection> {
  static const _timeout = Duration(seconds: 5);

  /// rawLink -> connect time in ms; a null value means the test failed.
  final Map<String, int?> _pingMs = <String, int?>{};

  /// rawLink -> short failure reason, for failed tests only.
  final Map<String, String> _pingError = <String, String>{};
  final Set<String> _testing = <String>{};
  bool _fastestFirst = false;

  bool get _fa => Localizations.localeOf(context).languageCode == 'fa';

  String _t(String faText, String enText) => _fa ? faText : enText;

  Future<void> _ping(V2rayConfig config) async {
    final key = config.rawLink;
    if (_testing.contains(key)) return;
    setState(() {
      _testing.add(key);
      _pingMs.remove(key);
      _pingError.remove(key);
    });

    int? ms;
    String? error;
    final stopwatch = Stopwatch()..start();
    try {
      var host = config.server.trim();
      if (host.startsWith('[') && host.endsWith(']')) {
        host = host.substring(1, host.length - 1);
      }
      final parsed = InternetAddress.tryParse(host);
      final addresses = parsed != null
          ? <InternetAddress>[parsed]
          : await InternetAddress.lookup(host).timeout(_timeout);
      if (addresses.isEmpty) {
        error = _t('دامنه حل نشد', 'DNS failed');
      }
      // A domain may resolve to several addresses (e.g. IPv6 first);
      // try each until one connects.
      for (final address in addresses) {
        final remaining = _timeout - stopwatch.elapsed;
        if (remaining <= Duration.zero) {
          error = _t('تایم‌اوت', 'Timed out');
          break;
        }
        try {
          final socket = await Socket.connect(
            address,
            config.port,
            timeout: remaining,
          );
          stopwatch.stop();
          ms = stopwatch.elapsedMilliseconds;
          socket.destroy();
          error = null;
          break;
        } on TimeoutException {
          error = _t('تایم‌اوت', 'Timed out');
        } on SocketException {
          error = _t('اتصال نشد', 'Cannot connect');
        }
      }
    } on TimeoutException {
      error = _t('تایم‌اوت', 'Timed out');
    } on SocketException {
      error = _t('اتصال نشد', 'Cannot connect');
    } catch (_) {
      error = _t('خطا', 'Error');
    }

    if (!mounted) return;
    setState(() {
      _testing.remove(key);
      _pingMs[key] = ms;
      if (error != null) _pingError[key] = error;
    });
  }

  Future<void> _pingAll(List<V2rayConfig> configs) async {
    await Future.wait(<Future<void>>[
      for (final config in configs) _ping(config),
    ]);
  }

  /// Display order: original, or fastest first with failures last
  /// (untested configs sit between the two) when sorting is on.
  List<int> _order(List<V2rayConfig> configs) {
    final order = List<int>.generate(configs.length, (i) => i);
    if (!_fastestFirst) return order;
    int rank(int i) {
      final key = configs[i].rawLink;
      if (!_pingMs.containsKey(key)) return 1;
      return _pingMs[key] == null ? 2 : 0;
    }

    order.sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      if (byRank != 0) return byRank;
      final ams = _pingMs[configs[a].rawLink] ?? 0;
      final bms = _pingMs[configs[b].rawLink] ?? 0;
      return ams.compareTo(bms);
    });
    return order;
  }

  String? _pingLabel(V2rayConfig config) {
    final key = config.rawLink;
    if (_testing.contains(key)) return _t('در حال تست…', 'Testing…');
    if (!_pingMs.containsKey(key)) return null;
    final ms = _pingMs[key];
    if (ms != null) return '${_t('پینگ', 'Ping')} $ms ms';
    final reason = _pingError[key];
    return reason == null
        ? _t('ناموفق', 'Failed')
        : '${_t('ناموفق', 'Failed')} ($reason)';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final state = ref.watch(v2rayProvider);
    final controller = ref.read(v2rayProvider.notifier);
    final configs = state.configs;
    final anyTesting = _testing.isNotEmpty;

    return SettingsGroup(
      header: _t('کانفیگ‌ها', 'Configs'),
      children: <Widget>[
        SettingsRow(
          title: _t('افزودن کانفیگ', 'Import config'),
          subtitle: _t(
            'vmess / vless / trojan یا اشتراک base64',
            'vmess / vless / trojan or a base64 subscription',
          ),
          onTap: widget.onImport,
        ),
        if (configs.isNotEmpty) ...<Widget>[
          SettingsRow(
            title: _t('تست پینگ همه', 'Ping all'),
            subtitle: _t(
              'اتصال TCP به سرور هر کانفیگ؛ نتیجه فقط همین‌جا می‌ماند',
              'TCP connect to each config server; results stay on '
                  'this screen',
            ),
            value: anyTesting ? _t('در حال تست…', 'Testing…') : null,
            trailing: anyTesting
                ? const CupertinoActivityIndicator()
                : Icon(
                    CupertinoIcons.speedometer,
                    size: 20,
                    color: palette.primary,
                  ),
            onTap: anyTesting ? null : () => _pingAll(configs),
          ),
          SettingsRow(
            title: _t('مرتب‌سازی سریع‌ترین اول', 'Sort fastest first'),
            subtitle: _t(
              'بر اساس پینگ؛ ناموفق‌ها آخر می‌روند',
              'By ping; failures go last',
            ),
            trailing: AppSwitch(
              value: _fastestFirst,
              onChanged: (v) => setState(() => _fastestFirst = v),
            ),
          ),
        ],
        for (final i in _order(configs))
          SettingsRow(
            title: configs[i].name,
            subtitle:
                '${configs[i].protocol.name} · '
                '${configs[i].server}:${configs[i].port}'
                '${configs[i].security == 'none' ? '' : ' · ${configs[i].security}'}'
                '${_pingLabel(configs[i]) == null ? '' : '\n${_pingLabel(configs[i])}'}',
            value: i == state.selectedIndex
                ? _t('انتخاب‌شده', 'Selected')
                : null,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (_testing.contains(configs[i].rawLink))
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: CupertinoActivityIndicator(),
                  )
                else
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(36, 36),
                    onPressed: () => _ping(configs[i]),
                    child: Icon(
                      CupertinoIcons.speedometer,
                      size: 19,
                      color: palette.primary,
                    ),
                  ),
                CupertinoButton(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(36, 36),
                  onPressed: () => controller.remove(i),
                  child: Icon(
                    CupertinoIcons.trash,
                    size: 18,
                    color: palette.danger,
                  ),
                ),
              ],
            ),
            onTap: () => controller.select(i),
          ),
        if (configs.isEmpty)
          SettingsRow(
            title: _t('کانفیگی نیست', 'No configs yet'),
            subtitle: _t(
              'اول یه لینک کانفیگ اضافه کن',
              'Import a config link first',
            ),
          ),
      ],
    );
  }
}

/// Prominent manual SNI + endpoint entry.
///
/// These values already existed in TunnelSettings (and deep in the
/// advanced settings), but were hard to find. This section puts plain
/// text fields at the top of the screen: empty SNI means the default
/// www.cloudflare.com, an empty endpoint means automatic scanning.
class _ManualSection extends ConsumerStatefulWidget {
  const _ManualSection();

  @override
  ConsumerState<_ManualSection> createState() => _ManualSectionState();
}

class _ManualSectionState extends ConsumerState<_ManualSection> {
  static const _sniPresets = <String>[
    'www.cloudflare.com',
    'consumer-masque.cloudflareclient.com',
    'chatgpt.com',
    'www.chess.com',
  ];

  late final TextEditingController _sni;
  late final TextEditingController _endpoint;
  late final TextEditingController _wgEndpoint;
  late final TextEditingController _h2Endpoint;

  // Last values known to be saved, so external changes (e.g. the SNI
  // picker below) refresh the fields without clobbering unsaved typing.
  late String _savedSni;
  late String _savedEndpoint;
  late String _savedWgEndpoint;
  late String _savedH2Endpoint;

  String? _sniError;
  final Map<String, String?> _endpointErrors = <String, String?>{};
  String? _notice;

  @override
  void initState() {
    super.initState();
    final tunnel = ref.read(tunnelSettingsProvider);
    _savedSni = tunnel.masqueSni;
    _savedEndpoint = tunnel.endpoint;
    _savedWgEndpoint = tunnel.wgEndpoint;
    _savedH2Endpoint = tunnel.h2Endpoint;
    _sni = TextEditingController(text: _savedSni);
    _endpoint = TextEditingController(text: _savedEndpoint);
    _wgEndpoint = TextEditingController(text: _savedWgEndpoint);
    _h2Endpoint = TextEditingController(text: _savedH2Endpoint);
  }

  @override
  void dispose() {
    _sni.dispose();
    _endpoint.dispose();
    _wgEndpoint.dispose();
    _h2Endpoint.dispose();
    super.dispose();
  }

  bool get _fa => Localizations.localeOf(context).languageCode == 'fa';

  String _t(String faText, String enText) => _fa ? faText : enText;

  Future<void> _saveSni(String raw) async {
    final value = raw.trim();
    if (value.isNotEmpty && !TunnelSettings.isServerName(value)) {
      setState(() {
        _sniError = _t(
          'SNI معتبر نیست؛ فقط دامنه وارد کن، مثل chatgpt.com',
          'Invalid SNI; enter a domain only, e.g. chatgpt.com',
        );
        _notice = null;
      });
      return;
    }
    await ref
        .read(tunnelSettingsProvider.notifier)
        .update((s) => s.copyWith(masqueSni: value));
    await ref.read(v2rayProvider.notifier).setSniOverride(value);
    if (!mounted) return;
    setState(() {
      _savedSni = value;
      _sni.text = value;
      _sniError = null;
      _notice = _t(
        'SNI ذخیره شد. بعد از قطع و وصل مجدد اعمال می‌شود.',
        'SNI saved. It applies after reconnecting.',
      );
    });
  }

  String? _endpointError(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || TunnelSettings.isValidEndpoint(trimmed)) {
      return null;
    }
    return _t(
      'endpoint معتبر نیست؛ به شکل IP:port وارد کن، مثل 162.159.198.1:443',
      'Invalid endpoint; use IP:port, e.g. 162.159.198.1:443',
    );
  }

  Future<void> _saveEndpoints() async {
    final values = <String, String>{
      'endpoint': _endpoint.text.trim(),
      'wgEndpoint': _wgEndpoint.text.trim(),
      'h2Endpoint': _h2Endpoint.text.trim(),
    };
    final errors = <String, String?>{
      for (final entry in values.entries)
        entry.key: _endpointError(entry.value),
    };
    if (errors.values.any((e) => e != null)) {
      setState(() {
        _endpointErrors
          ..clear()
          ..addAll(errors);
        _notice = null;
      });
      return;
    }
    await ref
        .read(tunnelSettingsProvider.notifier)
        .update(
          (s) => s.copyWith(
            endpoint: values['endpoint'],
            wgEndpoint: values['wgEndpoint'],
            h2Endpoint: values['h2Endpoint'],
          ),
        );
    if (!mounted) return;
    setState(() {
      _savedEndpoint = values['endpoint']!;
      _savedWgEndpoint = values['wgEndpoint']!;
      _savedH2Endpoint = values['h2Endpoint']!;
      _endpointErrors.clear();
      _notice = _t(
        'endpointها ذخیره شدند. بعد از قطع و وصل مجدد اعمال می‌شوند.',
        'Endpoints saved. They apply after reconnecting.',
      );
    });
  }

  Future<void> _clearEndpoint(String key) async {
    final controller = switch (key) {
      'wgEndpoint' => _wgEndpoint,
      'h2Endpoint' => _h2Endpoint,
      _ => _endpoint,
    };
    controller.clear();
    await ref
        .read(tunnelSettingsProvider.notifier)
        .update(
          (s) => switch (key) {
            'wgEndpoint' => s.copyWith(wgEndpoint: ''),
            'h2Endpoint' => s.copyWith(h2Endpoint: ''),
            _ => s.copyWith(endpoint: ''),
          },
        );
    if (!mounted) return;
    setState(() {
      switch (key) {
        case 'wgEndpoint':
          _savedWgEndpoint = '';
        case 'h2Endpoint':
          _savedH2Endpoint = '';
        default:
          _savedEndpoint = '';
      }
      _endpointErrors[key] = null;
      _notice = _t(
        'پاک شد؛ این endpoint خودکار اسکن می‌شود.',
        'Cleared; this endpoint will be scanned automatically.',
      );
    });
  }

  Widget _field({
    required String label,
    required TextEditingController controller,
    required String placeholder,
    String? error,
    VoidCallback? onClear,
  }) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(label, style: AppText.rowTitle(palette.label)),
        const SizedBox(height: 6),
        Row(
          children: <Widget>[
            Expanded(
              child: CupertinoTextField(
                controller: controller,
                placeholder: placeholder,
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.left,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.url,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                style: AppText.rowTitle(palette.label),
                placeholderStyle: AppText.rowTitle(palette.labelSecondary),
                decoration: BoxDecoration(
                  color: palette.canvas,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: error == null ? palette.separator : palette.danger,
                  ),
                ),
                onChanged: (_) => setState(() => _notice = null),
              ),
            ),
            if (onClear != null)
              CupertinoButton(
                padding: const EdgeInsetsDirectional.only(start: 8),
                minimumSize: const Size(36, 36),
                onPressed: onClear,
                child: Icon(
                  CupertinoIcons.clear_circled,
                  size: 20,
                  color: palette.labelSecondary,
                ),
              ),
          ],
        ),
        if (error != null) ...<Widget>[
          const SizedBox(height: 5),
          Text(error, style: AppText.caption(palette.danger)),
        ],
      ],
    );
  }

  Widget _saveButton(String label, VoidCallback onPressed) {
    return CupertinoButton.filled(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      onPressed: onPressed,
      child: Text(label),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    ref.listen<TunnelSettings>(tunnelSettingsProvider, (previous, next) {
      var changed = false;
      if (next.masqueSni != _savedSni) {
        _savedSni = next.masqueSni;
        _sni.text = next.masqueSni;
        changed = true;
      }
      if (next.endpoint != _savedEndpoint) {
        _savedEndpoint = next.endpoint;
        _endpoint.text = next.endpoint;
        changed = true;
      }
      if (next.wgEndpoint != _savedWgEndpoint) {
        _savedWgEndpoint = next.wgEndpoint;
        _wgEndpoint.text = next.wgEndpoint;
        changed = true;
      }
      if (next.h2Endpoint != _savedH2Endpoint) {
        _savedH2Endpoint = next.h2Endpoint;
        _h2Endpoint.text = next.h2Endpoint;
        changed = true;
      }
      if (changed && mounted) setState(() {});
    });

    return SettingsGroup(
      header: _t('تنظیم دستی SNI و endpoint', 'Manual SNI & endpoint'),
      children: <Widget>[
        Container(
          color: palette.card,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                _t(
                  'SNI یا endpoint رو خودت وارد کن. خالی بذاری یعنی '
                      'پیش‌فرض/خودکار. تغییرها بعد از قطع و وصل مجدد '
                      'اعمال می‌شوند.',
                  'Enter your own SNI or endpoint. Empty means '
                      'default/automatic. Changes apply after reconnecting.',
                ),
                style: AppText.caption(palette.labelSecondary),
              ),
              const SizedBox(height: 16),
              _field(
                label: _t(
                  'SNI دستی (خالی = www.cloudflare.com)',
                  'Manual SNI (empty = www.cloudflare.com)',
                ),
                controller: _sni,
                placeholder: 'chatgpt.com',
                error: _sniError,
                onClear: () => _saveSni(''),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final preset in _sniPresets)
                    GestureDetector(
                      onTap: () => _saveSni(preset),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: _sni.text.trim() == preset
                              ? palette.primary.withValues(alpha: 0.18)
                              : palette.canvas,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _sni.text.trim() == preset
                                ? palette.primary
                                : palette.separator,
                          ),
                        ),
                        child: Text(
                          preset,
                          textDirection: TextDirection.ltr,
                          style: AppText.caption(
                            _sni.text.trim() == preset
                                ? palette.primary
                                : palette.label,
                          ).copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  _saveButton(
                    _t('ذخیره SNI', 'Save SNI'),
                    () => _saveSni(_sni.text),
                  ),
                  const SizedBox(width: 8),
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    onPressed: () => _saveSni(''),
                    child: Text(
                      _t('پاک‌کردن', 'Clear'),
                      style: TextStyle(color: palette.danger),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              _field(
                label: _t(
                  'endpoint اصلی MASQUE H3 (خالی = اسکن خودکار)',
                  'Main endpoint, MASQUE H3 (empty = auto scan)',
                ),
                controller: _endpoint,
                placeholder: '162.159.198.1:443',
                error: _endpointErrors['endpoint'],
                onClear: () => _clearEndpoint('endpoint'),
              ),
              const SizedBox(height: 16),
              _field(
                label: _t(
                  'endpoint وایرگارد WireGuard (خالی = خودکار)',
                  'WireGuard endpoint (empty = automatic)',
                ),
                controller: _wgEndpoint,
                placeholder: '162.159.192.1:2408',
                error: _endpointErrors['wgEndpoint'],
                onClear: () => _clearEndpoint('wgEndpoint'),
              ),
              const SizedBox(height: 16),
              _field(
                label: _t(
                  'endpoint ماسک MASQUE H2 (خالی = خودکار)',
                  'MASQUE H2 endpoint (empty = automatic)',
                ),
                controller: _h2Endpoint,
                placeholder: '162.159.198.1:443',
                error: _endpointErrors['h2Endpoint'],
                onClear: () => _clearEndpoint('h2Endpoint'),
              ),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  _saveButton(
                    _t('ذخیره endpointها', 'Save endpoints'),
                    _saveEndpoints,
                  ),
                ],
              ),
              if (_notice != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  _notice!,
                  style: AppText.caption(
                    palette.primary,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Fake GPS (mock location) controls.
///
/// Lets the phone report a location matching the VPN exit, either typed
/// by hand or taken from the current exit country/city/colo. Android
/// only works when Oblivion is selected as the mock location app in
/// Developer options; the guidance text says so plainly.
class _FakeGpsSection extends ConsumerStatefulWidget {
  const _FakeGpsSection();

  @override
  ConsumerState<_FakeGpsSection> createState() => _FakeGpsSectionState();
}

class _FakeGpsSectionState extends ConsumerState<_FakeGpsSection> {
  late final TextEditingController _latitude;
  late final TextEditingController _longitude;
  String? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    final coords = ref.read(fakeGpsProvider).coords;
    _latitude = TextEditingController(
      text: coords == null ? '' : coords.latitude.toStringAsFixed(6),
    );
    _longitude = TextEditingController(
      text: coords == null ? '' : coords.longitude.toStringAsFixed(6),
    );
  }

  @override
  void dispose() {
    _latitude.dispose();
    _longitude.dispose();
    super.dispose();
  }

  bool get _fa => Localizations.localeOf(context).languageCode == 'fa';

  String _t(String faText, String enText) => _fa ? faText : enText;

  String _resultText(FakeGpsResult result, String? message) {
    return switch (result) {
      FakeGpsResult.ok => _t('لوکیشن ساختگی فعال شد.', 'Fake GPS is active.'),
      FakeGpsResult.notSelected => _t(
        'اول باید Oblivion رو به‌عنوان برنامه لوکیشن ساختگی انتخاب کنی: '
            'تنظیمات ← گزینه‌های توسعه‌دهنده ← انتخاب برنامه لوکیشن '
            'ساختگی ← Oblivion. بعد دوباره سوییچ رو روشن کن.',
        'First select Oblivion as the mock location app: Settings → '
            'Developer options → Select mock location app → Oblivion. '
            'Then turn the switch on again.',
      ),
      FakeGpsResult.noPermission => _t(
        'مجوز لوکیشن داده نشده؛ از تنظیمات برنامه‌ها به Oblivion مجوز '
            'لوکیشن بده و دوباره تلاش کن.',
        'Location permission was not granted; allow location for '
            'Oblivion in app settings and try again.',
      ),
      FakeGpsResult.unsupported => _t(
        'لوکیشن ساختگی فقط روی اندروید کار می‌کند.',
        'Fake GPS only works on Android.',
      ),
      FakeGpsResult.error => _t(
        'لوکیشن ساختگی فعال نشد${message == null ? '' : ': $message'}',
        'Fake GPS could not start${message == null ? '' : ': $message'}',
      ),
    };
  }

  Future<void> _toggle(bool enabled) async {
    final controller = ref.read(fakeGpsProvider.notifier);
    if (enabled && ref.read(fakeGpsProvider).coords == null) {
      // No coordinates yet: try the VPN exit first, else ask for manual.
      final matched = await _matchVpn(silent: true);
      if (!matched) {
        setState(() {
          _error = _t(
            'اول مختصات رو وارد کن یا دکمه «مطابق لوکیشن VPN» رو بزن '
                '(باید به VPN وصل باشی).',
            'Enter coordinates first, or tap "Match VPN location" '
                '(you need to be connected).',
          );
          _notice = null;
        });
        return;
      }
    }
    final result = await controller.setEnabled(enabled);
    if (!mounted) return;
    setState(() {
      _error = null;
      _notice = enabled
          ? _resultText(result, ref.read(fakeGpsProvider).lastMessage)
          : _t('لوکیشن ساختگی خاموش شد.', 'Fake GPS is off.');
    });
  }

  Future<void> _saveManual() async {
    final coords = parseFakeGpsCoords(_latitude.text, _longitude.text);
    if (coords == null) {
      setState(() {
        _error = _t(
          'مختصات معتبر نیست؛ عرض جغرافیایی بین ‎-90 تا 90 و طول '
              'جغرافیایی بین ‎-180 تا 180 باشد، مثل 50.1109 و 8.6821',
          'Invalid coordinates; latitude must be -90..90 and longitude '
              '-180..180, e.g. 50.1109 and 8.6821',
        );
        _notice = null;
      });
      return;
    }
    final result = await ref.read(fakeGpsProvider.notifier).setCoords(coords);
    if (!mounted) return;
    setState(() {
      _error = null;
      _notice = result == null
          ? _t(
              'مختصات ذخیره شد؛ سوییچ رو روشن کن تا اعمال بشه.',
              'Coordinates saved; turn the switch on to apply them.',
            )
          : _resultText(result, ref.read(fakeGpsProvider).lastMessage);
    });
  }

  /// Fills the coordinates from the current VPN exit. Returns false when
  /// there is no exit yet or its country is not in the table.
  Future<bool> _matchVpn({bool silent = false}) async {
    final exit = ref.read(geoProvider).exit;
    if (exit == null) {
      if (!silent && mounted) {
        setState(() {
          _error = _t(
            'لوکیشن خروجی VPN معلوم نیست؛ اول به VPN وصل شو، بعد این '
                'دکمه رو بزن.',
            'VPN exit location is unknown; connect first, then tap '
                'this button.',
          );
          _notice = null;
        });
      }
      return false;
    }
    final coords = fakeGpsCoordsForExit(
      countryCode: exit.countryCode,
      city: exit.city,
      colo: exit.colo,
    );
    if (coords == null) {
      if (!silent && mounted) {
        setState(() {
          _error = _t(
            'برای کشور خروجی (${exit.countryCode}) مختصات آماده ندارم؛ '
                'مختصات رو دستی وارد کن.',
            'No ready coordinates for the exit country '
                '(${exit.countryCode}); enter them manually.',
          );
          _notice = null;
        });
      }
      return false;
    }
    _latitude.text = coords.latitude.toStringAsFixed(6);
    _longitude.text = coords.longitude.toStringAsFixed(6);
    final result = await ref.read(fakeGpsProvider.notifier).setCoords(coords);
    if (!mounted) return true;
    setState(() {
      _error = null;
      _notice = result == null
          ? _t(
              'مختصات ${coords.label} ذخیره شد؛ سوییچ رو روشن کن تا '
                  'اعمال بشه.',
              'Coordinates for ${coords.label} saved; turn the switch '
                  'on to apply them.',
            )
          : _resultText(result, ref.read(fakeGpsProvider).lastMessage);
    });
    return true;
  }

  Widget _coordField({
    required String label,
    required TextEditingController controller,
    required String placeholder,
  }) {
    final palette = context.palette;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(label, style: AppText.rowTitle(palette.label)),
          const SizedBox(height: 6),
          CupertinoTextField(
            controller: controller,
            placeholder: placeholder,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.left,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            style: AppText.rowTitle(palette.label),
            placeholderStyle: AppText.rowTitle(palette.labelSecondary),
            decoration: BoxDecoration(
              color: palette.canvas,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _error == null ? palette.separator : palette.danger,
              ),
            ),
            onChanged: (_) => setState(() => _notice = null),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final state = ref.watch(fakeGpsProvider);
    final exit = ref.watch(geoProvider).exit;

    final statusText = !state.enabled
        ? _t('خاموش', 'Off')
        : state.busy
        ? _t('در حال فعال‌سازی…', 'Starting…')
        : state.running
        ? _t('فعال', 'Active')
        : _t('روشن، ولی فعال نشده', 'On, but not active');

    return SettingsGroup(
      header: _t('لوکیشن ساختگی (Fake GPS)', 'Fake GPS'),
      children: <Widget>[
        SettingsRow(
          title: _t('لوکیشن ساختگی', 'Fake GPS'),
          subtitle: _t(
            'لوکیشن گوشی رو با لوکیشن VPN یکی می‌کند. اول در تنظیمات ← '
                'گزینه‌های توسعه‌دهنده ← انتخاب برنامه لوکیشن ساختگی، '
                'Oblivion رو انتخاب کن. بعضی برنامه‌ها (بانکی و…) '
                'لوکیشن ساختگی رو تشخیص می‌دهند.',
            'Makes the phone location match the VPN location. First '
                'select Oblivion under Settings → Developer options → '
                'Select mock location app. Some apps (banking etc.) '
                'detect mock locations.',
          ),
          value: statusText,
          trailing: AppSwitch(
            value: state.enabled,
            onChanged: state.busy ? null : _toggle,
          ),
        ),
        Container(
          color: palette.card,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (exit != null)
                Text(
                  _t(
                    'خروجی فعلی VPN: '
                        '${exit.country ?? exit.countryCode}'
                        '${exit.city == null ? '' : ' · ${exit.city}'}'
                        '${exit.colo == null ? '' : ' · ${exit.colo}'}',
                    'Current VPN exit: '
                        '${exit.country ?? exit.countryCode}'
                        '${exit.city == null ? '' : ' · ${exit.city}'}'
                        '${exit.colo == null ? '' : ' · ${exit.colo}'}',
                  ),
                  style: AppText.caption(palette.labelSecondary),
                ),
              if (state.coords != null) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  _t(
                    'مختصات فعلی: ${state.coords}'
                        '${state.coords!.label.isEmpty ? '' : ' (${state.coords!.label})'}',
                    'Current coordinates: ${state.coords}'
                        '${state.coords!.label.isEmpty ? '' : ' (${state.coords!.label})'}',
                  ),
                  style: AppText.caption(palette.labelSecondary),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _coordField(
                    label: _t('عرض جغرافیایی', 'Latitude'),
                    controller: _latitude,
                    placeholder: '50.110900',
                  ),
                  const SizedBox(width: 12),
                  _coordField(
                    label: _t('طول جغرافیایی', 'Longitude'),
                    controller: _longitude,
                    placeholder: '8.682100',
                  ),
                ],
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(_error!, style: AppText.caption(palette.danger)),
              ],
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  CupertinoButton.filled(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    onPressed: state.busy ? null : () => _matchVpn(),
                    child: Text(_t('مطابق لوکیشن VPN', 'Match VPN location')),
                  ),
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    onPressed: state.busy ? null : _saveManual,
                    child: Text(_t('ذخیره مختصات دستی', 'Save manual')),
                  ),
                ],
              ),
              if (_notice != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  _notice!,
                  style: AppText.caption(
                    palette.primary,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
