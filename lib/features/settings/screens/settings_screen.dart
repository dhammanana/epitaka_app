import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/utils/app_localizations.dart';
import '../../annotations/widgets/account_sync_tile.dart';
import '../../../core/utils/l10n/app_strings.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/pali_script_converter.dart';
import '../../../core/utils/platform_info.dart';
import '../../../core/utils/responsive_breakpoint.dart';
import '../../../router/app_router.dart' show AppRoutes;
import '../../search/providers/search_provider.dart';
import '../../ai_qa/widgets/ai_qa_settings_sheet.dart';
import '../../mcp/widgets/mcp_settings_tile.dart';

import '../widgets/index_progress_screen.dart';
import '../widgets/tiles/reset_data_tile.dart';
import '../widgets/tiles/storage_location_tile.dart';
import '../widgets/about_dialog.dart';
import '../widgets/settings_app_bar.dart';
import '../widgets/settings_section.dart';

const _listOffsetKey = 'settings_list_offset';

/// Where the list was left. Kept in memory so a reopen in the same run starts
/// there on its first frame; read from the saved value once per run.
double? _listOffset;

@visibleForTesting
void resetSettingsListOffsetForTest() => _listOffset = null;

/// Main settings screen with grouped sections.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final ScrollController _scroll = ScrollController(
    initialScrollOffset: _listOffset ?? 0,
  );

  @override
  void initState() {
    super.initState();
    if (_listOffset == null) _restoreSavedOffset();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _restoreSavedOffset() async {
    double? saved;
    try {
      saved = (await SharedPreferences.getInstance()).getDouble(_listOffsetKey);
    } catch (e) {
      debugPrint('Settings list offset not read: $e');
    }
    _listOffset ??= saved ?? 0;
    // The user may have scrolled while the value loaded; that wins.
    if (saved == null || !mounted || !_scroll.hasClients) return;
    if (_scroll.offset == 0) _scroll.jumpTo(saved);
  }

  bool _saveOffset(ScrollEndNotification n) {
    // Only the list itself; a scrollable inside a tile is not the list.
    if (n.depth != 0) return false;
    final offset = n.metrics.pixels;
    _listOffset = offset;
    SharedPreferences.getInstance()
        .then((p) => p.setDouble(_listOffsetKey, offset))
        .catchError((Object e) {
          debugPrint('Settings list offset not saved: $e');
          return false;
        });
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);

    return Scaffold(
      appBar: SettingsAppBar(colors: colors),
      body: NotificationListener<ScrollEndNotification>(
        onNotification: _saveOffset,
        child: ListView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.marginMobile,
            AppDimensions.md,
            AppDimensions.marginMobile,
            120,
          ),
          children: [
            // Screen title
            Text(
              loc.settings,
              style: AppTypography.headlineLarge.copyWith(
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: AppDimensions.lg),

            // Sections
            const SettingsFeatureGuideSection(),

            const SizedBox(height: AppDimensions.md),

            const SettingsAccountSection(),

            const SizedBox(height: AppDimensions.md),

            const SettingsGeneralSection(),

            const SizedBox(height: AppDimensions.md),

            SettingsSection(
              title: loc.appearance,
              colors: colors,
              showDividers: true,
              children: [
                _ThemePickerTile(),
                _SettingsTile(
                  icon: Icons.palette,
                  title: loc.appearance,
                  subtitle: loc.appearanceSubtitle,
                  onTap: () => context.push('/settings/appearance'),
                ),
              ],
            ),

            const SizedBox(height: AppDimensions.md),

            SettingsSection(
              title: loc.dataAndContent,
              colors: colors,
              showDividers: true,
              children: [
                _SettingsTile(
                  icon: Icons.download,
                  title: loc.translationsDownloads,
                  onTap: () => context.push('/settings/translation'),
                ),
                _SettingsTile(
                  icon: Icons.menu_book,
                  title: loc.dictionarySettings,
                  subtitle: loc.dictionarySettingsSubtitle,
                  onTap: () => context.push('/settings/dictionary'),
                ),
              ],
            ),

            const SizedBox(height: AppDimensions.md),

            SettingsSection(
              title: loc.readingPreferences,
              colors: colors,
              showDividers: true,
              children: [
                _SettingsTile(
                  icon: Icons.menu_book,
                  title: loc.readingOptions,
                  subtitle: loc.readingOptionsSubtitle,
                  onTap: () => context.push('/settings/reading'),
                ),
                if (PlatformInfo.isTtsSupported) ...[
                  _SettingsTile(
                    icon: Icons.record_voice_over,
                    title: loc.textToSpeech,
                    subtitle: loc.ttsSubtitle,
                    onTap: () => context.push('/settings/tts'),
                  ),
                  _SettingsTile(
                    icon: Icons.find_replace,
                    title: loc.ttsReplacements,
                    subtitle: loc.ttsReplacementsSubtitle,
                    onTap: () => context.push('/settings/tts/replacements'),
                  ),
                ],
                _SettingsTile(
                  icon: Icons.touch_app,
                  title: loc.contextMenu,
                  subtitle: loc.contextMenuSubtitle,
                  onTap: () => context.push('/settings/context-menu'),
                ),
                _SettingsTile(
                  icon: Icons.view_agenda_outlined,
                  title: loc.toolbar,
                  subtitle: loc.toolbarSubtitle,
                  onTap: () => context.push(AppRoutes.toolbarSettings),
                ),
                // Tablets may have a keyboard; phones have none.
                if (!ResponsiveBreakpoint.isPhone(context))
                  _SettingsTile(
                    icon: Icons.keyboard_outlined,
                    title: loc.keyboardShortcuts,
                    onTap: () => context.push(AppRoutes.shortcutSettings),
                  ),
              ],
            ),

            const SizedBox(height: AppDimensions.md),

            // ── Search ──────────────────────────────────────────────────
            const SettingsSearchSection(),

            const SizedBox(height: AppDimensions.md),

            // ── Vīmaṃsā (AI Q&A + Gavesana) ────────────────────────────
            const SettingsAiSection(),

            const SizedBox(height: AppDimensions.md),

            const SettingsSystemSection(),
          ],
        ),
      ),
    );
  }
}

