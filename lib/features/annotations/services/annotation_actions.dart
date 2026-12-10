// lib/features/annotations/services/annotation_actions.dart
//
// User-facing actions that create annotations from the current reader
// selection. Kept OUT of reader_screen.dart so the screen stays thin:
//
//   showHighlightPalette(context, ref, …)  — selection toolbar "Highlight"
//   showNoteEditor(context, ref, …)        — selection toolbar "Note"
//
// Both resolve the selection into anchors via [SelectionAnchorBuilder], then
// persist through the local-first repository (sync happens in the
// background via the sync service).

import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show SelectedContent;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/utils/app_localizations.dart';
import '../../reader/providers/reader_provider.dart';
import '../../reader/utils/reader_word_hit_test.dart'
    show ReaderTextHitResult;
import '../models/annotation.dart';
import '../providers/annotations_provider.dart';
import '../widgets/annotation_action_sheet.dart';
import '../widgets/highlight_palette.dart';
import '../widgets/note_editor_sheet.dart';
import 'annotation_repository.dart';
import 'highlight_interval_resolver.dart';
import 'selection_anchor_builder.dart';

class AnnotationActions {
  AnnotationActions._();

  /// Resolve the current selection into anchor(s). Returns an empty list when
  /// the selection can't be matched to paragraph text.
  static List<SelectionAnchor> resolveSelection({
    required WidgetRef ref,
    required String bookId,
    required SelectedContent? selection,
    required int visibleStartIndex,
    required int visibleEndIndex,
  }) {
    final plainText = selection?.plainText.trim() ?? '';
    if (plainText.isEmpty) return const [];

    final readerState = ref.read(readerDataProvider(bookId));
    if (readerState.paragraphs.isEmpty) return const [];

    final settings = ref.read(settingsProvider);

    try {
      return SelectionAnchorBuilder.buildAnchors(
        paragraphs: readerState.paragraphs,
        plainText: plainText,
        script: settings.paliScript,
        // Exactly the languages the reader draws, and in its order: the
        // anchor builder must mirror the on-screen text order or a
        // selection longer than one line never matches.
        enabledLangCodes: settings.visibleTranslationLangs.toSet(),
        visibleStartIndex: visibleStartIndex,
        visibleEndIndex: visibleEndIndex,
        displayMode: settings.translationDisplayMode,
        showPali: settings.showPali,
        showTranslation: settings.showTranslation,
        showHeadings: settings.showHeadings,
      );
    } catch (e) {
      // A failure here used to crash highlight/note creation silently (no
      // palette, no editor, nothing saved). Surface it as a "no anchor"
      // snackbar instead so the user at least sees feedback and we can
      // diagnose from the log.
      developer.log(
        '[ANNOT] anchor resolution failed: $e',
        name: 'epitaka.annotations',
      );
      return const [];
    }
  }

