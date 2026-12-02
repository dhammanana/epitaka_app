import 'dart:io' show File;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/translation_version.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimensions.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/app_localizations.dart';
import '../../core/utils/startup_timing.dart';
import '../../features/guide/widgets/feature_guide_while_waiting.dart';
import '../../features/settings/providers/translation_download_provider.dart';
import '../../features/settings/services/zip_import_service.dart';
import '../../features/settings/widgets/color_picker_section.dart';
import '../dpd/providers/dpd_database_provider.dart';
import '../dpd/services/dpd_installer.dart';
import '../dpd/widgets/dpd_download_control.dart';
import 'index_controller.dart';
import 'index_state.dart';
import 'indexing_provider.dart';

/// A gate widget that checks whether the FTS index is built.
///
/// - If the index is ready, [child] is shown.
/// - If not, the index build setup wizard is shown instead, guiding the user
///   to download translations and build the search index.
class IndexGate extends ConsumerStatefulWidget {
  final Widget child;

  const IndexGate({super.key, required this.child});

  @override
  ConsumerState<IndexGate> createState() => _IndexGateState();
}

class _IndexGateState extends ConsumerState<IndexGate>
    with SingleTickerProviderStateMixin {
  /// Whether the controller has completed its initial check.
  bool _initialCheckDone = false;

  /// Whether the "gate opened" startup milestone has been logged.
  bool _gateOpenedLogged = false;

  /// Animation controller for step transitions.
  late final AnimationController _animCtrl;
  late final Animation<double> _fadeAnim;

  /// When set, the inline color picker is shown instead of the normal wizard.
  _ColorPickerConfig? _colorPickerConfig;

  /// Required databases whose download this screen has already started on
  /// its own, so a rebuild never starts a second transfer for the same file.
  final Set<String> _autoDownloadStarted = <String>{};

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeInOut);
    _animCtrl.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() => _initialCheckDone = true);
        ref.read(indexControllerProvider.notifier).checkStatus();
      }
    });
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(indexControllerProvider);
    debugPrint(
      '[INDEX_GATE] build: status=${state.status}, built=${state.isBuilt}, building=${state.isBuilding}',
    );

    // Listen for download completions and invalidate FTS required-asset
    // providers so the "all ready" check re-evaluates.
    ref.listen(translationDownloadProvider, (prev, next) {
      final completedNow = next.entries.any(
        (e) =>
            e.value.status == DownloadStatus.completed &&
            (prev?[e.key]?.status != DownloadStatus.completed),
      );
      if (completedNow) {
        ref.invalidate(ftsRequiredCoreAssetsProvider);
        ref.invalidate(ftsRequiredTranslationsProvider);
        ref.invalidate(ftsAllRequiredReadyProvider);
      }
    });

    if (state.isBuilt) {
      // An upgrade from a version that used the old DPD file: the new one is
      // downloaded before the app opens, with no way past (user decision).
      // A reload keeps the previous value, so a later swap never closes the
      // app behind this screen.
      final dpd = ref.watch(dpdFileInstalledProvider);
      if (dpd.valueOrNull == false) {
        return _gateShell(_buildDpdRequired());
      }
      if (!dpd.hasValue && !dpd.hasError) {
        return _gateShell(_buildLoadingScreen());
      }
      if (!_gateOpenedLogged) {
        _gateOpenedLogged = true;
        StartupTiming.mark('index gate opened (app ready)');
      }
      return widget.child;
    }

    // While the DB check hasn't finished, stay on loading — never show the
    // setup wizard optimistically (that was the startup flash).
    if (!_initialCheckDone || state.isChecking) {
      return _gateShell(_buildLoadingScreen());
    }

    if (state.isBuilding) {
      return _gateShell(_buildBuildStep(state));
    }

    if (state.status == IndexStatus.error) {
      return _gateShell(_buildErrorScreen(state));
    }

    if (state.status == IndexStatus.notBuilt) {
      return _gateShell(_buildSetupWizard(state));
    }

    return _gateShell(_buildLoadingScreen());
  }

  /// Wrap a gate page in a nested [Navigator] (which owns an [Overlay]).
  ///
  /// The gate is installed in `MaterialApp.router(builder: ...)` and replaces
  /// the router [child] until the index is ready — so gate pages live above
  /// MaterialApp but below any Navigator/Overlay the router would have
  /// provided. Without this, [Tooltip], [DropdownButton], [PopupMenuButton]
  /// and any `Navigator.of` call inside the wizard throw ("No Overlay widget
  /// found" / "does not include a Navigator") on first run.
  Widget _gateShell(Widget page) {
    // Declarative `pages`, NOT `onGenerateRoute`: the gate swaps its page
    // on every state change (loading → wizard → build progress → error).
    // An imperative Navigator generates its initial route ONCE and keeps
    // showing it across rebuilds, which froze the gate on the very first
    // page ("Checking search index…") forever — the setup wizard was built
    // but never displayed.
    return Navigator(
      pages: [MaterialPage(child: page)],
      onDidRemovePage: (_) {},
    );
  }

  Widget _buildLoadingScreen() {
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search,
              size: 48,
              color: colors.primary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: AppDimensions.md),
            Text(
              loc.checkingIndex,
              style: AppTypography.labelMedium.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppDimensions.sm),
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: colors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDpdRequired() {
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);
    final release = ref.watch(dpdLatestReleaseProvider).valueOrNull;
    // Unpacking is all that is left of an import, which downloads nothing, so
    // the size of the download no longer applies.
    final unpacking =
        ref.watch(
          translationDownloadProvider.select(
            (all) => all[kDpdDownloadKey]?.status,
          ),
        ) ==
        DownloadStatus.extracting;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppDimensions.marginMobile),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.menu_book, size: 48, color: colors.primary),
                  const SizedBox(height: AppDimensions.md),
                  Text(
                    loc.dpdNewDatabaseTitle,
                    textAlign: TextAlign.center,
                    style: AppTypography.headlineSmall.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppDimensions.sm),
                  Text(
                    loc.dpdNewDatabaseBody,
                    textAlign: TextAlign.center,
                    style: AppTypography.labelMedium.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppDimensions.md),
                  Text(
                    loc.dpdNewDatabaseMustDownload,
                    textAlign: TextAlign.center,
                    style: AppTypography.labelMedium.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  if (release != null && !unpacking) ...[
                    const SizedBox(height: AppDimensions.md),
                    Text(
                      loc.dpdDownloadSize(formatDpdSize(release.size)),
                      textAlign: TextAlign.center,
                      style: AppTypography.labelSmall.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppDimensions.lg),
                  DpdDownloadControl(release: release, centered: true),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorScreen(IndexState state) {
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppDimensions.marginMobile),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline, size: 64, color: colors.error),
                const SizedBox(height: AppDimensions.md),
                Text(
                  loc.somethingWentWrong,
                  style: AppTypography.headlineSmall.copyWith(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppDimensions.sm),
                Text(
                  state.errorMessage ?? loc.unknownError,
                  textAlign: TextAlign.center,
                  style: AppTypography.labelSmall.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppDimensions.lg),
                FilledButton.icon(
                  onPressed: () {
                    ref.read(indexControllerProvider.notifier).retry();
                  },
                  icon: const Icon(Icons.refresh),
                  label: Text(loc.retry),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Step 1: Setup Wizard (Download + Colors) ────────────────────────

  Widget _buildSetupWizard(IndexState state) {
    // Inline color picker takes over the full screen — no nested Scaffold.
    if (_colorPickerConfig != null) {
      return _buildInlineColorPicker();
    }

    final colors = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final loc = AppLocalizations.of(context);
    final settings = ref.watch(settingsProvider);
    final availableAsync = ref.watch(ftsAvailableVersionsProvider);
    final downloadableAsync = ref.watch(ftsDownloadableVersionsProvider);
    final downloadStates = ref.watch(translationDownloadProvider);
    final requiredCoreAsync = ref.watch(ftsRequiredCoreAssetsProvider);
    final requiredTransAsync = ref.watch(ftsRequiredTranslationsProvider);
    final allRequiredReady = ref.watch(ftsAllRequiredReadyProvider);

    // Show loading while manifest is being fetched
    final isLoading =
        availableAsync.isLoading ||
        downloadableAsync.isLoading ||
        requiredCoreAsync.isLoading ||
        requiredTransAsync.isLoading;
    if (isLoading) {
      return _buildWizardLoading(colors);
    }

    // Build version list from async data (data is now available)
    final versions = <TranslationVersion>[];
    availableAsync.whenData((v) => versions.addAll(v));
    downloadableAsync.whenData((v) => versions.addAll(v));
    versions.sort((a, b) {
      final cmp = a.englishName.toLowerCase().compareTo(
        b.englishName.toLowerCase(),
      );
      if (cmp != 0) return cmp;
      return a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
    });

    // Gather required core assets that are not yet installed
    final requiredCoreAssets = <CoreAsset>[];
    requiredCoreAsync.whenData((v) => requiredCoreAssets.addAll(v));
    _autoDownloadRequiredCoreAssets(requiredCoreAssets);

    // Gather required translations that are not yet installed
    final requiredTranslations = <TranslationVersion>[];
    requiredTransAsync.whenData((v) => requiredTranslations.addAll(v));

    // Remove required (compulsory) translations from the optional list
    // so they don't appear twice (once in Required + once in Optional).
    final requiredCodes = requiredTranslations
        .map((v) => '${v.languageCode}_${v.suffix ?? ''}')
        .toSet();
    final optionalVersions = versions
        .where(
          (v) => !requiredCodes.contains('${v.languageCode}_${v.suffix ?? ''}'),
        )
        .toList();

    // Compute all-ready from download states as well — the FutureProvider
    // caches its result and won't re-run until invalidated, but download
    // state updates instantly via the StateNotifier.
    bool coreAllComplete(List<CoreAsset> assets) => assets.every((a) {
      final s = downloadStates[a.slug] ?? const TranslationDownloadState();
      return s.status == DownloadStatus.completed;
    });
    bool transAllComplete(List<TranslationVersion> versions) => versions.every((
      v,
    ) {
      // Must match the key format used in TranslationDownloadNotifier.downloadVersion
      final key = v.suffix != null && v.suffix!.isNotEmpty
          ? '${v.languageCode}_${v.suffix}'
          : v.languageCode;
      final s = downloadStates[key] ?? const TranslationDownloadState();
      return s.status == DownloadStatus.completed;
    });
    final allReady =
        (allRequiredReady.valueOrNull ?? false) ||
        (coreAllComplete(requiredCoreAssets) &&
            transAllComplete(
              requiredTranslations,
            )); // Determine current Pāli and translation colors
    // For selection highlighting, we compare against the LIGHT color from
    // the ColorPair (the user's chosen color), not the resolved
    // brightness-specific color, which in dark mode is a derived variant
    // that won't match any preset.
    final paliColor = settings.paliColorFor(brightness);
    // Translations default to one colour per language; the picker shows the
    // primary language's.
    final transPair = settings.translationColorPairFor(
      settings.primaryTranslationLang,
    );
    final transColor = transPair.resolve(brightness);
    final paliLightColor = settings.paliColorPair.light;
    final transLightColor = transPair.light;

    return Scaffold(
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: Column(
            children: [
              // ── Header ──────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.marginMobile,
                  AppDimensions.lg,
                  AppDimensions.marginMobile,
                  0,
                ),
                child: Column(
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusXl,
                        ),
                      ),
                      child: Icon(
                        Icons.menu_book,
                        size: 36,
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(height: AppDimensions.md),
                    Text(
                      loc.welcomeToEpitaka,
                      style: AppTypography.headlineLarge.copyWith(
                        color: colors.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      loc.downloadRequiredDatabases,
                      style: AppTypography.labelMedium.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      loc.addMoreTranslationsLater,
                      style: AppTypography.labelSmall.copyWith(
                        color: colors.onSurfaceVariant.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppDimensions.lg),

              // ── Scrollable content ──────────────────────────────
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimensions.marginMobile,
                  ),
                  children: [
                    // ── 1. Language first ─────────────────────────
                    _buildLanguageSection(colors),
                    const SizedBox(height: AppDimensions.md),

                    // ── Required Core Assets ──────────────────────
                    if (requiredCoreAssets.isNotEmpty) ...[
                      _buildRequiredSectionLabel(
                        loc.requiredDatabases,
                        loc.requiredDatabasesDesc,
                        colors,
                      ),
                      const SizedBox(height: AppDimensions.sm),
                      ...requiredCoreAssets.map(
                        (asset) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _buildCoreAssetCard(
                            asset: asset,
                            colors: colors,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppDimensions.md),
                    ],

                    // ── Required Translations ─────────────────────
                    if (requiredTranslations.isNotEmpty) ...[
                      _buildRequiredSectionLabel(
                        loc.requiredTranslations,
                        loc.requiredTranslationsDesc,
                        colors,
                      ),
                      const SizedBox(height: AppDimensions.sm),
                      ...requiredTranslations.map(
                        (v) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _buildVersionCard(
                            version: v,
                            colors: colors,
                            isRequired: true,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppDimensions.md),
                    ],

                    // ── Optional translations ─────────────────────
                    Text(
                      loc.optionalTranslations,
                      style: AppTypography.labelMedium.copyWith(
                        color: colors.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppDimensions.sm),
                    if (optionalVersions.isEmpty)
                      _buildNoVersions(colors)
                    else
                      ...optionalVersions.map(
                        (v) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _buildVersionCard(
                            version: v,
                            colors: colors,
                            isRequired: false,
                          ),
                        ),
                      ),

                    const SizedBox(height: AppDimensions.lg),

                    // ── Color pickers ──────────────────────────────
                    Text(
                      loc.textColors,
                      style: AppTypography.labelMedium.copyWith(
                        color: colors.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppDimensions.sm),

                    // Pāli color
                    ColorPickerSection(
                      title: loc.paliTextColor,
                      icon: Icons.format_italic,
                      currentColor: paliColor,
                      selectedColor: paliLightColor,
                      presetColors: kPaliTextPresetColors,
                      colors: colors,
                      onColorSelected: (c) {
                        ref.read(settingsProvider.notifier).setPaliColor(c);
                      },
                      onCustomColor: () {
                        setState(() {
                          _colorPickerConfig = _ColorPickerConfig(
                            currentColor: paliLightColor,
                            label: loc.pickPaliTextColor,
                            onColorPicked: (c) {
                              ref
                                  .read(settingsProvider.notifier)
                                  .setPaliColor(c);
                            },
                          );
                        });
                      },
                    ),
                    const SizedBox(height: AppDimensions.sm),

                    // Translation color
                    ColorPickerSection(
                      title: loc.translationTextColor,
                      icon: Icons.translate,
                      currentColor: transColor,
                      selectedColor: transLightColor,
                      presetColors: kTranslationTextPresetColors,
                      colors: colors,
                      onColorSelected: (c) {
                        ref
                            .read(settingsProvider.notifier)
                            .setTranslationColor(c);
                      },
                      onCustomColor: () {
                        setState(() {
                          _colorPickerConfig = _ColorPickerConfig(
                            currentColor: transLightColor,
                            label: loc.pickTranslationTextColor,
                            onColorPicked: (c) {
                              ref
                                  .read(settingsProvider.notifier)
                                  .setTranslationColor(c);
                            },
                          );
                        });
                      },
                    ),

                    const SizedBox(height: AppDimensions.lg),

                    // ── Fill the waiting gap: Feature Guide preview ──
                    const FeatureGuideWhileWaiting(),
                    const SizedBox(height: AppDimensions.xl),
                  ],
                ),
              ),

              // ── Continue button ────────────────────────────────
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppDimensions.marginMobile,
                    AppDimensions.md,
                    AppDimensions.marginMobile,
                    AppDimensions.md,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: allReady ? () => _startBuild() : null,
                      icon: const Icon(Icons.arrow_forward),
                      label: Text(
                        allReady
                            ? loc.buildSearchIndex
                            : loc.downloadRequiredItemsFirst,
                      ),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            AppDimensions.radiusLg,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLanguageSection(ColorScheme colors) {
    final loc = AppLocalizations.of(context);
    final settings = ref.watch(settingsProvider);
    final current = settings.appLanguage;
    return Container(
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            ),
            child: Icon(Icons.language, size: 22, color: colors.primary),
          ),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Text(
              loc.language,
              style: AppTypography.labelMedium.copyWith(
                color: colors.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          DropdownButton<AppLanguage>(
            value: current,
            underline: const SizedBox.shrink(),
            icon: Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
            onChanged: (lang) {
              if (lang != null) {
                ref.read(settingsProvider.notifier).setAppLanguage(lang);
              }
            },
            items: AppLanguage.values
                .map(
                  (lang) => DropdownMenuItem(
                    value: lang,
                    child: Text(
                      loc.appLanguageName(lang),
                      style: AppTypography.labelMedium.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildRequiredSectionLabel(
    String title,
    String subtitle,
    ColorScheme colors,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: AppTypography.labelMedium.copyWith(
            color: colors.error,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          subtitle,
          style: AppTypography.labelSmall.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildWizardLoading(ColorScheme colors) {
    final loc = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 32,
                height: 32,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: AppDimensions.md),
              Text(
                loc.loadingAvailableTranslations,
                style: AppTypography.labelSmall.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNoVersions(ColorScheme colors) {
    final loc = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.all(AppDimensions.lg),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      ),
      child: Column(
        children: [
          Icon(
            Icons.cloud_off,
            size: 36,
            color: colors.onSurfaceVariant.withValues(alpha: 0.5),
          ),
          const SizedBox(height: AppDimensions.sm),
          Text(
            loc.noTranslationsAvailableShort,
            textAlign: TextAlign.center,
            style: AppTypography.labelSmall.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  /// Build a card for a core asset that needs to be downloaded.
  Widget _buildCoreAssetCard({
    required CoreAsset asset,
    required ColorScheme colors,
  }) {
    final loc = AppLocalizations.of(context);
    final downloadStates = ref.watch(translationDownloadProvider);
    final assetKey = asset.slug;
    final downloadState =
        downloadStates[assetKey] ?? const TranslationDownloadState();

    final isActive =
        downloadState.status == DownloadStatus.downloading ||
        downloadState.status == DownloadStatus.extracting;
    final isComplete = downloadState.status == DownloadStatus.completed;
    final isDpd = asset.slug == kDpdDownloadKey;
    final dpdRelease = isDpd
        ? ref.watch(dpdLatestReleaseProvider).valueOrNull
        : null;
    final size = asset.size ?? dpdRelease?.size;

    return Container(
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(
          color: isComplete
              ? AppColors.successGreen.withValues(alpha: 0.3)
              : colors.error.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isComplete
                  ? AppColors.successGreen.withValues(alpha: 0.15)
                  : colors.errorContainer,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            ),
            child: Center(
              child: isComplete
                  ? Icon(
                      Icons.check_circle,
                      size: 22,
                      color: AppColors.successGreen,
                    )
                  : Icon(Icons.storage, size: 22, color: colors.error),
            ),
          ),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        asset.displayName,
                        style: AppTypography.labelMedium.copyWith(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: colors.error.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusSm,
                        ),
                      ),
                      child: Text(
                        loc.required,
                        style: AppTypography.labelSmall.copyWith(
                          fontSize: 10,
                          color: colors.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  isComplete ? loc.installed : loc.notInstalled,
                  style: AppTypography.labelSmall.copyWith(
                    color: isComplete
                        ? AppColors.successGreen
                        : isActive
                        ? colors.primary
                        : colors.onSurfaceVariant,
                  ),
                ),
                if (size != null && !isComplete && !isActive)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _formatSize(size),
                      style: AppTypography.labelSmall.copyWith(
                        color: colors.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ),
                if (isActive)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: LinearProgressIndicator(
                      // Clamp: a wrong Content-Length must never push the
                      // value above 1.0 (asserts in debug, glitches UI).
                      value:
                          downloadState.status == DownloadStatus.extracting ||
                              downloadState.progress <= 0
                          ? null
                          : downloadState.progress.clamp(0.0, 1.0),
                      minHeight: 3,
                      borderRadius: BorderRadius.circular(2),
                      backgroundColor: colors.surfaceContainerHigh,
                    ),
                  ),
                // A failed download previously looked identical to
                // "not installed" — surface the reason so a retry makes
                // sense (e.g. storage full, connection dropped).
                if (downloadState.status == DownloadStatus.error &&
                    downloadState.errorMessage != null &&
                    !isComplete)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      downloadState.errorMessage!,
                      style: AppTypography.labelSmall.copyWith(
                        color: colors.error,
                        fontSize: 11,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: isActive
                ? IconButton.filledTonal(
                    tooltip: loc.stopLabel,
                    onPressed: () {
                      ref
                          .read(translationDownloadProvider.notifier)
                          .cancelDownload(assetKey);
                    },
                    icon: const Icon(Icons.stop),
                  )
                : isComplete
                ? const SizedBox.shrink()
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton.filledTonal(
                        tooltip: loc.dpdImportFromFile,
                        onPressed: () => _importCoreAsset(asset, isDpd: isDpd),
                        icon: const Icon(Icons.folder_open),
                      ),
                      const SizedBox(width: 4),
                      IconButton.filledTonal(
                        tooltip: loc.download,
                        onPressed: () => _downloadCoreAsset(asset),
                        icon: const Icon(Icons.download),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildVersionCard({
    required TranslationVersion version,
    required ColorScheme colors,
    bool isRequired = false,
  }) {
    final loc = AppLocalizations.of(context);
    // Build version key for download state lookup
    final versionKey = version.suffix != null && version.suffix!.isNotEmpty
        ? '${version.languageCode}_${version.suffix}'
        : version.languageCode;

    final downloadStates = ref.watch(translationDownloadProvider);
    final downloadState =
        downloadStates[versionKey] ?? const TranslationDownloadState();

    final isActive =
        downloadState.status == DownloadStatus.downloading ||
        downloadState.status == DownloadStatus.extracting;
    final isComplete =
        downloadState.status == DownloadStatus.completed || version.isAvailable;

    return Container(
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(
          color: isComplete
              ? AppColors.successGreen.withValues(alpha: 0.3)
              : colors.outlineVariant,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isComplete
                  ? AppColors.successGreen.withValues(alpha: 0.15)
                  : colors.primaryContainer,
              borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            ),
            child: Center(
              child: isComplete
                  ? Icon(
                      Icons.check_circle,
                      size: 22,
                      color: AppColors.successGreen,
                    )
                  : Text(
                      version.languageCode.toUpperCase(),
                      style: AppTypography.labelMedium.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        version.englishName,
                        style: AppTypography.labelMedium.copyWith(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (isRequired && !isComplete) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: colors.error.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(
                            AppDimensions.radiusSm,
                          ),
                        ),
                        child: Text(
                          loc.required,
                          style: AppTypography.labelSmall.copyWith(
                            fontSize: 10,
                            color: colors.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                Row(
                  children: [
                    if (version.displayName.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(right: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: version.isNissaya
                              ? Colors.indigo.withValues(alpha: 0.12)
                              : colors.secondaryContainer,
                          borderRadius: BorderRadius.circular(
                            AppDimensions.radiusSm,
                          ),
                        ),
                        child: Text(
                          version.displayName,
                          style: AppTypography.labelSmall.copyWith(
                            fontSize: 10,
                            color: version.isNissaya
                                ? Colors.indigo
                                : colors.onSecondaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    Text(
                      isComplete
                          ? loc.readyLabel
                          : version.hasDownloadUrl
                          ? loc.notInstalled
                          : loc.comingSoon,
                      style: AppTypography.labelSmall.copyWith(
                        color: isComplete
                            ? AppColors.successGreen
                            : isActive
                            ? colors.primary
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                if (version.fileSize != null && !isComplete && !isActive)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _formatSize(version.fileSize!),
                      style: AppTypography.labelSmall.copyWith(
                        color: colors.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ),
                if (isActive)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: LinearProgressIndicator(
                      // Clamp: a wrong Content-Length must never push the
                      // value above 1.0 (asserts in debug, glitches UI).
                      value:
                          downloadState.status == DownloadStatus.extracting ||
                              downloadState.progress <= 0
                          ? null
                          : downloadState.progress.clamp(0.0, 1.0),
                      minHeight: 3,
                      borderRadius: BorderRadius.circular(2),
                      backgroundColor: colors.surfaceContainerHigh,
                    ),
                  ),
                // A failed download previously looked identical to
                // "not installed" — surface the reason so a retry makes
                // sense (e.g. storage full, connection dropped).
                if (downloadState.status == DownloadStatus.error &&
                    downloadState.errorMessage != null &&
                    !isComplete)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      downloadState.errorMessage!,
                      style: AppTypography.labelSmall.copyWith(
                        color: colors.error,
                        fontSize: 11,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: isActive
                ? IconButton.filledTonal(
                    tooltip: loc.stopLabel,
                    onPressed: () {
                      ref
                          .read(translationDownloadProvider.notifier)
                          .cancelDownload(versionKey);
                    },
                    icon: const Icon(Icons.stop),
                  )
                : !isComplete && version.hasDownloadUrl
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton.filledTonal(
                        tooltip: loc.dpdImportFromFile,
                        onPressed: () => _importVersion(version, versionKey),
                        icon: const Icon(Icons.folder_open),
                      ),
                      const SizedBox(width: 4),
                      IconButton.filledTonal(
                        tooltip: loc.download,
                        onPressed: () {
                          ref
                              .read(translationDownloadProvider.notifier)
                              .downloadVersion(version, ref);
                        },
                        icon: const Icon(Icons.download),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  /// Starts the download of one core asset.
  void _downloadCoreAsset(CoreAsset asset) {
    if (asset.slug == kDpdDownloadKey) {
      installDpdRelease(
        ref,
        release: ref.read(dpdLatestReleaseProvider).valueOrNull,
      );
      return;
    }
    final filename = asset.filename ?? '${asset.slug.replaceAll('_', '-')}.db';
    ref
        .read(translationDownloadProvider.notifier)
        .downloadCoreAsset(
          url: asset.url,
          filename: filename,
          displayName: asset.displayName,
          ref: ref,
          versionKey: asset.slug,
          // Manifest zip size: fallback progress denominator when the
          // server omits Content-Length.
          expectedBytes: asset.size,
          // Continues a stopped transfer instead of starting the hundreds
          // of MB over.
          resume: true,
        );
  }

  /// Starts the downloads of the required databases that are still missing.
  ///
  /// The setup cannot continue until they are installed, so the screen
  /// starts them by itself instead of asking the reader to tap each
  /// download button in turn. An asset is only auto-started while its state
  /// is idle: a running (or stopped, failed, finished) transfer is left
  /// alone, so Stop and Retry keep working and a failure never loops.
  void _autoDownloadRequiredCoreAssets(List<CoreAsset> assets) {
    if (assets.isEmpty) return;
    final states = ref.read(translationDownloadProvider);
    final toStart = <CoreAsset>[];
    for (final asset in assets) {
      final status = states[asset.slug]?.status ?? DownloadStatus.idle;
      if (status != DownloadStatus.idle) continue;
      if (!_autoDownloadStarted.add(asset.slug)) continue;
      toStart.add(asset);
    }
    if (toStart.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final asset in toStart) {
        _downloadCoreAsset(asset);
      }
    });
  }

  /// Installs a zip the reader already has as a core asset, through the same
  /// picker every download in the app uses.
  Future<void> _importCoreAsset(CoreAsset asset, {required bool isDpd}) {
    return importZipWithPicker(
      ref: ref,
      title: AppLocalizations.of(context).dpdImportFromFile,
      versionKey: asset.slug,
      install: (path) async {
        if (isDpd) return importDpdZip(ref, path);
        final filename =
            asset.filename ?? '${asset.slug.replaceAll('_', '-')}.db';
        return ref
            .read(translationDownloadProvider.notifier)
            .importCoreZip(
              zip: File(path),
              filename: filename,
              displayName: asset.displayName,
              ref: ref,
              versionKey: asset.slug,
            );
      },
    );
  }

  /// Installs a zip the reader already has as a translation version.
  Future<void> _importVersion(TranslationVersion version, String versionKey) {
    return importZipWithPicker(
      ref: ref,
      title: AppLocalizations.of(context).dpdImportFromFile,
      versionKey: versionKey,
      install: (path) => ref
          .read(translationDownloadProvider.notifier)
          .importVersionZip(version, ref, path),
    );
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  // ── Step 2: Build Progress ──────────────────────────────────────────

  void _startBuild() {
    _animCtrl.forward(from: 0);
    ref.read(indexControllerProvider.notifier).buildIndex();
  }

  Widget _buildBuildStep(IndexState state) {
    final loc = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final progress = state.progressFraction;
    final phaseColor = state.buildPhase == IndexBuildPhase.indexingCombined
        ? colors.primary
        : state.buildPhase == IndexBuildPhase.loadingTranslations
        ? AppColors.successGreen
        : colors.secondary;

    return Scaffold(
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.all(AppDimensions.marginMobile),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  // Clamp so a tiny/landscape viewport can't produce a
                  // negative minHeight (which asserts in BoxConstraints).
                  minHeight:
                      (constraints.maxHeight - 2 * AppDimensions.marginMobile)
                          .clamp(0.0, double.infinity),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // ── Phase label chip ──────────────────────────────
                    if (state.phaseLabel != null &&
                        state.phaseLabel!.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: phaseColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(
                            AppDimensions.radiusFull,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _phaseIcon(state.buildPhase),
                              size: 16,
                              color: phaseColor,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              state.phaseLabel!,
                              style: AppTypography.labelSmall.copyWith(
                                color: phaseColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),

                    // ── Circular progress ────────────────────────────
                    SizedBox(
                      width: 88,
                      height: 88,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            width: 88,
                            height: 88,
                            child: CircularProgressIndicator(
                              value: progress,
                              strokeWidth: 7,
                              backgroundColor: colors.surfaceContainerHighest,
                              valueColor: AlwaysStoppedAnimation(
                                colors.primary,
                              ),
                              strokeCap: StrokeCap.round,
                            ),
                          ),
                          Text(
                            '${(progress * 100).round()}%',
                            style: AppTypography.headlineSmall.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppDimensions.md),

                    // ── Batch + speed row ────────────────────────────
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (state.batchTotal > 0) ...[
                          Icon(
                            Icons.list_alt,
                            size: 12,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            loc.batchProgress(
                              state.batchCurrent,
                              state.batchTotal,
                            ),
                            style: AppTypography.labelSmall.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: AppDimensions.md),
                        ],
                        if (state.itemsPerSecond >= 1) ...[
                          Icon(
                            Icons.speed,
                            size: 12,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '~${state.itemsPerSecond >= 1000 ? "${(state.itemsPerSecond / 1000).toStringAsFixed(1)}k" : state.itemsPerSecond.round().toString()}/s',
                            style: AppTypography.labelSmall.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: AppDimensions.sm),

                    // ── Linear progress bar ──────────────────────────
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 6,
                        backgroundColor: colors.surfaceContainerHighest,
                        valueColor: AlwaysStoppedAnimation(colors.primary),
                      ),
                    ),

                    // ── Fill the waiting gap: Feature Guide preview ──
                    const SizedBox(height: AppDimensions.lg),
                    const FeatureGuideWhileWaiting(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  IconData _phaseIcon(IndexBuildPhase? phase) {
    switch (phase) {
      case IndexBuildPhase.loadingTranslations:
        return Icons.language;
      case IndexBuildPhase.indexingCombined:
        return Icons.merge;
      default:
        return Icons.build;
    }
  }

  // ── Inline Color Picker ──────────────────────────────────────────────

  /// Replaces the wizard content with a full-screen color picker using the
  /// shared [ColorPickerScreen]. Rendered directly in the widget tree — no
  /// Navigator dependency needed.
  Widget _buildInlineColorPicker() {
    final config = _colorPickerConfig!;
    return ColorPickerScreen(
      title: config.label,
      initialColor: config.currentColor,
      onApply: config.onColorPicked,
      onBack: () => setState(() => _colorPickerConfig = null),
    );
  }
}

/// Configuration for the inline color picker.
class _ColorPickerConfig {
  final Color currentColor;
  final String label;
  final ValueChanged<Color> onColorPicked;

  const _ColorPickerConfig({
    required this.currentColor,
    required this.label,
    required this.onColorPicked,
  });
}