/// General settings section: language, script, library expand, script
/// converter. Shared between the mobile settings screen and the desktop
/// settings window.
class SettingsGeneralSection extends ConsumerWidget {
  const SettingsGeneralSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);
    return SettingsSection(
      title: loc.general,
      colors: colors,
      showDividers: true,
      children: [
        _LanguagePickerTile(colors: colors),
        _ScriptPickerTile(),
        _LibraryExpandTile(colors: colors),
      ],
    );
  }
}

/// Search settings section: default result expansion + index rebuild.
class SettingsSearchSection extends ConsumerWidget {
  const SettingsSearchSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);
    return SettingsSection(
      title: loc.search,
      colors: colors,
      showDividers: true,
      children: [
        _SearchExpandToggle(colors: colors),
        _RebuildIndexTile(colors: colors),
      ],
    );
  }
}

/// Vīmaṃsā (AI Q&A) + Gavesana (AI search) settings section.
///
/// Gavesana runs on the cloud AI (same settings as Vīmaṃsā), so both share
/// a single configuration — one tile opens the shared AI settings sheet;
/// no on-device asset downloads anymore.
class SettingsAiSection extends ConsumerWidget {
  const SettingsAiSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);
    return SettingsSection(
      title: loc.vimamsa,
      colors: colors,
      children: [
        _SettingsTile(
          icon: Icons.question_answer,
          title: loc.vimamsaSettings,
          subtitle: loc.aiQaSettingsSubtitle,
          onTap: () => showAiQaSettingsSheet(context),
        ),
        const McpSettingsTile(),
      ],
    );
  }
}

/// Feature Guide entry — its own section near the top, so it is never buried
/// inside another group on either platform.
class SettingsFeatureGuideSection extends StatelessWidget {
  const SettingsFeatureGuideSection({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);
    return SettingsSection(
      title: loc.featureGuide,
      colors: colors,
      children: [
        _SettingsTile(
          icon: Icons.explore_outlined,
          title: loc.featureGuide,
          subtitle: loc.featureGuideSubtitle,
          onTap: () => context.push(AppRoutes.featureGuide),
        ),
      ],
    );
  }
}

