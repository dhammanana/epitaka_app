// lib/features/reader/providers/reader_tts_controller.dart
//
// TTS → reader coordination, extracted from _ReaderScreenState so the screen
// only wires UI and delegates. This controller owns:
//
//   * building the TTS line list and starting/stopping reading,
//   * the TTS floating controls dialog + system-voices cache,
//   * "follow TTS" (re-enable auto-scroll + jump to the spoken line),
//   * reacting to [ttsReadingProvider] changes (force line-by-line display
//     mode while playing, save reading history, auto-scroll to the spoken
//     line via fine-scroll/jump),
//   * disabling auto-scroll when the user manually scrolls the spoken
//     paragraph out of the visible range.
//
// It holds no Flutter widget state of its own. Scrolling is delegated back
// to the screen through injected callbacks so the exact jump/fine-scroll
// machinery (ItemScrollController lifecycle, jump tokens, app-bar
// suppression) stays in one place.

import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../core/database/app_database.dart' show TtsReplacement;
import '../../../core/providers/settings_provider.dart';
import '../../../core/utils/pali_script_converter.dart';
import '../../settings/providers/tts_replacements_provider.dart';
import '../providers/reader_provider.dart';
import '../providers/reader_tabs_provider.dart';
import '../providers/reader_tts_sync_provider.dart';
import '../providers/tts_reading_provider.dart';
import '../utils/reader_position_utils.dart' as position_utils;
import '../widgets/reader_tts_controls_dialog.dart';
import '../widgets/reader_tts_widgets.dart' show stripHtmlForTts;
import 'display_mode_override.dart';

/// Coordinates TTS playback with the reader UI.
class ReaderTtsController {
  ReaderTtsController({
    required this.ref,
    required this.isMounted,
    required this.isAppResumed,
    required this.positionsFor,
    required this.jumpToParagraph,
    required this.fineScrollToLine,
    required this.nextJumpToken,
    required this.saveHistory,
    required this.requestRebuild,
  });

  /// Riverpod reference for provider reads/writes.
  final WidgetRef ref;

  /// Whether the owning screen is still mounted (guards async callbacks).
  final bool Function() isMounted;

  /// Whether the app lifecycle state is `resumed` (TTS UI only follows
  /// while the app is foregrounded).
  final bool Function() isAppResumed;

  /// Returns the item positions of the reader list for [bookId], or null
  /// when the tab has no mounted list yet.
  final Iterable<ItemPosition>? Function(String bookId) positionsFor;

  /// Scroll the reader to [paraId] (see the screen's `_jumpToParagraph`).
  final Future<void> Function(
    String bookId,
    int paraId, {
    bool animate,
    double alignment,
    int? lineId,
  }) jumpToParagraph;

  /// Fine-scroll to a specific line inside the current paragraph (see the
  /// screen's `_fineScrollToLine`).
  final void Function(String bookId, int lineId, {required int jumpToken})
  fineScrollToLine;

  /// Allocate a fresh jump token for [bookId] so stale fine-scrolls from a
  /// superseded jump can't clear newer jump flags.
  final int Function(String bookId) nextJumpToken;

  /// Persist the reading position (debounced by the caller).
  final void Function(
    String bookId,
    String? bookName, {
    int? explicitParaId,
    int? explicitLineId,
  }) saveHistory;

  /// Request a rebuild of the owning screen (guarded by [isMounted]).
  final VoidCallback requestRebuild;

