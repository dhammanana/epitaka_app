import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/translation_version.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_localizations.dart';
import '../../dpd/providers/dictionary_list_provider.dart';
import '../../settings/providers/translation_download_provider.dart';
import '../../settings/services/zip_import_service.dart';
import '../../settings/widgets/settings_section.dart';
import '../models/dictionary_manifest.dart';
import '../models/downloadable_dictionary.dart';
import '../providers/dictionary_manifest_provider.dart';
import '../services/dictionary_installer.dart';

/// Settings section for downloading, updating and deleting dictionaries.
/// The downloaded dictionaries are then ordered and switched on/off in the
/// existing [Dictionaries] list section.
class DictionaryDownloadsSection extends ConsumerStatefulWidget {
  const DictionaryDownloadsSection({super.key});

  @override
  ConsumerState<DictionaryDownloadsSection> createState() =>
      _DictionaryDownloadsSectionState();
}

class _DictionaryDownloadsSectionState
    extends ConsumerState<DictionaryDownloadsSection> {
  bool _manifestLoading = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);
    final merged = ref.watch(mergedDictionaryVersionsProvider);
    final manifest = ref.watch(dictionaryManifestProvider).valueOrNull;
    final downloadStates = ref.watch(translationDownloadProvider);

    return SettingsSection(
      title: loc.dictionaryDownloads,
      colors: colors,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.md,
            AppDimensions.md,
            AppDimensions.md,
            AppDimensions.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  loc.dictionaryDownloadsHelp,
                  style: AppTypography.labelSmall.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: _manifestLoading
                    ? null
                    : () async {
                        setState(() => _manifestLoading = true);
                        ref.invalidate(dictionaryManifestProvider);
                        ref.invalidate(mergedDictionaryVersionsProvider);
                        await Future.delayed(const Duration(milliseconds: 500));
                        if (mounted && context.mounted) {
                          setState(() => _manifestLoading = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(loc.updateCheckComplete),
                              behavior: SnackBarBehavior.floating,
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        }
                      },
                icon: _manifestLoading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh, size: 15),
                label: Text(loc.check),
                style: TextButton.styleFrom(
                  foregroundColor: colors.primary,
                  backgroundColor: colors.primary.withValues(alpha: 0.1),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ),
        merged.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(AppDimensions.lg),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
          error: (e, _) => Padding(
            padding: const EdgeInsets.all(AppDimensions.md),
            child: Text(
              '${loc.error} $e',
              style: AppTypography.labelSmall.copyWith(color: colors.error),
            ),
          ),
          data: (versions) {
            if (versions.isEmpty) {
              return Padding(
                padding: const EdgeInsets.all(AppDimensions.md),
                child: Text(
                  loc.noDictionariesFound,
                  style: AppTypography.labelSmall.copyWith(
                    color: colors.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              );
            }
            final grouped = <String, List<DownloadableDictionaryVersion>>{};
            for (final v in versions) {
              grouped.putIfAbsent(v.languageCode, () => []).add(v);
            }
            final codes = grouped.keys.toList()..sort();
            return Column(
              children: [
                for (final code in codes) ...[
                  _LanguageHeader(
                    code: code,
                    manifest: manifest,
                    colors: colors,
                  ),
                  for (final v in grouped[code]!) ...[
                    _DictionaryVersionTile(
                      version: v,
                      state:
                          downloadStates[dictionaryDownloadKey(v)] ??
                          const TranslationDownloadState(),
                      colors: colors,
                    ),
                  ],
                ],
              ],
            );
          },
        ),
        const SizedBox(height: AppDimensions.sm),
      ],
    );
  }
}

class _LanguageHeader extends StatelessWidget {
  const _LanguageHeader({
    required this.code,
    required this.manifest,
    required this.colors,
  });

