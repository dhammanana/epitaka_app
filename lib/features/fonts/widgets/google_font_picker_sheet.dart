import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/services/google_font_service.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_localizations.dart';
import '../models/custom_font.dart';
import '../providers/font_library_provider.dart';
import '../services/font_library_service.dart';
import 'custom_font_import_sheet.dart';

/// Opens the reading-font picker: the three bundled families first, then any
/// fonts the user imported, then the Google Fonts catalog behind a search
/// field.
///
/// Bundled and imported families are drawn in their own face. A Google
/// family is drawn in its own face only once it is selected: each face
/// downloads on first use, so the rows themselves show the name in the
/// default font. Returns the picked family, or null when dismissed.
Future<ReadingFontFamily?> showReadingFontPicker(
  BuildContext context, {
  required ReadingFontFamily current,
  required String sample,
  String? langCode,
}) {
  return showModalBottomSheet<ReadingFontFamily>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _ReadingFontPicker(
      current: current,
      sample: sample,
      langCode: langCode,
    ),
  );
}

class _ReadingFontPicker extends ConsumerStatefulWidget {
  final ReadingFontFamily current;
  final String sample;
  final String? langCode;

  const _ReadingFontPicker({
    required this.current,
    required this.sample,
    this.langCode,
  });

  @override
  ConsumerState<_ReadingFontPicker> createState() => _ReadingFontPickerState();
}

class _ReadingFontPickerState extends ConsumerState<_ReadingFontPicker> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Imports a font and puts it into use at once, the same as tapping its
  /// row afterwards would.
  Future<void> _importFont() async {
    final library = ref.read(fontLibraryProvider.notifier);
    final picked = await importCustomFontFromFile(
      context,
      sample: widget.sample,
      langCode: widget.langCode,
    );
    if (picked == null) return;
    await library.reload();
    if (!mounted) return;
    Navigator.of(context).pop(picked);
  }

  Future<void> _removeFont(CustomFont font) async {
    final loc = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(loc.fontRemoveTitle),
        content: Text(loc.customFontRemoveMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(loc.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(loc.remove),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final settings = ref.read(settingsProvider.notifier);
    final library = ref.read(fontLibraryProvider.notifier);
    final wasCurrent = widget.current.customId == font.id;
    await FontLibraryService.instance.removeCustom(font.id);
    // Every card on this font goes back to Serif, not only the one that
    // opened the picker.
    await settings.clearCustomFontFamily(font.id);
    await library.reload();
    if (!mounted) return;
    if (wasCurrent) {
      // The parent persists this through the same change callback it uses for
      // any family change; the loaded face itself lingers until restart.
      Navigator.of(context).pop(ReadingFontFamily.serif);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);
    final state = ref.watch(fontLibraryProvider);

    // A search covers every font: the built-in and imported ones that match
    // come first, so typing the name of your own font finds it.
    final query = _query.trim().toLowerCase();
    bool matches(String label) =>
        query.isEmpty || label.toLowerCase().contains(query);
    // An empty search deliberately lists no Google family: the catalog holds
    // hundreds, and drawing each one in its own face starts a download per
    // row, which can stall the whole sheet.
    final googleFonts = query.isEmpty
        ? const <String>[]
        : GoogleFontService.instance.search(_query);

    final customFonts = [
      for (final font in state.customFonts)
        if (matches(font.name)) font,
    ];

    final items = <Object>[
      for (final family in ReadingFontFamily.values)
        if (matches(family.label)) family,
      if (customFonts.isNotEmpty) _Heading(loc.importedFonts),
      ...customFonts,
      const _Heading('GOOGLE FONTS'),
      if (query.isEmpty)
        _Hint(loc.searchGoogleFontsHint)
      else if (googleFonts.isEmpty)
        _Hint(loc.noFontsFound),
      ...googleFonts,
    ];

    return FractionallySizedBox(
      heightFactor: 0.9,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.md,
              AppDimensions.sm,
              AppDimensions.md,
              AppDimensions.sm,
            ),
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _query = v),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: loc.searchFonts,
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        tooltip: loc.clear,
                        onPressed: () {
                          _search.clear();
                          setState(() => _query = '');
                        },
                      ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                isDense: true,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.md,
              0,
              AppDimensions.md,
              AppDimensions.sm,
            ),
            child: _ImportTile(onTap: _importFont),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.md,
                0,
                AppDimensions.md,
                AppDimensions.lg,
              ),
              itemCount: items.length,
              itemBuilder: (context, i) => switch (items[i]) {
                final ReadingFontFamily family => _FontTile(
                  label: family.label,
                  current: widget.current,
                  family: family,
                  sample: widget.sample,
                ),
                final CustomFont font => _FontTile(
                  label: font.name,
                  current: widget.current,
                  family: ReadingFontFamily.custom(font.id, font.name),
                  sample: widget.sample,
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, size: 18),
                    tooltip: loc.remove,
                    onPressed: () => _removeFont(font),
                  ),
                ),
                final _Heading heading => _SectionHeader(title: heading.title),
                final _Hint hint => Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppDimensions.lg,
                    ),
                    child: Text(
                      hint.text,
                      style: AppTypography.labelSmall.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                final String name => _FontTile(
                  label: name,
                  current: widget.current,
                  family: ReadingFontFamily.google(name),
                  sample: widget.sample,
                ),
                _ => const SizedBox.shrink(),
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// A section title row in the picker list.
class _Heading {
  final String title;

  const _Heading(this.title);
}

/// A centred note row in the picker list (search hint, no matches).
class _Hint {
  final String text;

  const _Hint(this.text);
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 14, 2, 6),
      child: Text(
        title.toUpperCase(),
        style: AppTypography.labelSmall.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w700,
          fontSize: 10,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _ImportTile extends StatelessWidget {
  final VoidCallback onTap;

  const _ImportTile({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.primary.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            Icon(Icons.add, size: 18, color: colors.primary),
            const SizedBox(width: 8),
            Text(
              loc.importFont,
              style: AppTypography.labelMedium.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One family row: the name drawn in that family, ticked when in use. The
/// selected row also shows [sample] in the reading script, which reveals
/// missing glyphs before the sheet is dismissed.
class _FontTile extends StatelessWidget {
  final String label;
  final ReadingFontFamily family;
  final ReadingFontFamily current;
  final String sample;
  final Widget? trailing;

  const _FontTile({
    required this.label,
    required this.family,
    required this.current,
    required this.sample,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final selected = family == current;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => Navigator.of(context).pop(family),
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: EdgeInsets.fromLTRB(12, 8, trailing == null ? 12 : 4, 8),
        decoration: BoxDecoration(
          color: selected
              ? colors.primary.withValues(alpha: 0.1)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? colors.primary.withValues(alpha: 0.5)
                : colors.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      // A Google family's face downloads on first use, so only
                      // the selected row draws in it. Bundled and imported
                      // families are already on the device.
                      fontFamily: family.isGoogleFont && !selected
                          ? null
                          : family.fontFamily,
                      fontSize: 17,
                      color: selected ? colors.primary : colors.onSurface,
                    ),
                  ),
                  if (selected) ...[
                    const SizedBox(height: 2),
                    Text(
                      sample,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: family.fontFamily,
                        fontSize: 13,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_circle, size: 18, color: colors.primary),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
