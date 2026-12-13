import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../core/providers/settings_provider.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_localizations.dart';
import '../../../core/utils/pali_text_utils.dart'
    show convertPaliToScript, scriptFontFamily;
import '../services/font_library_service.dart';
import '../services/font_validation.dart';

const _paliSample = 'Sabbe sattā sukhitā hontu, sabbe sattā averā hontu.';

const _fontTypeGroup = XTypeGroup(
  label: 'Font',
  extensions: ['ttf', 'otf'],
  mimeTypes: [
    'font/ttf',
    'font/otf',
    'application/font-sfnt',
    'application/vnd.ms-opentype',
  ],
);

/// The folder the font dialog should open in: the system's main font folder,
/// the first that exists. Null on Android and iOS, which have no browsable
/// font folder, so their document picker keeps its own last location.
///
/// The per-user folders (`~/.local/share/fonts`, `~/Library/Fonts`, the
/// per-user Windows folder) are not used: they hold whatever apps and font
/// managers dropped there, and the owner expects the main one.
Future<String?> _initialFontDirectory() async {
  try {
    final List<String> candidates;
    if (Platform.isLinux) {
      candidates = ['/usr/share/fonts', '/usr/local/share/fonts'];
    } else if (Platform.isMacOS) {
      candidates = ['/System/Library/Fonts', '/Library/Fonts'];
    } else if (Platform.isWindows) {
      final windir = Platform.environment['WINDIR'] ?? r'C:\Windows';
      candidates = [p.join(windir, 'Fonts')];
    } else {
      return null;
    }
    for (final dir in candidates) {
      if (await Directory(dir).exists()) return dir;
    }
    return null;
  } catch (_) {
    return null;
  }
}

/// Shows why a picked file was refused. A dialog, not a snack bar: the
/// import starts inside the font picker sheet, which covers the bottom of the
/// screen where a snack bar would appear.
Future<void> _showImportError(BuildContext context, String message) {
  final loc = AppLocalizations.of(context);
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(loc.importFontFailed),
      content: Text(message),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(loc.ok),
        ),
      ],
    ),
  );
}

/// Picks a font file, rejects a bad, damaged or oversized file before doing
/// any work, and returns the new selection after the preview sheet is
/// confirmed.
///
/// Null means the user backed out or the file was rejected; a rejection is
/// also reported on screen, so callers only need to handle null.
Future<ReadingFontFamily?> importCustomFontFromFile(
  BuildContext context, {
  required String sample,
  String? langCode,
}) async {
  final loc = AppLocalizations.of(context);
  XFile? file;
  try {
    file = await openFile(
      acceptedTypeGroups: [_fontTypeGroup],
      initialDirectory: await _initialFontDirectory(),
    );
  } catch (_) {
    if (context.mounted) {
      await _showImportError(context, loc.fontDialogFailed);
    }
    return null;
  }
  if (file == null || !context.mounted) return null;

  Uint8List bytes;
  try {
    // The size is checked before reading, so a huge file is never loaded
    // into memory just to be refused.
    if (await file.length() > maxCustomFontBytes) {
      throw const FontValidationException(FontValidationException.tooLarge);
    }
    bytes = await file.readAsBytes();
  } on FontValidationException catch (e) {
    if (context.mounted) await _showImportError(context, e.message);
    return null;
  } catch (_) {
    if (context.mounted) {
      await _showImportError(context, loc.fontFileUnreadable);
    }
    return null;
  }

  final FontFileInfo info;
  try {
    if (isOverSizeCap(bytes)) {
      throw const FontValidationException(FontValidationException.tooLarge);
    }
    info = inspectFont(bytes);
  } on FontValidationException catch (e) {
    if (context.mounted) await _showImportError(context, e.message);
    return null;
  }
  if (!context.mounted) return null;

  final fileName = p.basenameWithoutExtension(file.name).trim();
  return showCustomFontImport(
    context,
    bytes: bytes,
    name: info.name ?? (fileName.isEmpty ? loc.fontFallbackName : fileName),
    sample: sample,
    langCode: langCode,
  );
}

/// Shows the second step of a font import: both samples drawn in the
/// candidate face, then Use font or Cancel.
///
/// Returns the new selection, or null when the user backs out (nothing is
/// stored in that case).
Future<ReadingFontFamily?> showCustomFontImport(
  BuildContext context, {
  required Uint8List bytes,
  required String name,
  required String sample,
  String? langCode,
}) {
  return showModalBottomSheet<ReadingFontFamily>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // A drag closes a sheet with a direct pop that ignores the sheet's
    // PopScope, so a drag during the save would drop the result. Cancel and
    // a tap outside still close it.
    enableDrag: false,
    builder: (_) => _CustomFontImportSheet(
      bytes: bytes,
      name: name,
      sample: sample,
      langCode: langCode,
    ),
  );
}

