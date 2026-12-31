// lib/features/reader/services/reader_copy_service.dart
//
// Extracted copy/share logic from reader_screen.dart. All methods are static
// so they can be called from any widget without instantiating a service.
//
// Methods that need Flutter state (WidgetRef, BuildContext, selection state)
// receive those explicitly as parameters.

import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' hide ProcessTextService;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/models/context_menu_action.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/utils/app_localizations.dart';
import '../../../core/utils/native_lookup_service.dart';
import '../../../core/utils/native_speech_service.dart';
import '../../../core/utils/pali_script_converter.dart'
    show Script, convertToRomanPali;
import '../../../core/utils/platform_info.dart';
import '../../../core/utils/process_text_service.dart';
import '../../../core/utils/pali_text_utils.dart'
    show convertPaliToScriptPreservingHtml;
import '../../../shared/utils/reading_clipboard.dart';
import '../../annotations/services/annotation_actions.dart';
import '../../dictionary/widgets/dictionary_open.dart';
import '../../reader/providers/reader_provider.dart';
import '../../reader/providers/reader_tabs_provider.dart';
import '../../reader/widgets/translation_remark_dialog.dart';
import '../../settings/providers/tts_replacements_provider.dart';
import '../providers/reader_columns_controller.dart';
import '../providers/reader_keyboard_bridge.dart';
import '../providers/reader_tts_controller.dart';
import '../providers/tts_reading_provider.dart';
import '../utils/reader_quote_utils.dart'
    show buildCitationFromTemplate, firstAvailablePageNumbers;
import '../utils/reader_word_hit_test.dart'
    show cleanTranslationWord, selectWordAt;
import '../../community/widgets/suggest_correction_dialog.dart';
import '../widgets/commentary_level_buttons.dart' show showFamilyBesideMenu;
import '../widgets/reader_context_menu.dart'
    show ContextMenuButton, FullWidthSelectionToolbar;
import 'book_family_service.dart' show bookFamiliesProvider;

/// One line inside a joined display block (see [_Segment.parts]).
class _LinePart {
  final int lineId;

  /// Range of this line inside the segment's tagged text.
  final int start;
  final int end;

  const _LinePart({required this.lineId, required this.start, required this.end});
}

/// One line being rebuilt from matched segments.
class _LineTexts {
  String? pali;
  final Map<String, String> translations = {};
}

/// One selectable unit of text (a Pāli line, or one enabled translation of
/// a line) used for selection-range matching and trimming.
///
/// In the joined display modes the reader draws a whole paragraph as one
/// block, so a segment is then a block of lines with [parts] telling where
/// each line sits inside it.
class _Segment {
  final int paraId;
  final int lineId;
  final bool isPali;
  final String? langCode;
  final String taggedText; // display text with <b>/<i>/<br> tags intact
  final String strippedText; // taggedText with tags removed
  final List<int> strippedToTaggedMap; // strippedText[i] <- taggedText[map[i]]
  final String text; // current (possibly trimmed) tagged text

  /// The lines a joined block was built from, in display order. Null for a
  /// segment that is one line's own text (line-by-line mode, headings).
  ///
  /// Measured on first read. Every paragraph of the book gets a segment, and
  /// measuring converts the block's text once per line edge, which on a book
  /// with long paragraphs kept a copy busy for tens of seconds and froze the
  /// app; only the blocks the selection reaches are ever read.
  late final List<_LinePart>? parts = measureParts?.call();
  final List<_LinePart> Function()? measureParts;

  /// Where [text] starts inside [taggedText] (a trimmed segment starts later).
  final int cutStart;

  _Segment({
    required this.paraId,
    required this.lineId,
    required this.isPali,
    required this.langCode,
    required this.taggedText,
    required this.strippedText,
    required this.strippedToTaggedMap,
    this.measureParts,
    this.cutStart = 0,
    String? text,
  }) : text = text ?? taggedText;

  /// A finished piece of one line's [text], split out of a joined block. It
  /// takes part in the regrouping only, so it carries no matching data.
  _Segment.line({
    required this.paraId,
    required this.lineId,
    required this.isPali,
    this.langCode,
    required String text,
  }) : taggedText = text,
       strippedText = '',
       strippedToTaggedMap = const [],
       measureParts = null,
       cutStart = 0,
       text = text;

  _Segment withText(String newText, int cutStart) => _Segment(
    paraId: paraId,
    lineId: lineId,
    isPali: isPali,
    langCode: langCode,
    taggedText: taggedText,
    strippedText: strippedText,
    strippedToTaggedMap: strippedToTaggedMap,
    measureParts: measureParts,
    cutStart: cutStart,
    text: newText,
  );
}

/// Service with static methods for copy and share operations.
class ReaderCopyService {
  ReaderCopyService._();

  /// Build the context menu toolbar shown when text is selected.
  static Widget buildContextMenu({
    required BuildContext context,
    required SelectableRegionState selectableRegionState,
    required ColorScheme colors,
    required SelectedContent? lastSelectedContent,
    required WidgetRef ref,
    required int visibleStartIndex,
    required int visibleEndIndex,
    required String bookId,
    required int? currentParaId,
    required int? currentLineId,
    required String? selectedText,

    /// Key of the [Listener] wrapping the reader content, used to
    /// hit-test the render tree at the toolbar anchor and extract the
    /// exact word under it — the same lookup the double-tap detector
    /// performs. May be null when no hit-testable content exists.
    GlobalKey? contentHitTestKey,
    VoidCallback? onExplainTap,
    VoidCallback? onSummarizeChapterTap,
    void Function(String prompt)? onAiPrompt,
  }) {
    TextSelectionToolbarAnchors anchors;
    try {
      anchors = selectableRegionState.contextMenuAnchors;
    } catch (_) {
      // Flutter bug: SelectableRegionState.startGlyphHeight does a null check
      // on internal state that can be null when selecting very long content on
      // Android. Fall back to a zero anchor so the toolbar still shows up
      // instead of crashing the app.
      anchors = const TextSelectionToolbarAnchors(primaryAnchor: Offset.zero);
    }
    final settings = ref.read(settingsProvider);
    final script = settings.paliScript;
    final loc = AppLocalizations.of(context);

    // Render the user's configured, enabled actions in their chosen order.
    // Never show an empty toolbar — fall back to Copy alone when every
    // action has been disabled.
    // A book with no mūla, aṭṭhakathā or ṭīkā gets no entry (user,
    // 2026-10-31); an empty slot would still take room in the phone toolbar.
    final hasFamily =
        ref.read(bookFamiliesProvider).valueOrNull?[bookId] != null;
    var actions = settings.contextMenuActions
        .where((a) => a.enabled && a.isAvailableHere)
        .where(
          (a) => a.builtinId != ContextMenuBuiltins.showBeside || hasFamily,
        )
        .toList();
    if (actions.isEmpty) {
      actions = defaultContextMenuActions()
          .where((a) => a.builtinId == ContextMenuBuiltins.copy)
          .toList();
    }

    final buttons = <Widget>[
      for (final action in actions)
        switch (action.kind) {
          ContextMenuActionKind.builtin => _builtinButton(
            context: context,
            ref: ref,
            loc: loc,
            colors: colors,
            selectableRegionState: selectableRegionState,
            lastSelectedContent: lastSelectedContent,
            visibleStartIndex: visibleStartIndex,
            visibleEndIndex: visibleEndIndex,
            bookId: bookId,
            currentParaId: currentParaId,
            currentLineId: currentLineId,
            selectedText: selectedText,
            script: script,
            builtinId: action.builtinId,
            contentHitTestKey: contentHitTestKey,
            anchor: anchors.primaryAnchor,
            onExplainTap: onExplainTap,
            onSummarizeChapterTap: onSummarizeChapterTap,
          ),
          ContextMenuActionKind.externalApp => _externalAppButton(
            context: context,
            colors: colors,
            selectableRegionState: selectableRegionState,
            action: action,
            selectedText: selectedText,
          ),
          ContextMenuActionKind.aiPrompt => _aiPromptButton(
            context: context,
            colors: colors,
            selectableRegionState: selectableRegionState,
            action: action,
            selectedText: selectedText,
            onAiPrompt: onAiPrompt,
          ),
        },
    ];

    // Desktop: span the full width of the reader content column instead of
    // the stock content-sized floating toolbar. Mobile keeps the stock
    // anchored toolbar (compact, near the selection handles).
    if (PlatformInfo.isDesktop && contentHitTestKey != null) {
      return FullWidthSelectionToolbar(
        anchors: anchors,
        contentHitTestKey: contentHitTestKey,
        children: buttons,
      );
    }
    return AdaptiveTextSelectionToolbar(anchors: anchors, children: buttons);
  }