  /// Build the TTS line list for [activeTab] starting at the first visible
  /// paragraph and start reading.
  ///
  /// What gets spoken follows [TtsSpeakMode]: the (first enabled)
  /// translation, the Pāli (converted to Sinhala script for accurate
  /// pronunciation), or both. Applies the user's TTS replacement rules to
  /// every spoken line — Pāli and translation alike.
  /// No-op when no translation language is enabled.
  Future<void> startListening(
    ReaderTabInfo activeTab,
    ReaderDataState readerState,
  ) async {
    final positions = positionsFor(activeTab.bookId);
    int startParaIndex = 0;

    // The paragraph covering the top band of the viewport (the same rule
    // the tab stores). Unlike the old `threshold: 0.0` call, a paragraph
    // whose top has scrolled past counts while it still covers the band, so
    // TTS restarts at that paragraph's first line rather than at the next
    // paragraph whose top is fully on screen.
    final currentParaId =
        position_utils.getReadingParaId(positions, readerState) ??
        activeTab.currentParaId ??
        activeTab.initialParaId;

    if (currentParaId != null) {
      final idx = readerState.paragraphs.indexWhere(
        (p) => p.paraId == currentParaId,
      );
      if (idx >= 0) {
        startParaIndex = idx;
      }
    } else if (positions != null && positions.isNotEmpty) {
      final visible =
          positions
              .where((p) => p.itemTrailingEdge > 0)
              .toList()
            ..sort(
              (a, b) => a.itemLeadingEdge.compareTo(b.itemLeadingEdge),
            );
      if (visible.isNotEmpty) {
        startParaIndex = visible.first.index.clamp(
          0,
          readerState.paragraphs.isEmpty
              ? 0
              : readerState.paragraphs.length - 1,
        );
      }
    }

    developer.log(
      '[TTS_START] startListening: startParaIndex=$startParaIndex '
      'resolvedParaId=$currentParaId '
      'fromPositions=${positions?.isNotEmpty ?? false} '
      'tabParaId=${activeTab.currentParaId}',
      name: 'epitaka.tts',
    );

    final settings = ref.read(settingsProvider);
    final mode = settings.ttsSpeakMode;
    final langs = settings.ttsTranslationLangs;
    // Listening needs something to speak: a translation language, or
    // Pāli-only mode (which needs no translation).
    if (langs.isEmpty && mode == TtsSpeakMode.translation) return;

    // Load TTS replacements
    final replaceAsyncState = ref.read(ttsReplacementsNotifierProvider);
    if (replaceAsyncState is AsyncLoading || replaceAsyncState is AsyncError) {
      await ref.read(ttsReplacementsNotifierProvider.notifier).load();
    }
    final activeReplacements = ref.read(activeTtsReplacementsProvider);

    final lines = buildTtsLines(
      readerState.paragraphs.sublist(startParaIndex),
      langs: langs,
      mode: mode,
      activeReplacements: activeReplacements,
    );

    if (lines.isNotEmpty) {
      // Cache the book name so the Android notification shows a
      // human-readable title instead of the raw bookId.
      TtsReadingNotifier.cacheBookName(
        activeTab.bookId,
        readerState.bookName ?? activeTab.bookId,
      );
      ref
          .read(ttsReadingProvider.notifier)
          .startReading(activeTab.bookId, lines);
    }
  }

  /// Build the TTS line items for [paragraphs] according to [mode].
  ///
  /// Pure and static so it can be unit-tested without providers.
  ///
  /// * [TtsSpeakMode.translation] — one item per line per language in
  ///   [langs].
  /// * [TtsSpeakMode.pali] — one item per line with the Pāli converted to
  ///   Sinhala script (language 'si').
  /// * [TtsSpeakMode.both] — Pāli item first (Sinhala), then one
  ///   translation item per language in [langs], mirroring the reader's
  ///   Pāli-above-translation layout.
  ///
  /// [langs] are the translation languages to speak, in display order
  /// (empty when Pāli-only listening with no enabled translation);
  /// [activeReplacements] are the user's TTS replacement rules, applied to
  /// every spoken line (both Pāli and translation text) before it is handed
  /// to the engine.
  static List<TtsLineItem> buildTtsLines(
    List<ParagraphData> paragraphs, {
    required List<String> langs,
    required TtsSpeakMode mode,
    required List<TtsReplacement> activeReplacements,
  }) {
    final lines = <TtsLineItem>[];
    final speakPali = mode != TtsSpeakMode.translation;
    final speakTranslation = mode != TtsSpeakMode.pali;

    for (final para in paragraphs) {
      for (final line in para.lines) {
        if (speakPali) {
          final pali = paliForTts(
            line.paliText ?? '',
            replacements: activeReplacements,
          );
          if (pali.sinhala.isNotEmpty) {
            lines.add(
              TtsLineItem(
                paraId: para.paraId,
                lineId: line.lineId,
                text: pali.sinhala,
                language: 'si',
                // Keep the Roman source so the engine can re-encode for a
                // fallback script when Sinhala isn't available (instead of
                // skipping the line).
                paliRoman: pali.roman,
              ),
            );
          }
        }
        if (speakTranslation) {
          // Every enabled translation is spoken, in the reader's display
          // order (one item each); languages missing on this line are
          // skipped.
          for (final lang in langs) {
            final text = applyTtsReplacements(
              stripHtmlForTts(line.translations[lang] ?? ''),
              activeReplacements,
            );
            if (text.trim().isEmpty) continue;
            lines.add(
              TtsLineItem(
                paraId: para.paraId,
                lineId: line.lineId,
                text: text,
                language: lang,
              ),
            );
          }
        }
      }
    }
    return lines;
  }