class _CustomFontImportSheet extends ConsumerStatefulWidget {
  final Uint8List bytes;
  final String name;
  final String sample;
  final String? langCode;

  const _CustomFontImportSheet({
    required this.bytes,
    required this.name,
    required this.sample,
    this.langCode,
  });

  @override
  ConsumerState<_CustomFontImportSheet> createState() =>
      _CustomFontImportSheetState();
}

class _CustomFontImportSheetState
    extends ConsumerState<_CustomFontImportSheet> {
  String? _previewFamily;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _registerPreview();
  }

  Future<void> _registerPreview() async {
    try {
      final family = await FontLibraryService.instance.previewFamily(
        widget.bytes,
      );
      if (mounted) setState(() => _previewFamily = family);
    } catch (_) {
      // Looked up here, not in initState: a build context may not read an
      // inherited widget while its State is still starting.
      if (mounted) {
        setState(() => _error = AppLocalizations.of(context).fontCouldNotLoad);
      }
    }
  }

  Future<void> _import() async {
    if (_busy) return;
    final loc = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final font = await FontLibraryService.instance.importCustom(
        bytes: widget.bytes,
        fallbackName: widget.name,
      );
      if (!mounted) return;
      Navigator.of(context).pop(ReadingFontFamily.custom(font.id, font.name));
    } on FontValidationException catch (e) {
      if (mounted) setState(() => _error = e.localizedMessage(loc));
    } catch (_) {
      if (mounted) setState(() => _error = loc.fontCouldNotSave);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);
    final script = ref.watch(settingsProvider.select((s) => s.paliScript));
    final labelStyle = AppTypography.labelSmall.copyWith(
      color: colors.onSurfaceVariant,
      fontWeight: FontWeight.w700,
      fontSize: 10,
      letterSpacing: 0.4,
    );
    final paliStyle = TextStyle(
      fontFamily: _previewFamily,
      fontFamilyFallback: [?scriptFontFamily(script)],
      fontSize: 17,
      height: 1.5,
      color: colors.onSurface,
    );
    final translationStyle = TextStyle(
      fontFamily: _previewFamily,
      fontFamilyFallback: [
        ReadingFontFamily.serif.bundledFamilyForLanguage(widget.langCode),
      ],
      fontSize: 15,
      height: 1.5,
      color: colors.onSurfaceVariant,
    );

    // A drag or a back press while the font is being saved would drop the
    // result, leaving a stored font that nothing selected.
    return PopScope(
      canPop: !_busy,
      child: FractionallySizedBox(
        heightFactor: 0.6,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.md,
                AppDimensions.md,
                AppDimensions.md,
                AppDimensions.sm,
              ),
              child: Text(
                widget.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.labelMedium.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface,
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_previewFamily == null && _error == null)
                      Padding(
                        padding: const EdgeInsets.only(
                          bottom: AppDimensions.sm,
                        ),
                        child: LinearProgressIndicator(
                          minHeight: 2,
                          color: colors.primary,
                        ),
                      ),
                    Text(loc.customFontPaliPreview, style: labelStyle),
                    const SizedBox(height: 4),
                    Text(
                      convertPaliToScript(_paliSample, script),
                      style: paliStyle,
                    ),
                    // The Pāli card passes no language: its sample is Pāli,
                    // already shown above.
                    if (widget.langCode != null) ...[
                      const SizedBox(height: AppDimensions.md),
                      Text(loc.customFontTranslationPreview, style: labelStyle),
                      const SizedBox(height: 4),
                      Text(widget.sample, style: translationStyle),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: AppDimensions.md),
                      Text(
                        _error!,
                        style: AppTypography.labelSmall.copyWith(
                          color: colors.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppDimensions.md),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.md,
                AppDimensions.sm,
                AppDimensions.md,
                AppDimensions.md,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: Text(loc.cancel),
                    ),
                  ),
                  const SizedBox(width: AppDimensions.sm),
                  Expanded(
                    child: FilledButton(
                      onPressed: _busy || _previewFamily == null
                          ? null
                          : _import,
                      child: Text(loc.useFont),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