  /// Build the toolbar button for one of the app's built-in actions.
  static Widget _builtinButton({
    required BuildContext context,
    required WidgetRef ref,
    required AppLocalizations loc,
    required ColorScheme colors,
    required SelectableRegionState selectableRegionState,
    required SelectedContent? lastSelectedContent,
    required int visibleStartIndex,
    required int visibleEndIndex,
    required String bookId,
    required int? currentParaId,
    required int? currentLineId,
    required String? selectedText,
    required Script script,
    required String? builtinId,
    GlobalKey? contentHitTestKey,
    Offset? anchor,
    VoidCallback? onExplainTap,
    VoidCallback? onSummarizeChapterTap,
  }) {
    switch (builtinId) {
      case ContextMenuBuiltins.highlight:
        // ── Highlight (color palette) ─────────────────────────────
        return ContextMenuButton(
          icon: Icons.border_color,
          label: loc.highlight,
          onTap: () {
            _createHighlight(
              context,
              ref,
              lastSelectedContent,
              visibleStartIndex,
              visibleEndIndex,
              anchor,
            );
            selectableRegionState.clearSelection();
          },
          colors: colors,
        );
      case ContextMenuBuiltins.note:
        // ── Note (markdown editor) ────────────────────────────────
        return ContextMenuButton(
          icon: Icons.sticky_note_2_outlined,
          label: loc.note,
          onTap: () {
            _createNote(
              context,
              ref,
              lastSelectedContent,
              visibleStartIndex,
              visibleEndIndex,
            );
            selectableRegionState.clearSelection();
          },
          colors: colors,
        );
      case ContextMenuBuiltins.copy:
        // ── Copy (same as Cmd+C) ────────────────────────────────────
        return ContextMenuButton(
          icon: Icons.copy,
          label: loc.copy,
          onTap: () async {
            try {
              await copySelectedContent(
                ref: ref,
                context: context,
                scope: CopyScope.both,
                addQuote: false,
                lastSelectedContent: lastSelectedContent,
                visibleStartIndex: visibleStartIndex,
                visibleEndIndex: visibleEndIndex,
                script: script,
              );
              if (context.mounted) _showSnackBar(context, 'Copied!');
            } catch (_) {
              // Fallback to system selection copy if rich copy fails
              if (lastSelectedContent != null &&
                  lastSelectedContent.plainText.trim().isNotEmpty) {
                Clipboard.setData(
                  ClipboardData(text: lastSelectedContent.plainText.trim()),
                );
                if (context.mounted) _showSnackBar(context, 'Copied!');
              }
            } finally {
              selectableRegionState.clearSelection();
            }
          },
          colors: colors,
        );
      case ContextMenuBuiltins.excerpt:
        // ── Excerpt (copy with citation) ────────────────────────────
        return ContextMenuButton(
          icon: Icons.format_quote,
          label: loc.excerpt,
          onTap: () async {
            try {
              await copySelectedContent(
                ref: ref,
                context: context,
                scope: CopyScope.both,
                addQuote: true,
                lastSelectedContent: lastSelectedContent,
                visibleStartIndex: visibleStartIndex,
                visibleEndIndex: visibleEndIndex,
                script: script,
              );
              if (context.mounted) _showSnackBar(context, 'Excerpt copied!');
            } catch (_) {
              if (lastSelectedContent != null &&
                  lastSelectedContent.plainText.trim().isNotEmpty) {
                Clipboard.setData(
                  ClipboardData(text: lastSelectedContent.plainText.trim()),
                );
                if (context.mounted) _showSnackBar(context, 'Excerpt copied!');
              }
            } finally {
              selectableRegionState.clearSelection();
            }
          },
          colors: colors,
        );
      case ContextMenuBuiltins.copyLink:
        // ── Copy Link (with lineId and selected text) ───────────────
        return ContextMenuButton(
          icon: Icons.link,
          label: loc.copyLink,
          onTap: () async {
            try {
              await copyLink(
                ref: ref,
                bookId: bookId,
                paraId: currentParaId,
                lineId: currentLineId,
                text: selectedText,
              );
              if (context.mounted) _showSnackBar(context, 'Link copied!');
            } catch (_) {
              // Fallback: copy just the URL. App-link format so tapping it
              // opens the app; the website redirects /app → /{lang}/book.
              final settings = ref.read(settingsProvider);
              final primary = settings.primaryTranslationLang.trim();
              final url = buildShareUrl(
                lang: primary.isNotEmpty ? primary : 'en',
                bookId: bookId,
                paraId: currentParaId,
              );
              await Clipboard.setData(ClipboardData(text: url));
              if (context.mounted) _showSnackBar(context, 'Link copied!');
            } finally {
              selectableRegionState.clearSelection();
            }
          },
          colors: colors,
        );
      case ContextMenuBuiltins.dictionary:
        // ── Look up in Dictionary (same as double-tap) ────────────────
        //
        // Uses the full selected text (multi-word phrases preserved),
        // converting any Pāli script to Roman. Falls back to hit-testing
        // the render tree at the toolbar anchor (the point the menu
        // appears at) for the word under it when there is no selection.
        return ContextMenuButton(
          icon: Icons.menu_book,
          label: loc.dictionary,
          onTap: () async {
            final word = _dictionaryLookupWord(
              contentHitTestKey: contentHitTestKey,
              anchor: anchor,
              lastSelectedContent: lastSelectedContent,
            );
            if (word != null) {
              _openDictionary(context, ref, word);
            }
            selectableRegionState.clearSelection();
          },
          colors: colors,
        );
      case ContextMenuBuiltins.lookUp:
        // ── Look Up (iOS/macOS device dictionary) ───────────────────
        return ContextMenuButton(
          icon: Icons.apple,
          label: loc.lookUp,
          onTap: () async {
            final word = _lookUpWord(
              selectedText: selectedText,
              lastSelectedContent: lastSelectedContent,
              contentHitTestKey: contentHitTestKey,
              anchor: anchor,
            );
            if (word != null && word.isNotEmpty) {
              final ok = await NativeLookupService.lookUp(word, anchor: anchor);
              if (!ok && context.mounted) {
                // If native lookup is unsupported / unavailable, fallback to in-app dictionary
                _openDictionary(context, ref, word);
              }
            }
            selectableRegionState.clearSelection();
          },
          colors: colors,
        );
      case ContextMenuBuiltins.speak:
        // ── Speak (iOS/macOS native Text-to-Speech) ─────────────────
        return ContextMenuButton(
          icon: Icons.apple,
          label: loc.speak,
          onTap: () async {
            final word = _lookUpWord(
              selectedText: selectedText,
              lastSelectedContent: lastSelectedContent,
              contentHitTestKey: contentHitTestKey,
              anchor: anchor,
            );
            if (word != null && word.isNotEmpty) {
              final ok = await NativeSpeechService.speak(word);
              if (!ok && context.mounted) {
                _showSnackBar(context, 'Speech not available.');
              }
            }
            selectableRegionState.clearSelection();
          },
          colors: colors,
        );
      case ContextMenuBuiltins.speakFromHere:
        // ── Speak from here (start TTS from selected line) ────────────
        return ContextMenuButton(
          icon: Icons.record_voice_over,
          label: loc.speakFromHere,
          onTap: () async {
            final activeTab = ref.read(readerTabsProvider).activeTab;
            if (activeTab == null) return;
            final readerState = ref.read(readerDataProvider(activeTab.bookId));
            if (readerState.paragraphs.isEmpty) return;

            final settings = ref.read(settingsProvider);
            final langs = settings.ttsTranslationLangs;
            final mode = settings.ttsSpeakMode;

            if (langs.isEmpty && mode == TtsSpeakMode.translation) return;

            // Find the paragraph and line from the selection
            int? startParaId = currentParaId;

            // If we have a selection, try to get the first visible paragraph
            if (lastSelectedContent != null &&
                lastSelectedContent.plainText.trim().isNotEmpty) {
              // Use visibleStartIndex to find the paragraph
              if (visibleStartIndex >= 0 &&
                  visibleStartIndex < readerState.paragraphs.length) {
                startParaId = readerState.paragraphs[visibleStartIndex].paraId;
              }
            }

            if (startParaId == null) return;

            // Build TTS lines from the selected paragraph onwards
            final replaceAsyncState = ref.read(ttsReplacementsNotifierProvider);
            if (replaceAsyncState is AsyncLoading || replaceAsyncState is AsyncError) {
              await ref.read(ttsReplacementsNotifierProvider.notifier).load();
            }
            final activeReplacements = ref.read(activeTtsReplacementsProvider);

            final lines = ReaderTtsController.buildTtsLines(
              readerState.paragraphs
                  .sublist(readerState.paragraphs.indexWhere((p) => p.paraId == startParaId)),
              langs: langs,
              mode: mode,
              activeReplacements: activeReplacements,
            );

            if (lines.isNotEmpty) {
              TtsReadingNotifier.cacheBookName(
                activeTab.bookId,
                readerState.bookName ?? activeTab.bookId,
              );
              ref.read(ttsReadingProvider.notifier).startReading(activeTab.bookId, lines);
            }

            selectableRegionState.clearSelection();
          },
          colors: colors,
        );
      case ContextMenuBuiltins.explain:
        // ── Explain (send to Vīmaṃsā AI) ────────────────────────────
        if (onExplainTap == null) return const SizedBox.shrink();
        return ContextMenuButton(
          icon: Icons.auto_awesome,
          label: loc.explain,
          onTap: () {
            onExplainTap();
            selectableRegionState.clearSelection();
          },
          colors: colors,
        );
      case ContextMenuBuiltins.summarizeChapter:
        // ── Summarize Chapter (send to Vīmaṃsā AI) ──────────────────
        if (onSummarizeChapterTap == null) return const SizedBox.shrink();
        return ContextMenuButton(
          icon: Icons.notes,
          label: loc.summarizeChapter,
          onTap: () {
            onSummarizeChapterTap();
            selectableRegionState.clearSelection();
          },
          colors: colors,
        );
      case ContextMenuBuiltins.share:
        // ── Share (with quote like excerpt) ─────────────────────────
        return ContextMenuButton(
          icon: Icons.share,
          label: loc.share,
          onTap: () async {
            try {
              await shareText(
                ref: ref,
                context: context,
                lastSelectedContent: lastSelectedContent,
                visibleStartIndex: visibleStartIndex,
                visibleEndIndex: visibleEndIndex,
              );
            } catch (_) {
              // Fallback: share just the selected text
              if (lastSelectedContent != null &&
                  lastSelectedContent.plainText.trim().isNotEmpty) {
                await SharePlus.instance.share(
                  ShareParams(text: lastSelectedContent.plainText.trim()),
                );
              }
            } finally {
              selectableRegionState.clearSelection();
            }
          },
          colors: colors,
        );
      case ContextMenuBuiltins.suggestCorrection:
        // ── Send a better translation of the current line for review ──
        return ContextMenuButton(
          icon: Icons.rate_review_outlined,
          label: loc.t('Suggest correction'),
          onTap: () {
            final settings = ref.read(settingsProvider);
            final visible = settings.visibleTranslationLangs;
            if (currentParaId != null && currentLineId != null) {
              showSuggestCorrectionDialog(
                context,
                langs: visible.isEmpty
                    ? [settings.primaryTranslationLang]
                    : visible.toSet().toList(),
                bookId: bookId,
                paraId: currentParaId,
                lineId: currentLineId,
              );
            }
            selectableRegionState.clearSelection();
          },
          colors: colors,
        );
      case ContextMenuBuiltins.editLineInfo:
        // ── Edit Translation Remark (current line) ──────────────────
        // Opens the same remark editor the note mark under a translation
        // opens, for the line the reader is currently on. Edits are saved
        // into the translation DB's `translation_remarks` table.
        return ContextMenuButton(
          icon: Icons.edit_note,
          label: loc.editLineInfo,
          onTap: () {
            final lang = ref.read(settingsProvider).primaryTranslationLang;
            if (currentParaId != null && currentLineId != null) {
              showTranslationRemarkDialog(
                context,
                bookId: bookId,
                langCode: lang,
                paraId: currentParaId,
                lineId: currentLineId,
              );
            }
            selectableRegionState.clearSelection();
          },
          colors: colors,
        );
      case ContextMenuBuiltins.showBeside:
        // ── The matching mūla / aṭṭhakathā / ṭīkā as a column or tab ──
        // Books with no family: buildContextMenu leaves it out.
        return ContextMenuButton(
          icon: Icons.view_week_outlined,
          label: ref.read(readerColumnsAvailableProvider)
              ? loc.showBeside
              : loc.openFamilyBook,
          onTap: () {
            final paraId = selectionStartParaId(
              ref: ref,
              bookId: bookId,
              selection: lastSelectedContent,
              visibleStartIndex: visibleStartIndex,
              visibleEndIndex: visibleEndIndex,
              nearParaIndex: _paragraphIndexAt(
                ref: ref,
                bookId: bookId,
                contentHitTestKey: contentHitTestKey,
                at: anchor,
              ),
            );
            selectableRegionState.hideToolbar();
            showFamilyBesideMenu(
              context: context,
              ref: ref,
              anchor: anchor ?? Offset.zero,
              bookId: bookId,
              sourceParaId: paraId,
            ).whenComplete(selectableRegionState.clearSelection);
          },
          colors: colors,
        );
      default:
        return const SizedBox.shrink();
    }
  }