  /// Show the highlight color palette. Picking a color creates a highlight
  /// anchored to the current selection.
  static Future<void> showHighlightPalette({
    required BuildContext context,
    required WidgetRef ref,
    required String bookId,
    required String bookName,
    required SelectedContent? selection,
    required int visibleStartIndex,
    required int visibleEndIndex,
    required Offset anchor,
  }) async {
    final anchors = resolveSelection(
      ref: ref,
      bookId: bookId,
      selection: selection,
      visibleStartIndex: visibleStartIndex,
      visibleEndIndex: visibleEndIndex,
    );
    developer.log(
      '[ANNOT] highlight flow: resolved ${anchors.length} anchors'
      '${anchors.isEmpty ? '' : ' first=[para=${anchors.first.paraId} line=${anchors.first.lineId} seg=${anchors.first.segment}/${anchors.first.langCode} off=[${anchors.first.startOffset},${anchors.first.endOffset}] exact="${anchors.first.exactText}"]'}',
      name: 'epitaka.annotations',
    );
    if (anchors.isEmpty) {
      _showNoAnchorSnack(context);
      return;
    }

    // Capture the messenger + strings while the context is still mounted:
    // the selection toolbar is disposed as soon as the palette opens
    // (clearSelection), so by the time the user picks a color
    // context.mounted is false and ScaffoldMessenger.of(context) would
    // throw. Using the captured messenger keeps save feedback working.
    final messenger = ScaffoldMessenger.of(context);
    final loc = AppLocalizations.of(context);

    final color = await showHighlightColorPalette(
      context,
      anchor: anchor,
      // If the whole selection is already one color, pre-select it.
      initialColor: _selectionColor(anchors, ref, bookId),
    );
    developer.log(
      '[ANNOT] highlight flow: palette closed color=$color '
      'mounted=${context.mounted}',
      name: 'epitaka.annotations',
    );
    // NOTE: do NOT gate the save on context.mounted. This context belongs
    // to the selection toolbar, which is disposed the moment the selection
    // is cleared (right after the palette opens), so mounted is false by
    // the time the user picks a color — gating here made every highlight
    // silently disappear on Android. The save only needs `ref`, which stays
    // valid; the snackbar below is still guarded separately.
    if (color == null) return;

    final ok = await _createFromAnchors(
      ref: ref,
      bookId: bookId,
      bookName: bookName,
      anchors: anchors,
      color: color,
    );
    developer.log(
      '[ANNOT] highlight flow: save ok=$ok anchors=${anchors.length}',
      name: 'epitaka.annotations',
    );
    messenger.showSnackBar(
      SnackBar(
        content: Text(ok ? loc.highlightAdded : loc.failedToSave('')),
        duration: const Duration(milliseconds: 1200),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Show the markdown note editor for the current selection. Saving creates
  /// a highlight (with the chosen color) carrying the note.
  static Future<void> showNoteEditor({
    required BuildContext context,
    required WidgetRef ref,
    required String bookId,
    required String bookName,
    required SelectedContent? selection,
    required int visibleStartIndex,
    required int visibleEndIndex,
    String? existingNote,
    String? annotationId,
  }) async {
    final anchors = existingNote != null
        ? const <SelectionAnchor>[]
        : resolveSelection(
            ref: ref,
            bookId: bookId,
            selection: selection,
            visibleStartIndex: visibleStartIndex,
            visibleEndIndex: visibleEndIndex,
          );

    if (existingNote == null && anchors.isEmpty) {
      _showNoAnchorSnack(context);
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final loc = AppLocalizations.of(context);

    final result = await showNoteEditorSheet(
      context,
      initialNote: existingNote ?? '',
    );
    // Same rule as the highlight flow: do not gate on context.mounted — the
    // selection-toolbar context is disposed while the sheet is open, so the
    // save would be skipped every time on Android. `ref` stays valid.
    if (result == null) return;

    if (annotationId != null) {
      // Editing an existing annotation's note.
      final repo = await ref.read(annotationRepositoryProvider.future);
      final current = await _findAnnotation(ref, annotationId);
      if (current == null) return;
      try {
        await repo.update(
          current.copyWith(
            note: result.note,
            color: result.color,
            type: AnnotationType.note,
          ),
        );
      } catch (e) {
        developer.log(
          '[ANNOT] note update failed: $e',
          name: 'epitaka.annotations',
        );
        _showSaveFailedSnack(context);
      }
      return;
    }

    developer.log(
      '[ANNOT] note flow: creating from ${anchors.length} anchors '
      'color=${result.color} noteLen=${result.note.length}',
      name: 'epitaka.annotations',
    );
    final ok = await _createFromAnchors(
      ref: ref,
      bookId: bookId,
      bookName: bookName,
      anchors: anchors,
      color: result.color,
      note: result.note,
      type: AnnotationType.note,
    );
    developer.log(
      '[ANNOT] note flow: save ok=$ok anchors=${anchors.length}',
      name: 'epitaka.annotations',
    );
    if (!ok) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(loc.failedToSave('')),
          duration: const Duration(milliseconds: 1600),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Create annotations from resolved anchors. Multiple anchors (selection
  /// spanning several lines) create one annotation per anchor. Returns
  /// false when any save failed (the caller surfaces it to the user).
  static Future<bool> _createFromAnchors({
    required WidgetRef ref,
    required String bookId,
    required String bookName,
    required List<SelectionAnchor> anchors,
    HighlightColor color = HighlightColor.yellow,
    String? note,
    AnnotationType type = AnnotationType.highlight,
  }) async {
    try {
      final repo = await ref.read(annotationRepositoryProvider.future);
      // One selection → one batch stamp on every row, so the tap actions can
      // address the whole selection later (color / note / delete) even though
      // it is stored line by line.
      final batch = DateTime.now();
      for (final anchor in anchors) {
        developer.log(
          '[ANNOT] createFromAnchors: type=${type.wire} bookId=$bookId '
          'para=${anchor.paraId} line=${anchor.lineId} '
          'seg=${anchor.segment}/${anchor.langCode} '
          'off=[${anchor.startOffset},${anchor.endOffset}] '
          'exact="${anchor.exactText}" color=${color.wire} '
          'hasNote=${note != null}',
          name: 'epitaka.annotations',
        );
        await repo.create(
          type: type,
          bookId: bookId,
          bookName: bookName,
          paraId: anchor.paraId,
          lineId: anchor.lineId,
          segment: anchor.segment,
          langCode: anchor.langCode,
          startOffset: anchor.startOffset,
          endOffset: anchor.endOffset,
          exactText: anchor.exactText,
          prefixText: anchor.prefixText,
          suffixText: anchor.suffixText,
          color: color,
          note: note,
          createdAt: batch,
        );
      }
      return true;
    } catch (e, st) {
      developer.log(
        '[ANNOT] save failed: $e\n$st',
        name: 'epitaka.annotations',
      );
      return false;
    }
  }

  /// Resolve the annotation painted at the tapped text of [hit], or null when
  /// the tap misses every highlight.
  ///
  /// The hit's render paragraph draws exactly the stripped segment text the
  /// highlight intervals are stored against, so the tapped offset can be
  /// resolved with [HighlightIntervalResolver.annotationAt] — the same
  /// re-anchoring the paragraph uses to paint.
  static Annotation? highlightAtTap({
    required WidgetRef ref,
    required String bookId,
    required ReaderTextHitResult hit,
  }) {
    final paraId = hit.paraId;
    if (paraId == null) return null;

    final paragraphAnnotations =
        ref.read(paragraphAnnotationsProvider(bookId))[paraId];
    if (paragraphAnnotations == null || paragraphAnnotations.isEmpty) {
      return null;
    }

    // A single line draws only its own highlights, so scope to it. A joined
    // Pāli block (lineId null) and a joined translation block (lineId -1)
    // draw every line's highlights, so they pass them all.
    final lineId = hit.lineId;
    final annotations = lineId != null && lineId > 0
        ? paragraphAnnotations.where((a) => a.lineId == lineId).toList()
        : paragraphAnnotations;
    if (annotations.isEmpty) return null;

    return HighlightIntervalResolver.annotationAt(
      strippedText: hit.plainText,
      offset: hit.offset,
      annotations: annotations,
      segmentType: hit.segment,
      langCode: hit.langCode,
      script: ref.read(settingsProvider).paliScript,
    );
  }

  /// Tap on a painted highlight: offer the same actions as the annotations
  /// overview (change color, edit note, delete) without leaving the reader.
  static Future<void> showTapActions({
    required BuildContext context,
    required WidgetRef ref,
    required String bookName,
    required Annotation annotation,
  }) {
    // The annotation already knows its book; the caller only supplies the
    // name to stamp on annotations created from here.
    return showAnnotationActionSheet(
      context,
      annotation: annotation,
      onChangeColor: (color) => _updateColor(context, ref, annotation, color),
      onEditNote: () => _editNote(
        context: context,
        ref: ref,
        bookName: bookName,
        annotation: annotation,
      ),
      onDelete: () =>
          confirmAndDelete(context: context, ref: ref, annotation: annotation),
    );
  }

  static Future<void> _updateColor(
    BuildContext context,
    WidgetRef ref,
    Annotation annotation,
    HighlightColor color,
  ) async {
    final loc = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final repo = await ref.read(annotationRepositoryProvider.future);
      // Recolor the WHOLE selection, not just the fragment that was tapped:
      // a long selection is stored one row per line/segment.
      final changed = (await _groupFor(
        ref,
        annotation,
        repo,
      )).where((m) => m.color != color).toList();
      if (changed.isEmpty) return;
      for (final member in changed) {
        await repo.update(member.copyWith(color: color));
      }
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(loc.colorUpdated),
            duration: const Duration(milliseconds: 1200),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      developer.log(
        '[ANNOT] tap color update failed: $e',
        name: 'epitaka.annotations',
      );
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(loc.failedToSave('')),
            duration: const Duration(milliseconds: 1600),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  /// Confirm and remove [annotation] from the reader itself (tap-on-highlight
  /// path), so deleting no longer requires opening the annotations screen.
  static Future<void> confirmAndDelete({
    required BuildContext context,
    required WidgetRef ref,
    required Annotation annotation,
  }) async {
    final loc = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);

    // The tap can land on any fragment of a long selection; delete them all.
    final members = await _groupFor(ref, annotation);
    if (!context.mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          members.length > 1
              ? '${loc.deleteAnnotation} (${members.length})'
              : loc.deleteAnnotation,
        ),
        content: Text(
          annotation.isBookmark
              ? loc.deleteAnnotationBookmarkMsg
              : loc.deleteAnnotationMsg,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(loc.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            child: Text(loc.delete),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final repo = await ref.read(annotationRepositoryProvider.future);
      for (final member in members) {
        await repo.delete(member.id);
      }
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(loc.removedLabel + annotation.displayLabel()),
            duration: const Duration(milliseconds: 1500),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      developer.log(
        '[ANNOT] tap delete failed: $e',
        name: 'epitaka.annotations',
      );
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(loc.failedToSave('')),
            duration: const Duration(milliseconds: 1600),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  /// Edit the note (and color) of the whole selection a tapped highlight
  /// belongs to. Mirrors [showNoteEditor]'s single-annotation path, but the
  /// saved note/color is written to every fragment of the selection.
  static Future<void> _editNote({
    required BuildContext context,
    required WidgetRef ref,
    required String bookName,
    required Annotation annotation,
  }) async {
    final loc = AppLocalizations.of(context);
    final members = await _groupFor(ref, annotation);
    if (!context.mounted) return;
    if (members.length <= 1) {
      await showNoteEditor(
        context: context,
        ref: ref,
        bookId: annotation.bookId,
        bookName: annotation.bookName ?? bookName,
        selection: null,
        visibleStartIndex: 0,
        visibleEndIndex: 0,
        existingNote: annotation.note ?? '',
        annotationId: annotation.id,
      );
      return;
    }

    final result = await showNoteEditorSheet(
      context,
      initialNote: annotation.note ?? '',
      initialColor: annotation.color ?? HighlightColor.yellow,
    );
    if (result == null) return;

    try {
      final repo = await ref.read(annotationRepositoryProvider.future);
      final body = result.note.trim();
      for (final member in members) {
        await repo.update(
          member.copyWith(
            note: result.note,
            color: result.color,
            type: body.isEmpty
                ? AnnotationType.highlight
                : AnnotationType.note,
          ),
        );
      }
    } catch (e) {
      developer.log(
        '[ANNOT] group note update failed: $e',
        name: 'epitaka.annotations',
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(loc.failedToSave('')),
          duration: const Duration(milliseconds: 1600),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Every annotation created by the same selection as [tapped].
  ///
  /// A selection is persisted one row per drawn line/segment (that is what
  /// keeps painting and re-anchoring exact, in every display mode and for
  /// both Pāli and translations), and every row of one selection carries the
  /// same [Annotation.createdAt] batch stamp — so that stamp identifies the
  /// selection without changing the stored schema.
  static List<Annotation> groupMembers(
    List<Annotation> all,
    Annotation tapped,
  ) {
    final members = <Annotation>[
      for (final a in all)
        if (!a.isDeleted &&
            a.bookId == tapped.bookId &&
            a.createdAt == tapped.createdAt)
          a,
    ];
    // The tapped row may not be in [all] (e.g. just created); never return an
    // empty group.
    if (members.every((m) => m.id != tapped.id)) members.add(tapped);
    return members;
  }

  static Future<List<Annotation>> _groupFor(
    WidgetRef ref,
    Annotation tapped, [
    AnnotationRepository? repo,
  ]) async {
    final AnnotationRepository resolved =
        repo ?? await ref.read(annotationRepositoryProvider.future);
    return groupMembers(await resolved.allAnnotations(), tapped);
  }

  static void _showSaveFailedSnack(BuildContext context) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context).failedToSave('')),
        duration: const Duration(milliseconds: 1600),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// If the whole selection is covered by a single highlight color, return
  /// it (used to pre-select the palette).
  static HighlightColor? _selectionColor(
    List<SelectionAnchor> anchors,
    WidgetRef ref,
    String bookId,
  ) {
    if (anchors.isEmpty) return null;
    final annotations = ref.read(paragraphAnnotationsProvider(bookId));
    HighlightColor? first;
    for (final anchor in anchors) {
      final list = annotations[anchor.paraId] ?? const [];
      final match = list.where(
        (a) =>
            a.lineId == anchor.lineId &&
            a.segment == anchor.segment &&
            a.langCode == anchor.langCode &&
            a.startOffset == anchor.startOffset &&
            a.endOffset == anchor.endOffset &&
            a.color != null,
      );
      if (match.isEmpty) return null;
      final c = match.first.color;
      if (first == null) {
        first = c;
      } else if (first != c) {
        return null;
      }
    }
    return first;
  }

  static Future<Annotation?> _findAnnotation(WidgetRef ref, String id) async {
    final repo = await ref.read(annotationRepositoryProvider.future);
    final all = await repo.allAnnotations();
    for (final a in all) {
      if (a.id == id) return a;
    }
    return null;
  }

  static void _showNoAnchorSnack(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context).annotationNoAnchor),
        duration: const Duration(milliseconds: 1500),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