  final String code;
  final DictionaryManifest? manifest;
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) {
    final english = manifest != null
        ? dictionaryLanguageEnglishName(manifest!, code)
        : TranslationLanguageRegistry.englishName(code);
    final native = manifest != null
        ? dictionaryLanguageNativeName(manifest!, code)
        : TranslationLanguageRegistry.nativeName(code);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        AppDimensions.sm,
        0,
        2,
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              code.toUpperCase(),
              style: AppTypography.labelSmall.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w700,
                fontSize: 10,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              '$english · $native',
              style: AppTypography.labelSmall.copyWith(
                color: colors.onSurface,
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _DictionaryVersionTile extends ConsumerStatefulWidget {
  const _DictionaryVersionTile({
    required this.version,
    required this.state,
    required this.colors,
  });

  final DownloadableDictionaryVersion version;
  final TranslationDownloadState state;
  final ColorScheme colors;

  @override
  ConsumerState<_DictionaryVersionTile> createState() =>
      _DictionaryVersionTileState();
}

class _DictionaryVersionTileState
    extends ConsumerState<_DictionaryVersionTile> {
  bool _hasUpdate = false;

  @override
  void initState() {
    super.initState();
    _checkUpdate();
  }

  @override
  void didUpdateWidget(covariant _DictionaryVersionTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    final downloadFinished =
        oldWidget.state.status != widget.state.status &&
        (widget.state.status == DownloadStatus.completed ||
            widget.state.status == DownloadStatus.cancelled);
    if (oldWidget.version.updatedAt != widget.version.updatedAt ||
        oldWidget.version.isAvailable != widget.version.isAvailable ||
        downloadFinished) {
      _checkUpdate();
    }
  }

  Future<void> _checkUpdate() async {
    final has = await isDictionaryUpdateAvailable(widget.version);
    if (mounted && has != _hasUpdate) setState(() => _hasUpdate = has);
  }

  void _download() {
    installDictionary(ref, widget.version);
  }

  Future<void> _delete() async {
    final loc = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(loc.deleteTranslationTitle),
        content: Text(
          '${loc.deleteTranslationConfirm} "${widget.version.displayName}"?\\n'
          '${loc.deleteTranslationRemoveDb}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(loc.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(loc.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ok = await deleteDictionaryVersion(widget.version, ref: ref);
    if (!ok || !mounted) return;
    ref.invalidate(localDictionaryVersionsProvider);
    ref.invalidate(mergedDictionaryVersionsProvider);
    ref.invalidate(dictionaryAvailableProvider);
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final colors = widget.colors;
    final v = widget.version;
    final st = widget.state;
    final busy =
        st.status == DownloadStatus.downloading ||
        st.status == DownloadStatus.extracting;

    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        4,
        AppDimensions.md,
        4,
      ),
      padding: const EdgeInsets.all(AppDimensions.sm + 2),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            v.displayName,
                            style: AppTypography.labelSmall.copyWith(
                              color: colors.onSurface,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (v.isDefault) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              loc.defaultLabel,
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: colors.primary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      v.filename,
                      style: AppTypography.labelSmall.copyWith(
                        color: colors.onSurfaceVariant,
                        fontSize: 10,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (busy) ...[
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: () => ref
                      .read(translationDownloadProvider.notifier)
                      .cancelDownload(dictionaryDownloadKey(v)),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.error.withValues(alpha: 0.1),
                    ),
                    child: Icon(Icons.stop, size: 14, color: colors.error),
                  ),
                ),
              ] else if (!v.isAvailable && v.hasDownloadUrl) ...[
                _SmallAction(
                  label: loc.dictionaryImport,
                  icon: Icons.folder_open,
                  colors: colors,
                  onTap: () => importZipWithPicker(
                    ref: ref,
                    title: loc.dpdImportFromFile,
                    versionKey: dictionaryDownloadKey(v),
                    install: (path) => importDictionaryZip(ref, v, path),
                  ),
                ),
                const SizedBox(width: 4),
                _SmallAction(
                  label: loc.download,
                  icon: Icons.download,
                  colors: colors,
                  onTap: _download,
                ),
              ] else if (v.isAvailable) ...[
                if (_hasUpdate && v.hasDownloadUrl) ...[
                  _SmallAction(
                    label: loc.update,
                    icon: Icons.system_update,
                    colors: colors,
                    onTap: _download,
                  ),
                  const SizedBox(width: 4),
                ],
                InkWell(
                  onTap: _delete,
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.error.withValues(alpha: 0.08),
                    ),
                    child: Icon(
                      Icons.delete_outline,
                      size: 15,
                      color: colors.error.withValues(alpha: 0.75),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (st.status == DownloadStatus.downloading ||
              st.status == DownloadStatus.extracting) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: st.status == DownloadStatus.extracting
                    ? null
                    : st.progress,
                minHeight: 4,
                backgroundColor: colors.surfaceContainerHighest,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              st.status == DownloadStatus.extracting
                  ? loc.installing
                  : '${(st.progress * 100).toStringAsFixed(0)}%',
              style: AppTypography.labelSmall.copyWith(
                color: colors.primary,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (st.status == DownloadStatus.error && st.errorMessage != null) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: colors.error.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                st.errorMessage!,
                style: AppTypography.labelSmall.copyWith(
                  color: colors.error,
                  fontSize: 10,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SmallAction extends StatelessWidget {
  const _SmallAction({
    required this.label,
    required this.icon,
    required this.colors,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final ColorScheme colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: colors.primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: colors.primary),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: colors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