  /// The paragraph of [bookId] where [selection] starts, or null when the
  /// selected text cannot be matched to the book.
  static int? selectionStartParaId({
    required WidgetRef ref,
    required String bookId,
    required SelectedContent? selection,
    required int visibleStartIndex,
    required int visibleEndIndex,
    int? nearParaIndex,
  }) {
    final readerState = ref.read(readerDataProvider(bookId));
    final settings = ref.read(settingsProvider);
    final enabledLangs = settings.visibleTranslationLangs;
    return _getParagraphsForSelection(
      readerState.paragraphs,
      selection,
      visibleStartIndex,
      visibleEndIndex,
      script: settings.paliScript,
      enabledLangCodes: enabledLangs.isNotEmpty ? enabledLangs.toSet() : null,
      nearParaIndex: nearParaIndex,
      showHeadings: settings.showHeadings,
      displayMode: settings.translationDisplayMode,
      showPali: settings.showPali,
      showTranslation: settings.showTranslation,
    )?.firstOrNull?.paraId;
  }

  /// The index of the visible paragraph under the global point [at], from
  /// the height of [at] inside the content box and the list's visible item
  /// positions; the closest one when none contains it. Null when the box,
  /// the point or the positions are missing.
  static int? _paragraphIndexAt({
    required WidgetRef ref,
    required String bookId,
    required GlobalKey? contentHitTestKey,
    required Offset? at,
  }) {
    final box = contentHitTestKey?.currentContext?.findRenderObject();
    // A zero anchor is Flutter's fallback, not a real position.
    if (at == null || at == Offset.zero) return null;
    if (box is! RenderBox || !box.hasSize || box.size.height <= 0) return null;
    final positions = ref
        .read(readerKeyboardBridgeProvider)
        .positionsListenerFor(bookId)
        ?.itemPositions
        .value;
    if (positions == null || positions.isEmpty) return null;
    final height = box.globalToLocal(at).dy / box.size.height;
    int? closest;
    var closestGap = double.infinity;
    for (final p in positions) {
      final gap = height < p.itemLeadingEdge
          ? p.itemLeadingEdge - height
          : height > p.itemTrailingEdge
          ? height - p.itemTrailingEdge
          : 0.0;
      if (gap < closestGap) {
        closest = p.index;
        closestGap = gap;
      }
    }
    return closest;
  }

  /// Build the toolbar button that launches an installed external app
  /// (dictionary, translator, …) with the selected text.
  static Widget _externalAppButton({
    required BuildContext context,
    required ColorScheme colors,
    required SelectableRegionState selectableRegionState,
    required ContextMenuAction action,
    required String? selectedText,
  }) {
    final loc = AppLocalizations.of(context);
    return ContextMenuButton(
      icon: Icons.extension_outlined,
      label: action.appLabel ?? action.appPackage ?? loc.externalApp,
      onTap: () async {
        final text = selectedText ?? '';
        if (text.isNotEmpty) {
          final ok = await ProcessTextService.launch(
            ProcessTextApp(
              packageName: action.appPackage ?? '',
              label: action.appLabel ?? '',
            ),
            text,
          );
          if (!ok && context.mounted) {
            _showSnackBar(context, 'Could not open the app.');
          }
        }
        selectableRegionState.clearSelection();
      },
      colors: colors,
    );
  }

  /// Build the toolbar button that runs a saved AI prompt against the
  /// selected text. The `{selectedText}` placeholder (if present) is
  /// replaced with the actual selection before handing the prompt over.
  static Widget _aiPromptButton({
    required BuildContext context,
    required ColorScheme colors,
    required SelectableRegionState selectableRegionState,
    required ContextMenuAction action,
    required String? selectedText,
    void Function(String prompt)? onAiPrompt,
  }) {
    final loc = AppLocalizations.of(context);
    return ContextMenuButton(
      icon: Icons.smart_toy_outlined,
      label: action.promptName ?? loc.prompt,
      onTap: () {
        final text = selectedText ?? '';
        final prompt = (action.prompt ?? '').replaceAll('{selectedText}', text);
        if (prompt.isNotEmpty && onAiPrompt != null) {
          onAiPrompt(prompt);
        }
        selectableRegionState.clearSelection();
      },
      colors: colors,
    );
  }

  /// Open the highlight color palette for the current selection.
  static void _createHighlight(
    BuildContext context,
    WidgetRef ref,
    SelectedContent? lastSelectedContent,
    int visibleStartIndex,
    int visibleEndIndex,
    Offset? anchor,
  ) {
    final sel = lastSelectedContent?.plainText.trim() ?? '';
    developer.log(
      '[ANNOT] toolbar tap highlight '
      'sel="${sel.length > 60 ? sel.substring(0, 60) : sel}" '
      'len=${sel.length} visible=$visibleStartIndex..$visibleEndIndex '
      'hasSelection=${lastSelectedContent != null}',
      name: 'epitaka.annotations',
    );
    final activeTab = ref.read(readerTabsProvider).activeTab;
    if (activeTab == null) return;
    final readerState = ref.read(readerDataProvider(activeTab.bookId));
    final anchorPos = anchor ?? Offset.zero;
    AnnotationActions.showHighlightPalette(
      context: context,
      ref: ref,
      bookId: activeTab.bookId,
      bookName: readerState.bookName ?? activeTab.bookId,
      selection: lastSelectedContent,
      visibleStartIndex: visibleStartIndex,
      visibleEndIndex: visibleEndIndex,
      anchor: anchorPos,
    );
  }

  /// Open the markdown note editor for the current selection.
  static void _createNote(
    BuildContext context,
    WidgetRef ref,
    SelectedContent? lastSelectedContent,
    int visibleStartIndex,
    int visibleEndIndex,
  ) {
    final sel = lastSelectedContent?.plainText.trim() ?? '';
    developer.log(
      '[ANNOT] toolbar tap note '
      'sel="${sel.length > 60 ? sel.substring(0, 60) : sel}" '
      'len=${sel.length} visible=$visibleStartIndex..$visibleEndIndex '
      'hasSelection=${lastSelectedContent != null}',
      name: 'epitaka.annotations',
    );
    final activeTab = ref.read(readerTabsProvider).activeTab;
    if (activeTab == null) return;
    final readerState = ref.read(readerDataProvider(activeTab.bookId));
    AnnotationActions.showNoteEditor(
      context: context,
      ref: ref,
      bookId: activeTab.bookId,
      bookName: readerState.bookName ?? activeTab.bookId,
      selection: lastSelectedContent,
      visibleStartIndex: visibleStartIndex,
      visibleEndIndex: visibleEndIndex,
    );
  }