  /// Convert Pāli text (in whatever script the DB stores) to Sinhala for
  /// TTS. Roman Pāli with diacritics reads poorly on system TTS; Sinhala
  /// maps 1:1 to Pāli phonemes and reads naturally (the tradition's own
  /// script).
  static String paliToSinhalaForTts(String paliText) =>
      paliForTts(paliText).sinhala;

  /// Apply the user's TTS replacement rules to [text], in list order.
  ///
  /// Invalid regex patterns are skipped so one bad rule can never mute a
  /// line. Pure and static so it can be unit-tested without providers; used
  /// for every spoken line (Pāli and translation).
  static String applyTtsReplacements(
    String text,
    List<TtsReplacement> rules,
  ) {
    var out = text;
    for (final rule in rules) {
      try {
        if (rule.isRegex) {
          out = out.replaceAll(RegExp(rule.pattern), rule.replacement);
        } else {
          out = out.replaceAll(rule.pattern, rule.replacement);
        }
      } catch (_) {}
    }
    return out;
  }

  /// Strip + normalize Pāli text to a clean Roman source, then convert to
  /// Sinhala. Returns both so the engine can fall back to another script
  /// (Devanagari / ASCII Roman) from the Roman source when the active TTS
  /// engine has no Sinhala voice — otherwise those lines are silently
  /// skipped.
  ///
  /// [replacements] are applied to the stripped Pāli before conversion, so
  /// both the Sinhala text and the Roman fallback source are cleaned (e.g.
  /// the default `\[.*?\]` rule drops bracketed alternative readings).
  static ({String sinhala, String roman}) paliForTts(
    String paliText, {
    List<TtsReplacement> replacements = const <TtsReplacement>[],
  }) {
    final stripped = applyTtsReplacements(
      stripHtmlForTts(paliText),
      replacements,
    );
    if (stripped.trim().isEmpty) return (sinhala: '', roman: '');
    // Normalize any non-Roman script to Roman first (no-op for already
    // Roman text), then Roman → Sinhala.
    final roman = convertToRomanPali(stripped);
    return (
      sinhala: TextProcessor.convertFrom(roman, Script.roman),
      roman: roman,
    );
  }

  /// Stop TTS reading.
  void stopListening() {
    ref.read(ttsReadingProvider.notifier).stopReading();
  }

  /// Re-enable TTS auto-scroll and jump to the current TTS line.
  ///
  /// Must set the jump-in-progress flag so the scroll triggered by
  /// [jumpToParagraph] doesn't immediately re-disable auto-scroll in the
  /// position callback.
  void follow(String bookId) {
    ref.read(ttsSyncProvider(bookId).notifier).enableAutoScroll();
    ref.read(ttsSyncProvider(bookId).notifier).setJumpInProgress();
    final ttsState = ref.read(ttsReadingProvider);
    if (ttsState.currentParaId != null) {
      jumpToParagraph(
        bookId,
        ttsState.currentParaId!,
        lineId: ttsState.currentLineId,
      );
    }
  }

  /// Whether the paragraph currently being spoken is visible in [bookId]'s
  /// reader viewport.
  bool isTtsLineVisible(String bookId, int? ttsParaId) {
    return position_utils.isTtsLineVisible(
      positionsFor(bookId),
      ref.read(readerDataProvider(bookId)),
      ttsParaId,
    );
  }

  /// Show the TTS floating controls dialog.
  Future<void> showControls(BuildContext context, String bookId) {
    final ttsReadingState = ref.read(ttsReadingProvider);
    return showTtsControlsDialog(
      context,
      bookId: bookId,
      isTtsLineVisible: isTtsLineVisible(bookId, ttsReadingState.currentParaId),
      onFollowTts: () => follow(bookId),
      onSpeakModeChanged: (mode) => applySpeakMode(mode, bookId),
      onFirstTranslationOnlyChanged: (value) =>
          applyFirstTranslationOnly(value, bookId),
    );
  }