/// Account section: cloud sync (Google account + annotation sync status).
class SettingsAccountSection extends StatelessWidget {
  const SettingsAccountSection({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);
    return SettingsSection(
      title: loc.account,
      colors: colors,
      showDividers: true,
      children: [
        // Cloud sync: Google account + annotation sync status.
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 4),
          child: AccountSyncTile(),
        ),
      ],
    );
  }
}

/// System section: feature guide, help, reset data, about.
class SettingsSystemSection extends ConsumerWidget {
  const SettingsSystemSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);
    final settings = ref.watch(settingsProvider);
    return SettingsSection(
      title: loc.system,
      colors: colors,
      showDividers: true,
      children: [
        _SystemSwitchTile(
          colors: colors,
          icon: Icons.bar_chart_outlined,
          title: loc.usageStatistics,
          subtitle: loc.usageStatisticsSubtitle,
          value: settings.analyticsEnabled,
          onChanged: (v) =>
              ref.read(settingsProvider.notifier).setAnalyticsEnabled(v),
        ),
        _SystemSwitchTile(
          colors: colors,
          icon: Icons.bug_report_outlined,
          title: loc.crashReports,
          subtitle: loc.crashReportsSubtitle,
          value: settings.crashReportsEnabled,
          onChanged: (v) =>
              ref.read(settingsProvider.notifier).setCrashReportsEnabled(v),
        ),
        _SettingsTile(
          icon: Icons.feedback_outlined,
          title: loc.feedback,
          subtitle: loc.sendFeedback,
          onTap: () => context.push('/settings/help'),
        ),
        const StorageLocationTile(),
        ResetDataTile(),
        _SettingsTile(
          icon: Icons.info,
          title: loc.about,
          onTap: () => showEpitakaAboutDialog(context),
        ),
      ],
    );
  }
}

/// Languages shown in the picker — derived from the registry
/// (`AppStrings.supportedCodes`), so adding a language file to
/// `core/utils/l10n/` automatically adds it to this menu.
final List<AppLanguage> _supportedLanguages = [
  for (final code in AppStrings.supportedCodes)
    AppLanguage.values.firstWhere(
      (l) => l.code == code,
      orElse: () => AppLanguage.english,
    ),
];

/// ── Language Picker Tile ──────────────────────────────────────────────

class _LanguagePickerTile extends ConsumerWidget {
  final ColorScheme colors;