  /// Show a brief snackbar to confirm the action.
  static void _showSnackBar(BuildContext context, String message) {
    try {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 1),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.only(bottom: 80, left: 16, right: 16),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );
    } catch (_) {
      // Can't show snackbar, ignore silently
    }
  }

  /// Resolve the word or phrase to look up in the device dictionary.
  /// Prefers the full selected text (stripped of placeholders and normalized)
  /// so users can look up multi-word phrases or English translations.
  /// Falls back to the word hit-tested under the pointer/anchor when no
  /// text selection is active.
  static String? _lookUpWord({
    required String? selectedText,
    required SelectedContent? lastSelectedContent,
    required GlobalKey? contentHitTestKey,
    required Offset? anchor,
  }) {
    if (selectedText != null && selectedText.trim().isNotEmpty) {
      return selectedText
          .replaceAll('\uFFFC', ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
    }
    if (lastSelectedContent != null &&
        lastSelectedContent.plainText.trim().isNotEmpty) {
      return lastSelectedContent.plainText
          .replaceAll('\uFFFC', ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
    }
    return _dictionaryLookupWord(
      contentHitTestKey: contentHitTestKey,
      anchor: anchor,
      lastSelectedContent: lastSelectedContent,
    );
  }

  /// Resolve the word or phrase to look up for the context-menu Dictionary
  /// item, mirroring the reader's double-tap lookup.
  ///
  /// 1. When text is selected, the FULL selection is used (whitespace
  ///    collapsed, Pāli script converted to Roman) so multi-word phrases
  ///    like "gone forth" are searched as-is instead of being truncated
  ///    to the first word.
  /// 2. Only when there is no selection, hit-tests the render tree at the
  ///    toolbar anchor (the position the menu is shown at — for a
  ///    right-click / long-press that's the pointer position) to find the
  ///    exact word under the menu, exactly like [_selectWordAt] does for
  ///    double-tap.
  static String? _dictionaryLookupWord({
    required GlobalKey? contentHitTestKey,
    required Offset? anchor,
    required SelectedContent? lastSelectedContent,
  }) {
    final phrase = _extractLookupWord(lastSelectedContent);
    if (phrase != null && phrase.isNotEmpty) return phrase;
    // No selection — fall back to the word under the menu position.
    // [buildContextMenu] falls back to a zero anchor when Flutter's
    // contextMenuAnchors throws (a known SelectableRegion crash path) — a
    // zero anchor is not a real position, so skip hit-testing then.
    if (contentHitTestKey != null && anchor != null && anchor != Offset.zero) {
      try {
        final hit = selectWordAt(contentHitTestKey, anchor);
        if (hit != null && hit.isNotEmpty) return hit;
      } catch (_) {
        // Hit-test can throw if the content isn't laid out; return null.
      }
    }
    return null;
  }

  /// Extract the full selected text for dictionary lookup (multi-word
  /// phrases preserved). Returns null if no suitable text is found.
  ///
  /// Language-agnostic: Pāli script conversion is a no-op for Latin text,
  /// and the Unicode-aware cleaner preserves diacritics of any language
  /// (e.g. Vietnamese "được") and inner spaces, so the same path works
  /// for Pāli and translation selections.
  static String? _extractLookupWord(SelectedContent? lastSelectedContent) {
    if (lastSelectedContent == null) return null;
    final raw = lastSelectedContent.plainText
        .replaceAll('\uFFFC', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (raw.isEmpty) return null;
    final cleaned = cleanTranslationWord(convertToRomanPali(raw));
    if (cleaned.isEmpty || cleaned.length < 2 || cleaned.length > 200) {
      return null;
    }
    return cleaned;
  }

  /// Open the dictionary for [word], routing to the panel/dock (desktop
  /// sidebar dock or right column, mobile bottom dock).
  static void _openDictionary(
    BuildContext context,
    WidgetRef ref,
    String word,
  ) {
    if (word.trim().isEmpty) return;
    openDictionaryInPanel(context, ref, word);
  }

  /// Copy the selected text as plain text with proper newlines.
  ///
  /// When a selection exists:
  /// 1. Try paragraph matching — if matching succeeds, builds output from
  ///    paragraph data with explicit [writeln] between every Pāli and
  ///    translation line, and blank lines between paragraphs.
  /// 2. If matching fails, falls back to [SelectedContent.plainText]
  ///    directly (correct content, may lack newlines).
  ///
  /// When there is no selection, builds text from the visible paragraph
  /// range with the same per-line `writeln` approach.
  static Future<void> copyPlainText({
    required WidgetRef ref,
    required BuildContext context,
    required Script script,
    required SelectedContent? lastSelectedContent,
    required int visibleStartIndex,
    required int visibleEndIndex,
  }) async {
    final activeTab = ref.read(readerTabsProvider).activeTab;
    if (activeTab == null) return;

    final readerState = ref.read(readerDataProvider(activeTab.bookId));
    if (readerState.paragraphs.isEmpty) return;

    final settings = ref.read(settingsProvider);
    final enabledLangs = settings.visibleTranslationLangs;

    // ── When a selection exists ────────────────────────────────────
    if (lastSelectedContent != null &&
        lastSelectedContent.plainText.trim().isNotEmpty) {
      // Try paragraph matching first — this gives us exact line boundaries
      // so we can build text with writeln() for guaranteed newlines.
      final paragraphs = _getParagraphsForSelection(
        readerState.paragraphs,
        lastSelectedContent,
        visibleStartIndex,
        visibleEndIndex,
        script: script,
        enabledLangCodes: enabledLangs.isNotEmpty ? enabledLangs.toSet() : null,
        showHeadings: settings.showHeadings,
        displayMode: settings.translationDisplayMode,
        showPali: settings.showPali,
        showTranslation: settings.showTranslation,
      );

      if (paragraphs != null && paragraphs.isNotEmpty) {
        // Matching succeeded → build text from paragraphs with newlines
        final buf = StringBuffer();
        for (int pi = 0; pi < paragraphs.length; pi++) {
          final para = paragraphs[pi];
          for (final line in para.lines) {
            if (line.paliText != null && line.paliText!.trim().isNotEmpty) {
              final pali = convertPaliToScriptPreservingHtml(
                line.paliText!.trim(),
                script,
              );
              buf.writeln(stripTags(pali));
            }
            final translationEntries = enabledLangs.isNotEmpty
                ? line.translations.entries.where(
                    (e) => enabledLangs.contains(e.key),
                  )
                : line.translations.entries;
            for (final entry in translationEntries) {
              final text = entry.value.trim();
              if (text.isNotEmpty) {
                buf.writeln(stripTags(text));
              }
            }
          }
          if (pi < paragraphs.length - 1) buf.writeln();
        }
        final plainText = buf.toString().trim();
        if (plainText.isNotEmpty) {
          Clipboard.setData(ClipboardData(text: plainText));
          return;
        }
      }

      // Matching failed — fallback to exact selection plainText.
      // Content is correct even if newlines may be missing.
      Clipboard.setData(
        ClipboardData(text: lastSelectedContent.plainText.trim()),
      );
      return;
    }

    // ── No selection — build from visible paragraph range ───────────
    final start = visibleStartIndex.clamp(0, readerState.paragraphs.length - 1);
    final end = visibleEndIndex.clamp(0, readerState.paragraphs.length - 1);

    final buf = StringBuffer();
    for (int pi = start; pi <= end; pi++) {
      final para = readerState.paragraphs[pi];
      for (final line in para.lines) {
        if (line.paliText != null && line.paliText!.trim().isNotEmpty) {
          final pali = convertPaliToScriptPreservingHtml(
            line.paliText!.trim(),
            script,
          );
          buf.writeln(stripTags(pali));
        }
        final translationEntries = enabledLangs.isNotEmpty
            ? line.translations.entries.where(
                (e) => enabledLangs.contains(e.key),
              )
            : line.translations.entries;
        for (final entry in translationEntries) {
          final text = entry.value.trim();
          if (text.isNotEmpty) {
            buf.writeln(stripTags(text));
          }
        }
      }
      if (pi < end) buf.writeln();
    }

    final plainText = buf.toString().trim();
    if (plainText.isEmpty) return;

    Clipboard.setData(ClipboardData(text: plainText));
  }

  /// Copy selected content (or plain text fallback) with formatting.
  /// Uses paragraph matching for formatted copy (bold, italic, newlines)
  /// when it can identify the selected paragraphs. When matching fails,
  /// falls back to [SelectedContent.plainText] — the exact text Flutter's
  /// SelectionArea provides, with newlines preserved — instead of the
  /// visible paragraph range (which caused "too much copied" bugs).
  ///
  /// Always guarantees at least a plain-text copy of the selected text if
  /// [lastSelectedContent] is non-null, regardless of paragraph matching
  /// success or failures.
  static Future<void> copySelectedContent({
    required WidgetRef ref,
    required BuildContext context,
    required CopyScope scope,
    required bool addQuote,
    required SelectedContent? lastSelectedContent,
    required int visibleStartIndex,
    required int visibleEndIndex,
    Script? script,
  }) async {
    // ── Guaranteed plain-text fallback (runs unless we succeed below) ──
    // Capture the selected text early so we always have it, even if the
    // provider/theme lookup throws below.
    final fallbackText = lastSelectedContent?.plainText.trim() ?? '';
    developer.log(
      '[COPY] entered lastSelectedContent=$lastSelectedContent '
      'fallbackText="${fallbackText.length > 100 ? fallbackText.substring(0, 100) : fallbackText}" '
      'len=${fallbackText.length}',
      name: 'epitaka.copy',
    );

    try {
      final activeTab = ref.read(readerTabsProvider).activeTab;
      if (activeTab == null) {
        developer.log('[COPY] ABORT activeTab is null', name: 'epitaka.copy');
        throw StateError('activeTab is null');
      }

      final readerState = ref.read(readerDataProvider(activeTab.bookId));
      if (readerState.paragraphs.isEmpty) {
        developer.log(
          '[COPY] ABORT paragraphs empty for bookId=$activeTab.bookId',
          name: 'epitaka.copy',
        );
        throw StateError('paragraphs empty');
      }

      final settings = ref.read(settingsProvider);

      // Theme.of(context) can throw if the context is no longer mounted.
      // Wrap in try/catch so we can still fall back to plain text.
      Color paliColor;
      Color transColor;
      try {
        final brightness = Theme.of(context).brightness;
        paliColor = settings.paliColorPair.resolve(brightness);
        transColor = settings.translationColorFor(brightness);
      } catch (e) {
        developer.log(
          '[COPY] Theme resolution failed: $e',
          name: 'epitaka.copy',
        );
        paliColor = const Color(0xFF7A2E1D);
        transColor = const Color(0xFF33312E);
      }

      final enabledLangs = settings.visibleTranslationLangs;
      final effectiveScript = script ?? settings.paliScript;

      final paragraphs = _getParagraphsForSelection(
        readerState.paragraphs,
        lastSelectedContent,
        visibleStartIndex,
        visibleEndIndex,
        script: effectiveScript,
        enabledLangCodes: enabledLangs.isNotEmpty ? enabledLangs.toSet() : null,
        showHeadings: settings.showHeadings,
        displayMode: settings.translationDisplayMode,
        showPali: settings.showPali,
        showTranslation: settings.showTranslation,
      );

      if (paragraphs != null && paragraphs.isNotEmpty) {
        // Paragraph matching succeeded → do formatted copy
        developer.log(
          '[COPY] paragraph match OK, ${paragraphs.length} paragraphs, '
          'fallbackText="${fallbackText.length > 80 ? fallbackText.substring(0, 80) : fallbackText}"',
          name: 'epitaka.copy',
        );
        String citation = '';
        if (addQuote) {
          final notifier = ref.read(
            readerDataProvider(activeTab.bookId).notifier,
          );
          final firstPara = paragraphs.first;
          final nearbyHeading = notifier.findNearbyHeading(firstPara.paraId);
          citation = buildCitationFromTemplate(
            settings.quoteTemplate,
            activeTab.bookId,
            readerState.bookName,
            nearbyHeading,
            firstAvailablePageNumbers(paragraphs),
            paraId: firstPara.paraId,
          );
        }

        // A link to the copied passage, unless the user turned it off in
        // Settings. It opens the app at this position and falls back to
        // the website at the same place.
        var link = '';
        if (settings.copyIncludeLink) {
          final firstPara = paragraphs.first;
          int? firstLineId;
          for (final line in firstPara.lines) {
            if (line.lineId >= 0) {
              firstLineId = line.lineId;
              break;
            }
          }
          link = await buildLocationUrl(
            ref: ref,
            bookId: activeTab.bookId,
            paraId: firstPara.paraId,
            lineId: firstLineId,
          );
        }

        await ReadingClipboard.copyWithTemplate(
          paragraphs,
          scope: scope,
          template: settings.quoteTemplate,
          citation: citation,
          bookId: activeTab.bookId,
          bookName: readerState.bookName,
          htmlColor: transColor,
          paliCssColor: paliColor,
          enabledLangCodes: enabledLangs.isNotEmpty
              ? enabledLangs.toSet()
              : null,
          script: effectiveScript,
          link: link,
        );

        // Rich copy succeeded — done.
        developer.log('[COPY] rich copy OK', name: 'epitaka.copy');
        return;
      }

      developer.log(
        '[COPY] paragraph match FAILED, will use fallback text',
        name: 'epitaka.copy',
      );
    } catch (e) {
      // Any error in the rich-copy path — log and fall through to plain
      // text below.
      developer.log('[COPY] rich-copy exception: $e', name: 'epitaka.copy');
    }

    // ── Guaranteed plain-text fallback ────────────────────────────────
    // Always write the selected text to clipboard, even if everything above
    // failed. This ensures tapping Copy always produces at least plain text.
    if (fallbackText.isNotEmpty) {
      developer.log(
        '[COPY] writing fallback plain text (len=${fallbackText.length})',
        name: 'epitaka.copy',
      );
      await Clipboard.setData(ClipboardData(text: fallbackText));
    } else {
      developer.log(
        '[COPY] fallback text is empty — nothing to copy',
        name: 'epitaka.copy',
      );
    }
  }

  /// Resolve the paragraph range to copy from the user's text selection.
  ///
  /// Uses a "displayed text" matching approach: builds the exact text a user
  /// sees on screen (with Pali script conversion applied) from each paragraph,
  /// mirrors how Flutter's [SelectionArea] concatenates [Selectable] children
  /// with `\n` separators, then locates the selected text within this combined
  /// string to determine which paragraphs are actually selected.
  ///
  /// Returns `null` when matching fails (callers should fall back to
  /// [SelectedContent.plainText] directly rather than guessing a paragraph
  /// range).
  static List<ParagraphData>? _getParagraphsForSelection(
    List<ParagraphData> allParagraphs,
    SelectedContent? selection,
    int visibleStartIndex,
    int visibleEndIndex, {
    Script script = Script.roman,
    Set<String>? enabledLangCodes,
    int? nearParaIndex,
    bool showHeadings = true,
    TranslationDisplayMode displayMode = TranslationDisplayMode.lineByLine,
    bool showPali = true,
    bool showTranslation = true,
  }) {
    if (selection == null || selection.plainText.trim().isEmpty) {
      return null;
    }

    final trimmed = _buildTrimmedSelectionParagraphs(
      allParagraphs,
      selection.plainText,
      script,
      visibleStartIndex: visibleStartIndex,
      visibleEndIndex: visibleEndIndex,
      enabledLangCodes: enabledLangCodes,
      nearParaIndex: nearParaIndex,
      showHeadings: showHeadings,
      displayMode: displayMode,
      showPali: showPali,
      showTranslation: showTranslation,
    );
    if (trimmed != null && trimmed.isNotEmpty) {
      return trimmed;
    }

    // Matching failed — return null. Callers should fall back to
    // SelectedContent.plainText (the exact text from Flutter's
    // SelectionArea) rather than guessing from the visible range.
    return null;
  }

  /// The start of the occurrence of [needle] in [combined] whose paragraph
  /// is nearest paragraph index [near] (ties go to the earlier one), or the
  /// first occurrence when none of them sits in a known paragraph.
  ///
  /// A word such as "bhikkhave" occurs in many paragraphs of the window; the
  /// first one is rarely the one the user selected.
  static int _occurrenceNearParagraph(
    String combined,
    String needle,
    List<_Segment> segments,
    List<int> segEnd,
    Map<int, int> indexOfPara,
    int near,
  ) {
    var best = -1;
    var bestDistance = 0;
    var seg = 0;
    for (
      var pos = combined.indexOf(needle);
      pos >= 0;
      pos = combined.indexOf(needle, pos + 1)
    ) {
      // The first segment that reaches [pos], as the caller finds it.
      while (seg < segments.length - 1 && pos > segEnd[seg]) {
        seg++;
      }
      final index = indexOfPara[segments[seg].paraId];
      if (index == null) continue;
      final distance = (index - near).abs();
      if (best < 0 || distance < bestDistance) {
        best = pos;
        bestDistance = distance;
      }
    }
    return best < 0 ? combined.indexOf(needle) : best;
  }

  /// Finds the longest word-aligned run of [needle] that occurs in
  /// [combined], after dropping a little unmatched text from either end.
  ///
  /// The selection text comes from the rendered page, so it can include
  /// things the copy does not format: the book title above the content, a
  /// note chip label at the end of a line. Exact matching then fails and
  /// the caller would fall back to Flutter's concatenated selection, which
  /// has no line breaks at all. Trimming that edge text recovers the
  /// passage in between, so the formatted copy still wins.
  static ({int pos, int length})? _matchIgnoringEdgeNoise(
    String combined,
    String needle,
  ) {
    // Edge noise is a title or a chip label, never paragraphs of content.
    const maxTrim = 240;

    // Trailing noise: cut whole words from the end until the rest is found.
    for (
      var end = needle.length - 1;
      end > 0 && end > needle.length - maxTrim;
      end--
    ) {
      if (!_isBreak(needle[end])) continue; // cut at a word boundary
      final cut = needle.substring(0, end);
      final pos = combined.indexOf(cut);
      if (pos >= 0) return (pos: pos, length: cut.length);
    }

    // Leading noise: cut whole words from the start until the rest is found.
    for (var start = 1; start < needle.length && start < maxTrim; start++) {
      if (!_isBreak(needle[start - 1])) continue; // cut at a word boundary
      final cut = needle.substring(start);
      final pos = combined.indexOf(cut);
      if (pos >= 0) return (pos: pos, length: cut.length);
    }
    return null;
  }

  /// Whether [c] is a whitespace break, i.e. a word boundary in the
  /// normalized selection text.
  static bool _isBreak(String c) =>
      c == ' ' || c == '\n' || c == '\t' || c == '\r';

  /// Builds the exact selected sub-range of content as trimmed
  /// [ParagraphData]/[LineData] objects, using "displayed text" matching
  /// (required for non-Roman scripts) plus offset mapping back through
  /// tag-stripping and whitespace-normalization, so only the characters the
  /// user actually selected are returned — not whole paragraphs.
  ///
  /// Strips U+FFFC (Object Replacement Character) from the input selected
  /// text before matching. Flutter's SelectionArea inserts U+FFFC wherever
  /// a [WidgetSpan] appears in a [Text.rich] (e.g. inline chips), so
  /// stripping them is necessary for reliable matching.
  ///
  /// Returns null if no match is found (caller should fall back).
  static List<ParagraphData>? _buildTrimmedSelectionParagraphs(
    List<ParagraphData> allParagraphs,
    String selectedText,
    Script script, {
    int visibleStartIndex = 0,
    int visibleEndIndex = 0,
    Set<String>? enabledLangCodes,
    int? nearParaIndex,
    bool showHeadings = true,
    TranslationDisplayMode displayMode = TranslationDisplayMode.lineByLine,
    bool showPali = true,
    bool showTranslation = true,
  }) {
    // Check for hidden characters (U+FFFC from WidgetSpan, zero-width chars)
    final hasFffc = selectedText.contains('\u{FFFC}');
    final rawLen = selectedText.length;
    // Strip U+FFFC (Object Replacement Character) which Flutter inserts
    // for WidgetSpan children (e.g., variant annotation chips). Without
    // this, matching fails when the selection includes variant annotations.
    final cleaned = selectedText.replaceAll('\u{FFFC}', '');
    final strippedCount = rawLen - cleaned.length;
    final needle = _normalizeText(cleaned);
    developer.log(
      '[COPY_MATCH] needle="${needle.length > 200 ? needle.substring(0, 200) : needle}" '
      'len=${needle.length} rawLen=$rawLen hasFFFC=$hasFffc stripped=$strippedCount',
      name: 'epitaka.copy',
    );
    if (needle.isEmpty || allParagraphs.isEmpty) {
      developer.log(
        '[COPY_MATCH] ABORT needleEmpty=${needle.isEmpty} paragraphsEmpty=${allParagraphs.isEmpty}',
        name: 'epitaka.copy',
      );
      return null;
    }

    // Use the full paragraph range for matching so that cross-paragraph
    // selections are always found, regardless of visible viewport position.
    // Lookup so we can preserve pageNumber/heading/etc. when rebuilding.
    final paraLookup = <int, ParagraphData>{
      for (final p in allParagraphs) p.paraId: p,
    };

    // Build one segment per heading text + Pāli line + enabled
    // translation, in the same order Flutter's SelectionArea would
    // present them (headings rendered before lines).
    //
    // This must mirror ReadingParagraph's layout exactly: a segment for
    // text the reader does not draw (or a missing segment for text it
    // does) makes the selected plainText no longer a substring of the
    // combined text, and Copy falls back to the unformatted selection.
    final segments = _buildDisplaySegments(
      allParagraphs,
      script: script,
      enabledLangCodes: enabledLangCodes,
      displayMode: displayMode,
      showPali: showPali,
      showTranslation: showTranslation,
      showHeadings: showHeadings,
    );
    if (segments.isEmpty) return null;

    // Concatenate normalized segment text, tracking per-segment offset
    // ranges in the combined string and a normalized->tagged offset map
    // for each segment.
    final combinedBuf = StringBuffer();
    final segStart = <int>[];
    final segEnd = <int>[];
    final segNormMap = <List<int>>[];

    for (final seg in segments) {
      final (normText, normMap) = _normalizeWithMap(seg.strippedText);
      final finalMap = [
        for (final idx in normMap) seg.strippedToTaggedMap[idx],
      ];
      // NO separator between segments — Flutter's SelectionArea concatenates
      // selectable children's text without any separator (no \n, no space).
      segStart.add(combinedBuf.length);
      combinedBuf.write(normText);
      segEnd.add(combinedBuf.length);
      segNormMap.add(finalMap);
    }

    final combinedText = combinedBuf.toString();
    developer.log(
      '[COPY_MATCH] combinedText len=${combinedText.length} '
      'start="${combinedText.length > 100 ? combinedText.substring(0, 100) : combinedText}"',
      name: 'epitaka.copy',
    );
    var matchPos = nearParaIndex == null
        ? combinedText.indexOf(needle)
        : _occurrenceNearParagraph(
            combinedText,
            needle,
            segments,
            segEnd,
            {
              for (var i = 0; i < allParagraphs.length; i++)
                allParagraphs[i].paraId: i,
            },
            nearParaIndex,
          );
    var matchLength = needle.length;
    if (matchPos < 0) {
      // The selection can carry text that is not paragraph content — the
      // book title above the first line, a chip label at the end — which
      // breaks the exact search even though the passage in between is all
      // there. Drop that edge text so copying a long passage still keeps
      // its paragraph and line breaks instead of collapsing into one line.
      final trimmedMatch = _matchIgnoringEdgeNoise(combinedText, needle);
      if (trimmedMatch != null) {
        matchPos = trimmedMatch.pos;
        matchLength = trimmedMatch.length;
      }
    }
    developer.log(
      '[COPY_MATCH] indexOf result=$matchPos (needleLen=${needle.length}, '
      'matchedLen=$matchLength)',
      name: 'epitaka.copy',
    );
    if (matchPos < 0) {
      // Log a snippet for comparison
      developer.log(
        '[COPY_MATCH] MISMATCH! Needle="${needle.length > 80 ? needle.substring(0, 80) : needle}"',
        name: 'epitaka.copy',
      );
      developer.log(
        '[COPY_MATCH] MISMATCH! Combined="${combinedText.length > 80 ? combinedText.substring(0, 80) : combinedText}"',
        name: 'epitaka.copy',
      );
      return null;
    }
    final matchEnd = matchPos + matchLength;

    int startSegIdx = -1, endSegIdx = -1;
    int startOffsetInSeg = 0, endOffsetInSeg = 0;
    for (int i = 0; i < segments.length; i++) {
      if (matchPos >= segStart[i] && matchPos <= segEnd[i]) {
        startSegIdx = i;
        startOffsetInSeg = matchPos - segStart[i];
        break;
      }
    }
    for (int i = 0; i < segments.length; i++) {
      if (matchEnd >= segStart[i] && matchEnd <= segEnd[i]) {
        endSegIdx = i;
        endOffsetInSeg = matchEnd - segStart[i];
        break;
      }
    }
    if (startSegIdx < 0 || endSegIdx < 0 || startSegIdx > endSegIdx) {
      return null;
    }

    // Trim only the boundary segments' tagged text to the matched range.
    final trimmedSegments = <_Segment>[];
    for (int i = startSegIdx; i <= endSegIdx; i++) {
      final seg = segments[i];
      int cutStart = 0;
      int cutEnd = seg.taggedText.length;

      if (i == startSegIdx) {
        cutStart = startOffsetInSeg < segNormMap[i].length
            ? segNormMap[i][startOffsetInSeg]
            : seg.taggedText.length;
      }
      if (i == endSegIdx) {
        if (endOffsetInSeg <= 0) {
          cutEnd = 0;
        } else if (endOffsetInSeg - 1 < segNormMap[i].length) {
          cutEnd = segNormMap[i][endOffsetInSeg - 1] + 1;
        } else {
          cutEnd = seg.taggedText.length;
        }
      }
      if (cutStart > cutEnd) cutStart = cutEnd;

      final cut = seg.withText(
        seg.taggedText.substring(cutStart, cutEnd),
        cutStart,
      );
      final parts = seg.parts;
      if (parts == null) {
        trimmedSegments.add(cut);
        continue;
      }
      // A joined block (side-by-side / joined modes) is one selectable unit
      // on screen but several lines in the book. Split the matched range at
      // the block's line boundaries so Copy writes one line per line instead
      // of the block's single run of text.
      for (final part in parts) {
        final from = part.start - cutStart;
        final to = part.end - cutStart;
        if (to <= 0 || from >= cut.text.length) continue;
        final text = cut.text
            .substring(from.clamp(0, cut.text.length), to.clamp(0, cut.text.length))
            .trim();
        if (text.isEmpty) continue;
        trimmedSegments.add(
          _Segment.line(
            paraId: seg.paraId,
            lineId: part.lineId,
            isPali: seg.isPali,
            langCode: seg.langCode,
            text: text,
          ),
        );
      }
    }

    return _regroupSegmentsIntoParagraphs(trimmedSegments, paraLookup);
  }

  /// Build one segment per selectable block the reader actually draws, in the
  /// order [SelectionArea] presents them.
  ///
  /// The order depends on the display mode: line-by-line draws each line's
  /// Pāli followed by that line's translations, while the joined modes
  /// (side-by-side and translations-hidden) draw ONE Pāli block per paragraph
  /// and ONE block per translation language, the paragraph's lines joined by
  /// a space. Building the line-by-line order in a joined mode made every
  /// selection longer than one line unmatched, and Copy then fell back to
  /// Flutter's concatenated selection text, which has no line breaks at all.
  static List<_Segment> _buildDisplaySegments(
    List<ParagraphData> paragraphs, {
    required Script script,
    required Set<String>? enabledLangCodes,
    required TranslationDisplayMode displayMode,
    required bool showPali,
    required bool showTranslation,
    required bool showHeadings,
  }) {
    final segments = <_Segment>[];

    // The reader collapses to joined Pāli when translations are off,
    // whatever mode is stored (ReadingParagraph._buildContentBlock).
    final mode = showTranslation
        ? displayMode
        : TranslationDisplayMode.hideJoinLines;
    final joined = mode != TranslationDisplayMode.lineByLine;
    // Translations are one joined block per language in side-by-side, and
    // alone in the joined Pāli mode when Pāli is hidden. Line-by-line draws
    // them per line even when Pāli is hidden, so they are not joined then.
    final joinedTranslations =
        showTranslation &&
        (mode == TranslationDisplayMode.sideBySide || !showPali);

    for (final para in paragraphs) {
      final heading = para.heading;
      // A heading paragraph's first line is the heading title itself; the
      // reader draws the styled heading block instead of that line's Pāli
      // (and hides the whole line when headings are turned off).
      final isHeadingPara = heading != null && heading.level < 10;
      final headingHidden = isHeadingPara && !showHeadings;
      // Paragraph headings are rendered as selectable widgets — include them
      // so the combined text matches Flutter's plainText when the selection
      // spans heading text. Level-10 rows are inline section markers whose
      // text already belongs to the body, so the reader draws no heading
      // block for them (see ReadingParagraph._isHeadingParagraph); adding one
      // here would insert text Flutter never selected and break every
      // selection that crosses the marker.
      if (showHeadings &&
          isHeadingPara &&
          heading.title.trim().isNotEmpty) {
        final tagged = convertPaliToScriptPreservingHtml(
          heading.title.trim(),
          script,
        );
        final (stripped, map) = _stripTagsWithMap(tagged);
        segments.add(
          _Segment(
            paraId: para.paraId,
            lineId: -1, // Not a real line — heading only
            isPali: true,
            langCode: null,
            taggedText: tagged,
            strippedText: stripped,
            strippedToTaggedMap: map,
          ),
        );
      }

      if (!joined) {
        for (final line in para.lines) {
          final isHeadingLine =
              isHeadingPara && identical(line, para.lines.first);
          // With headings hidden the whole title line disappears, so it
          // contributes no Pāli or translation text to the selection.
          if (isHeadingLine && headingHidden) continue;
          if (showPali &&
              !isHeadingLine &&
              line.paliText != null &&
              line.paliText!.trim().isNotEmpty) {
            final tagged = convertPaliToScriptPreservingHtml(
              line.paliText!.trim(),
              script,
            );
            final (stripped, map) = _stripTagsWithMap(tagged);
            segments.add(
              _Segment(
                paraId: para.paraId,
                lineId: line.lineId,
                isPali: true,
                langCode: null,
                taggedText: tagged,
                strippedText: stripped,
                strippedToTaggedMap: map,
              ),
            );
          }
          if (!showTranslation) continue;
          final entries =
              enabledLangCodes != null && enabledLangCodes.isNotEmpty
              ? line.translations.entries.where(
                  (e) => enabledLangCodes.contains(e.key),
                )
              : line.translations.entries;
          for (final entry in entries) {
            final tagged = entry.value.trim();
            if (tagged.isEmpty) continue;
            final (stripped, map) = _stripTagsWithMap(tagged);
            segments.add(
              _Segment(
                paraId: para.paraId,
                lineId: line.lineId,
                isPali: false,
                langCode: entry.key,
                taggedText: tagged,
                strippedText: stripped,
                strippedToTaggedMap: map,
              ),
            );
          }
        }
        continue;
      }

      // Joined: one Pāli block for the paragraph, then one block per
      // translation language.
      if (showPali) {
        final parts = <({int lineId, String text})>[];
        for (final line in para.lines) {
          if (isHeadingPara && identical(line, para.lines.first)) continue;
          final pali = line.paliText;
          if (pali == null || pali.trim().isEmpty) continue;
          parts.add((lineId: line.lineId, text: pali));
        }
        final block = _joinedSegment(
          paraId: para.paraId,
          isPali: true,
          parts: parts,
          script: script,
        );
        if (block != null) segments.add(block);
      }

      if (joinedTranslations) {
        for (final langCode in _translationLangs(enabledLangCodes, para)) {
          final parts = <({int lineId, String text})>[];
          for (final line in para.lines) {
            // With headings hidden the reader drops the title line and its
            // translation together with the heading block.
            if (isHeadingPara &&
                !showHeadings &&
                identical(line, para.lines.first)) {
              continue;
            }
            final text = line.translations[langCode];
            if (text == null || text.trim().isEmpty) continue;
            parts.add((lineId: line.lineId, text: text));
          }
          final block = _joinedSegment(
            paraId: para.paraId,
            isPali: false,
            langCode: langCode,
            parts: parts,
            script: script,
          );
          if (block != null) segments.add(block);
        }
      }
    }
    return segments;
  }

  /// Languages drawn as joined translation blocks: the enabled ones, or every
  /// language the paragraph carries when none was given.
  static List<String> _translationLangs(
    Set<String>? enabledLangCodes,
    ParagraphData para,
  ) {
    if (enabledLangCodes != null && enabledLangCodes.isNotEmpty) {
      return enabledLangCodes.toList();
    }
    final langs = <String>{};
    for (final line in para.lines) {
      langs.addAll(line.translations.keys);
    }
    return langs.toList();
  }

  /// One joined display block: a paragraph's lines as the reader draws them,
  /// joined by a space, with the range each line occupies inside the block so
  /// a matched block can be split back into its lines.
  ///
  /// The block's text is converted to [script] AS A WHOLE: the converter is
  /// not compositional (Roman text of more than one sentence is lower-cased
  /// as a whole), so converting each line and joining the results would not
  /// match what the reader paints.
  static _Segment? _joinedSegment({
    required int paraId,
    required bool isPali,
    required List<({int lineId, String text})> parts,
    required Script script,
    String? langCode,
  }) {
    if (parts.isEmpty) return null;

    final raw = StringBuffer();
    final bounds = <({int lineId, int start, int end})>[];
    for (final part in parts) {
      if (raw.isNotEmpty) raw.write(' ');
      final start = raw.length;
      raw.write(part.text);
      bounds.add((lineId: part.lineId, start: start, end: raw.length));
    }
    final rawText = raw.toString();
    final tagged = isPali
        ? convertPaliToScriptPreservingHtml(rawText, script)
        : rawText;
    final (stripped, map) = _stripTagsWithMap(tagged);
    if (stripped.trim().isEmpty) return null;

    // A line's range is measured by converting the raw prefix up to it
    // rather than assuming conversion keeps character counts.
    int taggedAt(int rawOffset) => isPali
        ? convertPaliToScriptPreservingHtml(
            rawText.substring(0, rawOffset),
            script,
          ).length
        : rawOffset;

    List<_LinePart> measureParts() {
      final lineParts = <_LinePart>[];
      for (final bound in bounds) {
        final start = taggedAt(bound.start);
        final end = taggedAt(bound.end);
        if (end > start) {
          lineParts.add(
            _LinePart(lineId: bound.lineId, start: start, end: end),
          );
        }
      }
      return lineParts;
    }

    return _Segment(
      paraId: paraId,
      lineId: -1,
      isPali: isPali,
      langCode: langCode,
      taggedText: tagged,
      strippedText: stripped,
      strippedToTaggedMap: map,
      measureParts: measureParts,
    );
  }

  /// Rebuild [ParagraphData]/[LineData] objects from a flat, trimmed
  /// segment list, preserving each paragraph's original pageNumber/heading.
  ///
  /// A joined display block delivers all of a paragraph's Pāli lines and then
  /// its translation lines, so the two halves of one line can arrive far
  /// apart. They are merged here by line, and the lines put in book order, so
  /// each translation ends up under its own Pāli line instead of in a second
  /// block below it.
  static List<ParagraphData> _regroupSegmentsIntoParagraphs(
    List<_Segment> segs,
    Map<int, ParagraphData> paraLookup,
  ) {
    final grouped = <int, Map<int, _LineTexts>>{};

    for (final seg in segs) {
      if (seg.text.trim().isEmpty) continue;
      final lines = grouped.putIfAbsent(seg.paraId, () => {});
      final line = lines.putIfAbsent(seg.lineId, _LineTexts.new);
      final langCode = seg.langCode;
      final text = _balancedMarkup(seg.text);
      if (seg.isPali) {
        line.pali = text;
      } else if (langCode != null) {
        line.translations[langCode] = text;
      }
    }

    final result = <ParagraphData>[];
    for (final entry in grouped.entries) {
      final orig = paraLookup[entry.key];
      if (orig == null) continue;
      final lineIds = entry.value.keys.toList()..sort();
      final lines = <LineData>[];
      for (final lineId in lineIds) {
        final line = entry.value[lineId]!;
        final pali = line.pali;
        if ((pali == null || pali.isEmpty) && line.translations.isEmpty) {
          continue;
        }
        lines.add(
          LineData(
            lineId: lineId,
            paliText: pali,
            translations: Map.of(line.translations),
            normalizedText: '',
          ),
        );
      }
      if (lines.isNotEmpty) result.add(orig.copyWith(lines: lines));
    }
    return result;
  }

  /// Any tag, opening or closing, with its position.
  static final _anyTag = RegExp(r'<(/)?([a-zA-Z][a-zA-Z0-9]*)[^>]*>');

  /// [text] with its markup kept when every tag in it is closed inside it, or
  /// with the markup removed when a trim or a line split cut a pair in half.
  ///
  /// A tag split across two lines would otherwise paste as a literal `</b>`
  /// at the start of one of them.
  static String _balancedMarkup(String text) {
    if (!text.contains('<')) return text;
    final open = <String, int>{};
    for (final match in _anyTag.allMatches(text)) {
      final name = match.group(2)!.toLowerCase();
      // <br> and <hr> stand alone; they are never closed.
      if (name == 'br' || name == 'hr') continue;
      open[name] = (open[name] ?? 0) + (match.group(1) == '/' ? -1 : 1);
    }
    return open.values.any((count) => count != 0) ? stripTags(text) : text;
  }

  /// Strip HTML tags from [html], returning the stripped text plus a map
  /// where map[i] is the index in [html] that stripped-text char i came from.
  ///
  /// `<br>` becomes a newline first, because that is how the reader paints
  /// it: a line with a hard break on screen would otherwise be matched
  /// without its break and the selection would stop matching.
  static (String, List<int>) _stripTagsWithMap(String html) {
    final br = RegExp(r'<br\s*/?>', caseSensitive: false);
    final buf = StringBuffer();
    final map = <int>[];
    bool inTag = false;
    for (int i = 0; i < html.length; i++) {
      final c = html[i];
      if (!inTag && c == '<') {
        final match = br.matchAsPrefix(html, i);
        if (match != null) {
          buf.write('\n');
          map.add(i);
          i = match.end - 1;
          continue;
        }
      }
      if (c == '<') {
        inTag = true;
        continue;
      }
      if (c == '>') {
        inTag = false;
        continue;
      }
      if (!inTag) {
        buf.write(c);
        map.add(i);
      }
    }
    return (buf.toString(), map);
  }

  /// Collapse whitespace runs to a single space (like [_normalizeText]) but
  /// also return a map from each output char index to the index in the
  /// input string it came from, so offsets found in normalized text can be
  /// mapped back to the pre-normalization (but still tag-stripped) text.
  static (String, List<int>) _normalizeWithMap(String s) {
    final buf = StringBuffer();
    final map = <int>[];
    bool inWhitespace = false;
    for (int i = 0; i < s.length; i++) {
      final c = s[i];
      if (c == ' ' || c == '\n' || c == '\t' || c == '\r') {
        if (!inWhitespace) {
          buf.write(' ');
          map.add(i);
          inWhitespace = true;
        }
      } else {
        buf.write(c);
        map.add(i);
        inWhitespace = false;
      }
    }
    return (buf.toString(), map);
  }

  /// Normalize whitespace for reliable text matching:
  /// collapse runs of whitespace to a single space.
  static String _normalizeText(String text) {
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Share the selected text via the system share sheet,
  /// including a citation (like Excerpt) built from the quote template.
  static Future<void> shareText({
    required WidgetRef ref,
    required BuildContext context,
    required SelectedContent? lastSelectedContent,
    required int visibleStartIndex,
    required int visibleEndIndex,
  }) async {
    final activeTab = ref.read(readerTabsProvider).activeTab;
    if (activeTab == null) return;

    final readerState = ref.read(readerDataProvider(activeTab.bookId));
    if (readerState.paragraphs.isEmpty) return;

    final settings = ref.read(settingsProvider);

    // Build content with citation (like excerpt)
    String textToShare;
    // Start of the shared passage, for the link appended below.
    int? shareParaId;
    int? shareLineId;

    if (lastSelectedContent != null &&
        lastSelectedContent.plainText.trim().isNotEmpty) {
      // Try paragraph matching to get citation
      final enabledLangs = settings.visibleTranslationLangs;
      final paragraphs = _getParagraphsForSelection(
        readerState.paragraphs,
        lastSelectedContent,
        visibleStartIndex,
        visibleEndIndex,
        script: settings.paliScript,
        enabledLangCodes: enabledLangs.isNotEmpty ? enabledLangs.toSet() : null,
        showHeadings: settings.showHeadings,
        displayMode: settings.translationDisplayMode,
        showPali: settings.showPali,
        showTranslation: settings.showTranslation,
      );

      if (paragraphs != null && paragraphs.isNotEmpty) {
        // Build plain text from paragraphs first
        final buf = StringBuffer();
        for (int pi = 0; pi < paragraphs.length; pi++) {
          final para = paragraphs[pi];
          for (final line in para.lines) {
            if (line.paliText != null && line.paliText!.trim().isNotEmpty) {
              buf.writeln(stripTags(line.paliText!.trim()));
            }
            final translationEntries = enabledLangs.isNotEmpty
                ? line.translations.entries.where(
                    (e) => enabledLangs.contains(e.key),
                  )
                : line.translations.entries;
            for (final entry in translationEntries) {
              if (entry.value.trim().isNotEmpty) {
                buf.writeln(stripTags(entry.value.trim()));
              }
            }
          }
          if (pi < paragraphs.length - 1) buf.writeln();
        }
        textToShare = buf.toString().trim();

        // Only add citation/reference (and the passage link) if text has
        // >= 3 words.
        // For short selections (< 3 words), share text alone
        // so users can share single words for dictionary lookup.
        final wordCount = textToShare.split(RegExp(r'\s+')).length;
        if (wordCount >= 3) {
          final notifier = ref.read(
            readerDataProvider(activeTab.bookId).notifier,
          );
          final firstPara = paragraphs.first;
          final nearbyHeading = notifier.findNearbyHeading(firstPara.paraId);
          final citation = buildCitationFromTemplate(
            settings.quoteTemplate,
            activeTab.bookId,
            readerState.bookName,
            nearbyHeading,
            firstAvailablePageNumbers(paragraphs),
            paraId: firstPara.paraId,
          );
          if (citation.isNotEmpty) {
            textToShare = '$textToShare\n$citation';
            shareParaId = firstPara.paraId;
            for (final line in firstPara.lines) {
              if (line.lineId >= 0) {
                shareLineId = line.lineId;
                break;
              }
            }
          }
        }
      } else {
        // Fallback: just use the selected text without citation
        textToShare = lastSelectedContent.plainText.trim();
      }
    } else {
      // Fallback: build text from visible paragraphs
      final start = (visibleStartIndex - 5).clamp(
        0,
        readerState.paragraphs.length - 1,
      );
      final end = (visibleEndIndex + 5).clamp(
        0,
        readerState.paragraphs.length - 1,
      );
      final buf = StringBuffer();
      for (int i = start; i <= end; i++) {
        final para = readerState.paragraphs[i];
        for (final line in para.lines) {
          if (line.paliText != null && line.paliText!.trim().isNotEmpty) {
            buf.writeln(stripTags(line.paliText!.trim()));
          }
          for (final entry in line.translations.entries) {
            if (entry.value.trim().isNotEmpty) {
              buf.writeln(stripTags(entry.value.trim()));
            }
          }
        }
        if (i < end) buf.writeln();
      }
      textToShare = buf.toString().trim();
      shareParaId = readerState.paragraphs[start].paraId;
    }

    if (textToShare.isEmpty) return;

    // Share the passage with a link to where it was read from, unless the
    // user turned that off in Settings.
    if (settings.copyIncludeLink && shareParaId != null) {
      final link = await buildLocationUrl(
        ref: ref,
        bookId: activeTab.bookId,
        paraId: shareParaId,
        lineId: shareLineId,
      );
      textToShare = '$textToShare\n\n$link';
    }

    await SharePlus.instance.share(ShareParams(text: textToShare));
  }

  /// Copy a share link to the current position (paragraph + optional line)
  /// to the clipboard, optionally including the selected text.
  ///
  /// Generates an app-link URL (https://epitaka.org/app/...) so tapping it
  /// opens the app at the passage. The website rewrites the same URL to its
  /// canonical /{lang}/book/... form when the app isn't available:
  ///   https://epitaka.org/app/{lang}/{bookId}/{heading-slug}#{paraId}-{lineId}
  ///
  /// The heading slug is the nearest section heading's lowercased title with
  /// punctuation dropped and spaces turned into hyphens, plus its para_id —
  /// the website's own section URL form ("1. Yamakavaggo" →
  /// `1-yamakavaggo-4`).
  static Future<void> copyLink({
    required WidgetRef ref,
    required String bookId,
    required int? paraId,
    int? lineId,
    String? text,
  }) async {
    final url = await buildLocationUrl(
      ref: ref,
      bookId: bookId,
      paraId: paraId,
      lineId: lineId,
    );

    final trimmed = text?.trim() ?? '';
    await Clipboard.setData(
      ClipboardData(text: trimmed.isEmpty ? url : '$trimmed\n\n$url'),
    );
  }

  /// The app-link URL for a position in [bookId], with the nearest heading's
  /// website slug so the link opens the same passage on the website when the
  /// app is not installed.
  static Future<String> buildLocationUrl({
    required WidgetRef ref,
    required String bookId,
    required int? paraId,
    int? lineId,
  }) async {
    final settings = ref.read(settingsProvider);
    final primary = settings.primaryTranslationLang.trim();
    final lang = primary.isNotEmpty ? primary : 'en';

    // Build the heading slug from the nearest section heading.
    String slug = '';
    if (paraId != null) {
      try {
        final db = await ref.read(epitakaDbProvider.future);
        final headingInfo = await db.getHeadingAtPara(bookId, paraId);
        final title = headingInfo?.title?.trim() ?? '';
        if (title.isNotEmpty && headingInfo?.paraId != null) {
          slug = headingSlug(title, headingInfo!.paraId!);
        }
      } catch (e) {
        developer.log(
          '[COPY_LINK] Heading query failed: $e',
          name: 'epitaka.copy',
        );
      }
    }

    return buildShareUrl(
      lang: lang,
      bookId: bookId,
      slug: slug.isNotEmpty ? slug : null,
      paraId: paraId,
      lineId: lineId,
    );
  }

  /// The website's heading slug for [title], suffixed with the heading's
  /// [paraId]: lowercased, punctuation dropped, spaces turned into hyphens
  /// ("1. Yamakavaggo" → `1-yamakavaggo-4`).
  ///
  /// The website builds its section URLs this way, so keeping punctuation
  /// (the old `1.-yamakavaggo-4`) made the copied link 404 there.
  static String headingSlug(String title, int paraId) {
    final buf = StringBuffer();
    for (final rune in title.toLowerCase().runes) {
      final char = String.fromCharCode(rune);
      if (_isSlugChar(char)) {
        buf.write(char);
      } else if (char.trim().isEmpty && buf.isNotEmpty) {
        buf.write(' ');
      }
    }
    final base = buf.toString().trim().replaceAll(RegExp(r'\s+'), '-');
    return base.isEmpty ? '$paraId' : '$base-$paraId';
  }

  /// Whether [c] is a letter, combining mark or digit that can stay in a
  /// heading slug. Pāli diacritics (ā, ṭ, ṃ, ṅ, …) are letters and survive.
  static bool _isSlugChar(String c) =>
      RegExp(r'[\p{L}\p{M}\p{N}]', unicode: true).hasMatch(c);

  // ── Public helpers ───────────────────────────────────────────────

  /// Build a shareable app-link URL for a book position:
  ///   https://epitaka.org/app/{lang}/{bookId}/{heading-slug}#{paraId}-{lineId}
  ///
  /// The heading slug and paragraph/line are optional. Tapping the URL opens
  /// the app (universal link); the website rewrites `/app` → `/{lang}/book`
  /// keeping the remainder identical (see lib/features/deep_links/DEEP_LINKS.md).
  static String buildShareUrl({
    required String lang,
    required String bookId,
    String? slug,
    int? paraId,
    int? lineId,
  }) {
    final baseUri =
        'https://epitaka.org/app/${Uri.encodeComponent(lang)}'
        '/${Uri.encodeComponent(bookId)}';
    final path = (slug != null && slug.isNotEmpty)
        ? '$baseUri/${Uri.encodeComponent(slug)}'
        : baseUri;
    final fragment = paraId != null
        ? '#$paraId${lineId != null ? '-$lineId' : ''}'
        : '';
    return '$path$fragment';
  }

  /// Strip HTML tags from a string.
  ///
  /// `<br>` variants become a newline, as the reader paints them, so a line
  /// with a hard break keeps it in the copied text.
  static String stripTags(String html) {
    return html
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]*>'), '');
  }

  // ── Private helpers ──────────────────────────────────────────────
}