  /// Apply a new speak mode (Translation / Pāli / Both).
  ///
  /// If reading is active, the change takes effect immediately: the line
  /// list is rebuilt with the new mode from the paragraph currently being
  /// spoken and playback restarts there (so the user hears the change right
  /// away instead of having to stop and play again).
  Future<void> applySpeakMode(TtsSpeakMode mode, String bookId) async {
    ref.read(settingsProvider.notifier).setTtsSpeakMode(mode);
    await _restartFromCurrentParagraph(bookId);
  }

  /// Toggle reading only the first visible translation instead of all of
  /// them. Applies immediately during playback, like [applySpeakMode].
  Future<void> applyFirstTranslationOnly(bool value, String bookId) async {
    ref.read(settingsProvider.notifier).setTtsFirstTranslationOnly(value);
    await _restartFromCurrentParagraph(bookId);
  }

  /// Rebuild the line list from the paragraph currently being spoken and
  /// restart playback there, so a TTS option change is heard right away
  /// instead of after a stop → play cycle. No-op when TTS isn't active for
  /// [bookId].
  Future<void> _restartFromCurrentParagraph(String bookId) async {
    final ttsState = ref.read(ttsReadingProvider);
    if (!ttsState.isActive || ttsState.bookId != bookId) return;
    final activeTab = ref.read(readerTabsProvider).activeTab;
    if (activeTab == null) return;

    // Rebuild lines from the paragraph currently being spoken so the new
    // mode applies at (and after) the current position.
    final readerState = ref.read(readerDataProvider(bookId));
    final currentParaId = ttsState.currentParaId;
    if (currentParaId == null) return;
    final startIdx = readerState.paragraphs.indexWhere(
      (p) => p.paraId == currentParaId,
    );
    if (startIdx < 0) return;

    final settings = ref.read(settingsProvider);
    final langs = settings.ttsTranslationLangs;
    final mode = settings.ttsSpeakMode;
    if (langs.isEmpty && mode == TtsSpeakMode.translation) return;

    final replaceAsyncState = ref.read(ttsReplacementsNotifierProvider);
    if (replaceAsyncState is AsyncLoading ||
        replaceAsyncState is AsyncError) {
      await ref.read(ttsReplacementsNotifierProvider.notifier).load();
    }
    final activeReplacements = ref.read(activeTtsReplacementsProvider);

    final lines = buildTtsLines(
      readerState.paragraphs.sublist(startIdx),
      langs: langs,
      mode: mode,
      activeReplacements: activeReplacements,
    );
    if (lines.isNotEmpty) {
      ref
          .read(ttsReadingProvider.notifier)
          .startReading(bookId, lines);
    }
  }