  const _LanguagePickerTile({required this.colors});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final loc = AppLocalizations.of(context);
    final currentLang = settings.appLanguage;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: AppDimensions.md,
      ),
      child: Row(
        children: [
          Icon(Icons.language, color: colors.primary),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Text(
              loc.language,
              style: AppTypography.labelMedium.copyWith(
                color: colors.onSurface,
              ),
            ),
          ),
          PopupMenuButton<AppLanguage>(
            initialValue: currentLang,
            onSelected: (lang) {
              ref.read(settingsProvider.notifier).setAppLanguage(lang);
            },
            itemBuilder: (context) => [
              for (final lang in _supportedLanguages)
                PopupMenuItem(
                  value: lang,
                  child: Text(loc.appLanguageName(lang)),
                ),
            ],
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  loc.appLanguageName(currentLang),
                  style: AppTypography.labelSmall.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  const _SettingsTile({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final titleStyle = AppTypography.labelMedium.copyWith(
      color: colors.onSurface,
    );
    final subtitleStyle = AppTypography.labelSmall.copyWith(
      color: colors.onSurfaceVariant,
    );

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppDimensions.md,
          vertical: AppDimensions.md,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // The trailing subtitle is a short hint; when it is long (e.g. a
            // verbose translation on a narrow phone) the unconstrained Text
            // squeezes the title's Expanded slot to nothing, which looks
            // broken. Strip the subtitle unless the title and subtitle both
            // fit beside the icon and chevron.
            final showSubtitle =
                subtitle != null &&
                _titleAndSubtitleFit(
                  constraints.maxWidth,
                  title,
                  titleStyle,
                  subtitle!,
                  subtitleStyle,
                  Directionality.of(context),
                  MediaQuery.textScalerOf(context),
                );
            return Row(
              children: [
                Icon(icon, color: colors.primary),
                const SizedBox(width: AppDimensions.md),
                Expanded(child: Text(title, style: titleStyle)),
                if (showSubtitle)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      subtitle!,
                      style: subtitleStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Whether [title] and [subtitle] fit side-by-side with the icon and
  /// chevron. Fixed-width items in the row: icon (24), gap after it (md),
  /// a small gap before the subtitle (8), the subtitle's right padding (8),
  /// and the chevron (24). When they don't fit, the subtitle is stripped so
  /// the title always keeps the full row.
  bool _titleAndSubtitleFit(
    double available,
    String title,
    TextStyle titleStyle,
    String subtitle,
    TextStyle subtitleStyle,
    TextDirection direction,
    TextScaler textScaler,
  ) {
    const fixed = 24.0 + AppDimensions.md + 8.0 + 8.0 + 24.0;
    return _textWidth(title, titleStyle, direction, textScaler) +
            _textWidth(subtitle, subtitleStyle, direction, textScaler) +
            fixed <=
        available;
  }

  double _textWidth(
    String text,
    TextStyle style,
    TextDirection direction,
    TextScaler textScaler,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: 1,
      textDirection: direction,
      textScaler: textScaler,
    )..layout();
    return painter.width;
  }
}

/// Script picker tile with popup menu selection.
class _ScriptPickerTile extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final colors = Theme.of(context).colorScheme;
    final currentScript = settings.paliScript;
    final loc = AppLocalizations.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: AppDimensions.md,
      ),
      child: Row(
        children: [
          Icon(Icons.translate, color: colors.primary),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Text(
              loc.script,
              style: AppTypography.labelMedium.copyWith(
                color: colors.onSurface,
              ),
            ),
          ),
          PopupMenuButton<Script>(
            initialValue: currentScript,
            onSelected: (script) {
              ref.read(settingsProvider.notifier).setPaliScript(script);
            },
            itemBuilder: (context) => [
              for (final info in listOfScripts)
                PopupMenuItem(
                  value: info.script,
                  child: Text(_scriptLabel(info)),
                ),
            ],
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _currentScriptLabel(currentScript),
                  style: AppTypography.labelSmall.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _scriptLabel(ScriptInfo info) {
    return '${info.nameInLocale} (${info.script.englishName})';
  }

  String _currentScriptLabel(Script script) {
    for (final info in listOfScripts) {
      if (info.script == script) return info.nameInLocale;
    }
    return script.englishName;
  }
}

/// Library expand level tile with popup menu selection.
class _LibraryExpandTile extends ConsumerWidget {
  final ColorScheme colors;

  const _LibraryExpandTile({required this.colors});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final current = settings.libraryExpandLevel;
    final loc = AppLocalizations.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: AppDimensions.md,
      ),
      child: Row(
        children: [
          Icon(Icons.unfold_more, color: colors.primary),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  loc.libraryBrowser,
                  style: AppTypography.labelMedium.copyWith(
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  loc.defaultExpandLevel,
                  style: AppTypography.labelSmall.copyWith(
                    color: colors.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuButton<LibraryExpandLevel>(
            initialValue: current,
            onSelected: (level) {
              ref.read(settingsProvider.notifier).setLibraryExpandLevel(level);
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: LibraryExpandLevel.collapsed,
                child: Row(
                  children: [
                    Icon(
                      Icons.unfold_less,
                      size: 18,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Text(loc.collapsed),
                  ],
                ),
              ),
              PopupMenuItem(
                value: LibraryExpandLevel.category,
                child: Row(
                  children: [
                    Icon(Icons.unfold_more, size: 18, color: colors.primary),
                    const SizedBox(width: 8),
                    Text(loc.category),
                  ],
                ),
              ),
              PopupMenuItem(
                value: LibraryExpandLevel.expand,
                child: Row(
                  children: [
                    Icon(
                      Icons.unfold_more_double,
                      size: 18,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Text(loc.expand),
                  ],
                ),
              ),
            ],
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _expandLabel(current, loc),
                  style: AppTypography.labelSmall.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _expandLabel(LibraryExpandLevel level, AppLocalizations loc) {
    switch (level) {
      case LibraryExpandLevel.collapsed:
        return loc.collapsed;
      case LibraryExpandLevel.category:
        return loc.category;
      case LibraryExpandLevel.expand:
        return loc.expand;
    }
  }
}

/// Theme picker tile with radio-style selection.
class _ThemePickerTile extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.md,
            vertical: AppDimensions.md,
          ),
          child: Row(
            children: [
              Icon(Icons.palette, color: colors.primary),
              const SizedBox(width: AppDimensions.md),
              Expanded(
                child: Text(
                  loc.theme,
                  style: AppTypography.labelMedium.copyWith(
                    color: colors.onSurface,
                  ),
                ),
              ),
              PopupMenuButton<ThemePreference>(
                initialValue: settings.themePreference,
                onSelected: (pref) {
                  ref.read(settingsProvider.notifier).setThemePreference(pref);
                },
                itemBuilder: (context) => [
                  for (final pref in ThemePreference.displayOrder)
                    PopupMenuItem(
                      value: pref,
                      child: Text(_themeLabel(pref, loc)),
                    ),
                ],
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _themeLabel(settings.themePreference, loc),
                      style: AppTypography.labelSmall.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _themeLabel(ThemePreference pref, AppLocalizations loc) =>
      loc.themeName(pref);
}

/// Switch row matching the other settings tiles (labelMedium title,
/// labelSmall subtitle, leading icon, trailing Switch).
class _SystemSwitchTile extends StatelessWidget {
  final ColorScheme colors;
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SystemSwitchTile({
    required this.colors,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: AppDimensions.md,
      ),
      child: Row(
        children: [
          Icon(icon, color: colors.primary),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.labelMedium.copyWith(
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: AppTypography.labelSmall.copyWith(
                    color: colors.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

/// Toggle for expanding/collapsing search result groups by default.
class _SearchExpandToggle extends ConsumerWidget {
  final ColorScheme colors;

  const _SearchExpandToggle({required this.colors});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expand = ref.watch(expandSearchResultsProvider);
    final loc = AppLocalizations.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: AppDimensions.md,
      ),
      child: Row(
        children: [
          Icon(Icons.unfold_more, color: colors.primary),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Text(
              loc.expandResultsDefault,
              style: AppTypography.labelMedium.copyWith(
                color: colors.onSurface,
              ),
            ),
          ),
          Switch(
            value: expand,
            onChanged: (val) =>
                ref.read(expandSearchResultsProvider.notifier).state = val,
          ),
        ],
      ),
    );
  }
}

/// Button to rebuild the search index, with confirmation dialog.
/// Does NOT auto-trigger the rebuild on mount.
class _RebuildIndexTile extends ConsumerStatefulWidget {
  final ColorScheme colors;

  const _RebuildIndexTile({required this.colors});

  @override
  ConsumerState<_RebuildIndexTile> createState() => _RebuildIndexTileState();
}

class _RebuildIndexTileState extends ConsumerState<_RebuildIndexTile> {
  bool _isRebuilding = false;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: AppDimensions.md,
      ),
      child: Row(
        children: [
          Icon(Icons.refresh, color: widget.colors.primary),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: () => _confirmRebuild(context),
                  child: Text(
                    loc.rebuildSearchIndex,
                    style: AppTypography.labelMedium.copyWith(
                      color: widget.colors.onSurface,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  loc.rebuildSearchIndexSubtitle,
                  style: AppTypography.labelSmall.copyWith(
                    color: widget.colors.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          if (_isRebuilding)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            IconButton(
              icon: const Icon(Icons.play_arrow, size: 20),
              color: widget.colors.primary,
              onPressed: () => _confirmRebuild(context),
              tooltip: loc.rebuildSearchIndex,
            ),
        ],
      ),
    );
  }

  void _confirmRebuild(BuildContext context) {
    final loc = AppLocalizations.of(context);
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(loc.rebuildSearchIndex),
        content: Text(loc.rebuildIndexConfirmDesc),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(loc.cancel),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _triggerRebuild();
            },
            child: Text(loc.rebuildSearchIndex),
          ),
        ],
      ),
    );
  }

  Future<void> _triggerRebuild() async {
    setState(() => _isRebuilding = true);
    await IndexProgressScreen.show(context, resetFirst: false);
    if (mounted) setState(() => _isRebuilding = false);
  }
}
