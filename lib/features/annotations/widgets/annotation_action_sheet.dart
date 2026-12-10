// lib/features/annotations/widgets/annotation_action_sheet.dart
//
// The action sheet for one existing annotation: change the highlight color,
// edit its note, delete it (with a trash icon). Shared by the annotations
// overview (long-press / ⋮ / right-click) and by tapping a painted highlight
// in the reader.

import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_localizations.dart';
import '../models/annotation.dart';
import 'highlight_palette.dart' show HighlightColorPickerSwatch;

/// Show the action sheet for [annotation]. Each callback fires on its own item
/// tap, after the sheet is dismissed. Omit [onOpenReader] where the annotation
/// is already open (the reader), so that row is hidden.
Future<void> showAnnotationActionSheet(
  BuildContext context, {
  required Annotation annotation,
  required ValueChanged<HighlightColor> onChangeColor,
  required VoidCallback onEditNote,
  required VoidCallback onDelete,
  VoidCallback? onOpenReader,
}) {
  final loc = AppLocalizations.of(context);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    builder: (sheetContext) => AnnotationActionSheet(
      annotation: annotation,
      loc: loc,
      onOpenReader: onOpenReader == null
          ? null
          : () {
              Navigator.of(sheetContext).pop();
              onOpenReader();
            },
      onChangeColor: (color) {
        Navigator.of(sheetContext).pop();
        onChangeColor(color);
      },
      onEditNote: () {
        Navigator.of(sheetContext).pop();
        onEditNote();
      },
      onDelete: () {
        Navigator.of(sheetContext).pop();
        onDelete();
      },
    ),
  );
}

class AnnotationActionSheet extends StatelessWidget {
  final Annotation annotation;
  final AppLocalizations loc;
  final VoidCallback? onOpenReader;
  final ValueChanged<HighlightColor> onChangeColor;
  final VoidCallback onEditNote;
  final VoidCallback onDelete;

  const AnnotationActionSheet({
    super.key,
    required this.annotation,
    required this.loc,
    required this.onChangeColor,
    required this.onEditNote,
    required this.onDelete,
    this.onOpenReader,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final a = annotation;
    final isBookmark = a.isBookmark;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppDimensions.sm),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header — type icon + label
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Row(
                children: [
                  Icon(
                    isBookmark ? Icons.bookmark : Icons.edit_note,
                    size: 18,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      a.displayLabel(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.labelMedium.copyWith(
                        color: colors.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (!isBookmark) ...[
              // Color row — tap a swatch to change the highlight color; the
              // rainbow swatch at the end opens the full palette picker.
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Text(
                      loc.changeColor,
                      style: AppTypography.labelSmall.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 12),
                    for (final c in HighlightColor.quick)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _ColorSwatch(
                          color: c,
                          selected: c == a.color,
                          onTap: () => onChangeColor(c),
                        ),
                      ),
                    HighlightColorPickerSwatch(
                      initialColor: a.color,
                      size: 28,
                      onColorPicked: onChangeColor,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              ListTile(
                dense: true,
                leading: const Icon(Icons.edit_note),
                title: Text(a.hasNote ? loc.editNoteLabel : loc.addNote),
                onTap: onEditNote,
              ),
            ],
            if (onOpenReader != null)
              ListTile(
                dense: true,
                leading: const Icon(Icons.menu_book_outlined),
                title: Text(loc.openInReader),
                onTap: onOpenReader,
              ),
            const Divider(height: 1),
            ListTile(
              dense: true,
              leading: Icon(Icons.delete_outline, color: colors.error),
              title: Text(
                loc.delete,
                style: TextStyle(
                  color: colors.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

/// A tappable color dot inside the action sheet.
class _ColorSwatch extends StatelessWidget {
  final HighlightColor color;
  final bool selected;
  final VoidCallback onTap;

  const _ColorSwatch({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: color.swatch,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? colors.onSurface : colors.outlineVariant,
            width: selected ? 2.5 : 1,
          ),
        ),
        child: selected
            ? const Icon(Icons.check, size: 15, color: Colors.black87)
            : null,
      ),
    );
  }
}