  /// React to [ttsReadingProvider] changes.
  ///
  /// * Auto-switches the reader to line-by-line while TTS plays — the only
  ///   display mode that renders per-line widgets (and thus per-line
  ///   GlobalKeys for the fine-scroll), so the spoken line can be followed
  ///   precisely. Restores the previous mode when reading stops.
  /// * Saves reading history as the spoken line advances.
  /// * Auto-scrolls to the spoken line: same-paragraph line changes
  ///   fine-scroll directly (a full paragraph re-scroll would re-anchor the
  ///   paragraph and cause visible jumping); paragraph changes jump.
  void handleTtsStateChanged(TtsReadingState? prev, TtsReadingState next) {
    final wasActive = prev?.isActive ?? false;
    final isActive = next.isActive;
    // TTS forces line-by-line because it is the only display mode that
    // renders per-line widgets — and therefore the only one where the
    // per-line GlobalKeys used by the fine-scroll can be attached.
    if (isActive && !wasActive) {
      ref.read(displayModeOverrideProvider).add(DisplayModeReason.tts);
    } else if (!isActive && wasActive) {
      ref.read(displayModeOverrideProvider).remove(DisplayModeReason.tts);
    }

    final prevParaId = prev?.currentParaId;
    final nextParaId = next.currentParaId;
    final prevLineId = prev?.currentLineId;
    final nextLineId = next.currentLineId;
    final prevLang = prev?.currentLanguage;
    final nextLang = next.currentLanguage;
    if (!isMounted() || nextParaId == null) return;
    if (!isAppResumed()) return;
    final currentBookId = ref.read(readerTabsProvider).activeTab?.bookId;
    if (currentBookId == null || next.bookId != currentBookId) return;

    // Issue 4: Also handle intra-paragraph line changes
    final paraChanged = prevParaId != nextParaId;
    final lineChanged = prevLineId != nextLineId;
    // Another translation of the SAME line is being read now: the highlight
    // moves to that language's row, so follow it as well.
    final langChanged = prevLang != nextLang;
    if (!paraChanged && !lineChanged && !langChanged) return;

    // Save reading history
    final bookName = ref.read(readerDataProvider(currentBookId)).bookName;
    final ttsSync = ref.read(ttsSyncProvider(currentBookId));
    developer.log(
      '[TTS_UI] listener: prevParaId=$prevParaId nextParaId=$nextParaId '
      'prevLineId=$prevLineId nextLineId=$nextLineId '
      'prevLang=$prevLang nextLang=$nextLang '
      'ttsAutoScroll=${ttsSync.ttsAutoScroll}',
      name: 'epitaka.tts',
    );
    saveHistory(
      currentBookId,
      bookName,
      explicitParaId: nextParaId,
      explicitLineId: nextLineId,
    );

    if (!ttsSync.ttsAutoScroll) {
      developer.log(
        '[TTS_UI] auto-scroll off, skipping jump',
        name: 'epitaka.tts',
      );
      requestRebuild();
      return;
    }

    // Same-paragraph line change: the paragraph is already on screen, so a
    // full paragraph-level re-scroll would re-anchor it at a new alignment
    // (causing visible jumping / the "line not following" effect). Instead
    // fine-scroll directly to the new line via its GlobalKey.
    if (!paraChanged && nextLineId != null) {
      final ttsSyncNotifier = ref.read(ttsSyncProvider(currentBookId).notifier);
      ttsSyncNotifier.setJumpInProgress();
      ttsSyncNotifier.clearTargetLineKeys();
      ttsSyncNotifier.setTargetParaId(nextParaId);
      ttsSyncNotifier.setTargetLineKey(nextLineId, GlobalKey());
      requestRebuild();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!isMounted()) return;
        final jumpToken = nextJumpToken(currentBookId);
        fineScrollToLine(currentBookId, nextLineId, jumpToken: jumpToken);
      });
      return;
    }

    ref.read(ttsSyncProvider(currentBookId).notifier).setJumpInProgress();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!isMounted()) return;
      jumpToParagraph(
        currentBookId,
        nextParaId,
        animate: false,
        lineId: nextLineId,
      );
    });
  }

  /// Detect manual scroll: called from the position-tracking callback when
  /// the visible paragraph changes. If TTS is playing and this scroll was
  /// NOT a TTS-initiated jump, disable auto-scroll.
  ///
  /// [visible] must be the sorted list of visible item positions (the same
  /// list the caller uses to derive the topmost paragraph).
  ///
  /// The spoken paragraph is considered in range if it maps to ANY visible
  /// position — not just the top-most one, which can differ after a
  /// fine-scroll without the user having scrolled at all.
  void handleManualScroll(
    String bookId,
    List<ItemPosition> visible,
    List<ParagraphData> paragraphs,
  ) {
    final ttsSync = ref.read(ttsSyncProvider(bookId));
    if (ttsSync.ttsJumpInProgress) {
      return;
    }
    final ttsState = ref.read(ttsReadingProvider);
    if (!ttsState.isActive || ttsState.bookId != bookId) return;
    final ttsParaId = ttsState.currentParaId;
    if (ttsParaId == null) return;

    // O(visible) index lookup — no full-paragraph indexWhere scan on every
    // scroll event.
    final isTtsInVisibleRange = visible.any(
      (p) =>
          p.index >= 0 &&
          p.index < paragraphs.length &&
          paragraphs[p.index].paraId == ttsParaId,
    );
    if (!isTtsInVisibleRange) {
      developer.log(
        '[UI_POS] book=$bookId DISABLE auto-scroll: ttsPara=$ttsParaId '
        'visible=${visible.map((p) => p.index).toList()}',
        name: 'epitaka.reader.ui',
      );
      ref.read(ttsSyncProvider(bookId).notifier).disableAutoScroll();
    }
  }
}
