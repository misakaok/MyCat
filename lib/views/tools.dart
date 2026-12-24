import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/access.dart';
import 'package:fl_clash/views/backup_and_restore.dart';
import 'package:fl_clash/views/config/general.dart';
import 'package:fl_clash/views/dashboard/widgets/live_status.dart';
import 'package:fl_clash/views/dashboard/widgets/live_status_builtin.dart';
import 'package:fl_clash/views/hotkey.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'config/dns.dart';
import 'config/mitm.dart';
import 'config/network.dart';
import 'config/tailscale.dart';
import 'developer.dart';
import 'theme.dart';

class ToolsView extends ConsumerStatefulWidget {
  const ToolsView({super.key});

  @override
  ConsumerState<ToolsView> createState() => _ToolViewState();
}

class _ToolViewState extends ConsumerState<ToolsView> {
  late final ScrollController _controller;

  @override
  void initState() {
    super.initState();
    _controller = sheetScrollController(context);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _buildNavigationMenuItem(NavigationItem navigationItem) {
    return ListItem.open(
      leading: GlyphIcon(navigationItem.glyph),
      title: Text(navigationItem.label.label),
      builder: navigationItem.builder,
      forceFull: navigationItem.modes.contains(NavigationItemMode.moreFull),
    );
  }

  Widget _getOtherList() {
    return generateSection(
      title: context.appLocalizations.other,
      items: const [_DeveloperItem()],
    );
  }

  Widget _getCoreList() {
    return generateSection(
      title: context.appLocalizations.coreGroup,
      items: [
        const _NetworkItem(),
        const _DnsItem(),
        if (system.isAndroid) const _AccessItem(),
        const TailscaleEntry(),
      ],
    );
  }

  Widget _getSettingList() {
    return generateSection(
      title: context.appLocalizations.settings,
      items: [
        const _LocaleItem(),
        const _ThemeItem(),
        if (system.isDesktop) const _HotkeyItem(),
        const _BackupItem(),
        const _GeneralItem(),
      ],
    );
  }

  Widget _getUpdateList() {
    return generateSection(
      title: context.appLocalizations.update,
      items: const [
        _CheckUpdateItem(),
        _AutoCheckUpdateItem(),
        _UpdateChannelItem(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final developerMode = ref.watch(
      appSettingProvider.select((state) => state.developerMode),
    );
    final isLoading =
        ref.watch(loadingProvider(LoadingTag.mitm)) ||
        ref.watch(
          appUpdateStateProvider.select((state) => state is UpdateChecking),
        );
    final navigation = ref
        .watch(moreToolsSelectorStateProvider)
        .navigationItems;
    final items = [
      if (navigation.isNotEmpty)
        generateSection(items: navigation.map(_buildNavigationMenuItem)),
      _getCoreList(),
      const MitmSection(),
      _getSettingList(),
      _getUpdateList(),
      if (developerMode) _getOtherList(),
    ];
    return Scaffold(
      title: context.appLocalizations.tools,
      isLoading: isLoading,
      body: Builder(
        builder: (context) => SectionsView.builder(
          key: toolsStoreKey,
          controller: _controller,
          itemCount: items.length,
          itemBuilder: (_, index) => items[index],
          bottom: 20,
        ),
      ),
    );
  }
}

class _LocaleItem extends ConsumerWidget {
  const _LocaleItem();

  String _getLocaleString(BuildContext context, Locale? locale) {
    if (locale == null) return context.appLocalizations.defaultText;
    return locale.label;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(
      appSettingProvider.select((state) => state.locale),
    );
    final currentLocale = getLocaleForString(locale);
    return ListItem<Locale?>.options(
      leading: const GlyphIcon(AppGlyphs.language),
      title: Text(context.appLocalizations.language),
      options: [null, ...AppLocalizations.supportedLocales],
      onChanged: (Locale? locale) {
        ref
            .read(appSettingProvider.notifier)
            .update((state) => state.copyWith(locale: locale?.toString()));
      },
      textBuilder: (locale) => _getLocaleString(context, locale),
      value: currentLocale == null
          ? null
          : basicLocaleListResolution([
              currentLocale,
            ], AppLocalizations.supportedLocales),
    );
  }
}

class _ThemeItem extends StatelessWidget {
  const _ThemeItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const GlyphIcon(AppGlyphs.paintbrush),
      title: Text(context.appLocalizations.theme),
      widget: const ThemeView(),
    );
  }
}

class _BackupItem extends StatelessWidget {
  const _BackupItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const GlyphIcon(AppGlyphs.backupRestore),
      title: Text(context.appLocalizations.backupAndRestore),
      widget: const BackupAndRestore(),
    );
  }
}

