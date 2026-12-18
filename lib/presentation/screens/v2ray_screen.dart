import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/sni_scan.dart';
import '../../data/models/v2ray_config.dart';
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
                SettingsGroup(
                  header: t('کانفیگ‌ها', 'Configs'),
                  children: <Widget>[
                    SettingsRow(
                      title: t('افزودن کانفیگ', 'Import config'),
                      subtitle: t(
                        'vmess / vless / trojan یا اشتراک base64',
                        'vmess / vless / trojan or a base64 subscription',
                      ),
                      onTap: importConfigs,
                    ),
                    for (var i = 0; i < state.configs.length; i++)
                      SettingsRow(
                        title: state.configs[i].name,
                        subtitle:
                            '${state.configs[i].protocol.name} · '
                            '${state.configs[i].server}:${state.configs[i].port}'
                            '${state.configs[i].security == 'none' ? '' : ' · ${state.configs[i].security}'}',
                        value: i == state.selectedIndex
                            ? t('انتخاب‌شده', 'Selected')
                            : null,
                        trailing: CupertinoButton(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(36, 36),
                          onPressed: () => controller.remove(i),
                          child: Icon(
                            CupertinoIcons.trash,
                            size: 18,
                            color: palette.danger,
                          ),
                        ),
                        onTap: () => controller.select(i),
                      ),
                    if (state.configs.isEmpty)
                      SettingsRow(
                        title: t('کانفیگی نیست', 'No configs yet'),
                        subtitle: t(
                          'اول یه لینک کانفیگ اضافه کن',
                          'Import a config link first',
                        ),
                      ),
                  ],
                ),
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