class _HotkeyItem extends StatelessWidget {
  const _HotkeyItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const GlyphIcon(AppGlyphs.keyboard),
      title: Text(context.appLocalizations.hotkeyManagement),
      widget: const HotKeyView(),
    );
  }
}

class _AccessItem extends StatelessWidget {
  const _AccessItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const GlyphIcon(AppGlyphs.appsList),
      title: Text(context.appLocalizations.accessControl),
      widget: const AccessView(),
    );
  }
}

class _GeneralItem extends StatelessWidget {
  const _GeneralItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const GlyphIcon(AppGlyphs.settings),
      title: Text(context.appLocalizations.general),
      widget: const GeneralView(),
    );
  }
}

class _NetworkItem extends StatelessWidget {
  const _NetworkItem();

  @override
  Widget build(BuildContext context) {
    final title = context.appLocalizations.network;
    return ListItem.open(
      leading: const GlyphIcon(AppGlyphs.key),
      title: Text(title),
      widget: BaseScaffold(title: title, body: const NetworkListView()),
    );
  }
}

class _DnsItem extends StatelessWidget {
  const _DnsItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const GlyphIcon(AppGlyphs.dns),
      title: const Text('DNS'),
      widget: const DnsView(),
    );
  }
}

class _CheckUpdateItem extends ConsumerWidget {
  const _CheckUpdateItem();

  Future<void> _checkUpdate(BuildContext context, WidgetRef ref) async {
    final outcome = await ref
        .read(updateActionProvider.notifier)
        .checkUpdate(user: true);
    if (outcome == UpdateCheckOutcome.downloading && context.mounted) {
      showLiveStatus(context, watchUpdateStatuses);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = globalState.maybePackageInfo?.version;
    return ListItem(
      leading: const GlyphIcon(AppGlyphs.sync),
      title: Text(context.appLocalizations.checkUpdate),
      subtitle: version == null ? null : Text(installedVersionLabel(version)),
      onTap: () => _checkUpdate(context, ref),
    );
  }
}

class _AutoCheckUpdateItem extends StatelessWidget {
  const _AutoCheckUpdateItem();

  @override
  Widget build(BuildContext context) {
    return ConfigToggleItem(
      leading: const GlyphIcon(AppGlyphs.autoCheckUpdate),
      title: (l) => l.autoCheckUpdate,
      selector: appSettingProvider.select((state) => state.autoCheckUpdate),
      onChanged: (ref, value) => ref
          .read(appSettingProvider.notifier)
          .update((state) => state.copyWith(autoCheckUpdate: value)),
    );
  }
}

class _UpdateChannelItem extends StatelessWidget {
  const _UpdateChannelItem();

  @override
  Widget build(BuildContext context) {
    return ConfigOptionsItem<UpdateChannel>(
      leading: const GlyphIcon(AppGlyphs.updateChannel),
      title: (l) => l.updateChannel,
      options: UpdateChannel.values,
      textBuilder: (channel) => channel.label,
      selector: appSettingProvider.select((state) => state.updateChannel),
      onChanged: (ref, value) => ref
          .read(appSettingProvider.notifier)
          .update((state) => state.copyWith(updateChannel: value)),
    );
  }
}

class _DeveloperItem extends StatelessWidget {
  const _DeveloperItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const GlyphIcon(AppGlyphs.cpu),
      title: Text(context.appLocalizations.developerMode),
      widget: const DeveloperView(),
    );
  }
}
