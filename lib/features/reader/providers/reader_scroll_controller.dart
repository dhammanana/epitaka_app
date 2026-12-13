// lib/features/reader/providers/reader_scroll_controller.dart
//
// All reader scroll machinery, extracted from _ReaderScreenState:
//
//   * per-book [ItemScrollController] / [ItemPositionsListener] /
//     [ScrollOffsetListener] lifecycle,
//   * position tracking ([onPositionsChanged]) — fractional scroll offset,
//     tab scroll-offset updates, history scheduling, TTS auto-scroll
//     detection, selection visible range,
//   * the collapsible app-bar pixel accumulator ([onScrollOffsetChanged]),
//   * unified jump-by-paraId + precise per-line fine-scroll
//     ([jumpToParagraph] / [fineScrollToLine]),
//   * reading-history persistence ([saveReadingHistory]).
//
// The screen owns the [ValueNotifier<bool> appBarCollapsed] (so only the
// app bar rebuilds) and passes it in; everything else the controller needs
// from the widget layer (mounted/setState/context-derived values, the TTS
// hook) is injected as callbacks, matching the [ReaderTtsController]
// pattern.

import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../core/providers/app_db_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../dictionary/providers/dictionary_sheet_open_provider.dart';
import '../providers/reader_provider.dart';
import '../providers/reader_selection_notifier.dart';
import '../providers/reader_tabs_provider.dart';
import '../providers/reader_tts_sync_provider.dart';
import '../utils/reader_position_utils.dart'
    show getReadingParaId, readingParaIndex;
import '../utils/reader_word_hit_test.dart' show ReaderLineMetadata;

/// Where a reader list stood, for a restore: the topmost visible paragraph's
/// [index], its leading [edge] and its height [topExtent], the last two as
/// fractions of the list's height. [topExtent] is null for a place decoded
/// from a tab's saved offset, which keeps no height.
typedef ReaderRestorePlace = ({int index, double edge, double? topExtent});

/// Owns the reader's scroll controllers, position tracking, jumping, and
/// reading-history persistence.
class ReaderScrollController {
  ReaderScrollController({
    required this.ref,
    required this.isMounted,
    required this.isPhone,
    required this.viewInsetsBottom,
    required this.appBarCollapsed,
    required this.onTtsManualScroll,
    this.onFirstVisiblePosition,
    this.contentRoot,
    this.onAnyPositions,
    this.clock = DateTime.now,
  });

  /// Riverpod reference for provider reads/writes.
  final WidgetRef ref;

  /// Whether the owning screen is still mounted (guards async callbacks).
  final bool Function() isMounted;

  /// Whether the device is a phone (only phones collapse the app bar).
  final bool Function() isPhone;

  /// Current `MediaQuery.viewInsets.bottom` (keyboard-triggered layout
  /// changes fire position callbacks that must be skipped).
  final double Function() viewInsetsBottom;

  /// App-bar collapse state, owned by the screen so a
  /// [ValueListenableBuilder] can rebuild only the app bar/toolbar.
  final ValueNotifier<bool> appBarCollapsed;

  /// TTS hook: called when the visible paragraph changes so the TTS
  /// controller can disable auto-scroll on manual scrolls.
  final void Function(
    String bookId,
    List<ItemPosition> visible,
    List<ParagraphData> paragraphs,
  )
  onTtsManualScroll;

  /// Called once per book when the reading paragraph ([getReadingParaId],
  /// the one covering the top band) first becomes a new paragraph (used by
  /// the screen for tab-switch timing + position logs).
  final void Function(String bookId, int readingIndex, int paraId)?
  onFirstVisiblePosition;

  /// The active tab's drawn reader content. Side-by-side line jumps measure
  /// the target paragraph's Pāḷi column inside it, because that column is
  /// shorter than the paragraph and no text-length estimate can tell by how
  /// much.
  final RenderBox? Function()? contentRoot;

  /// Called first on every position change of any book's list, before the
  /// guards below (the columns sync needs every column's moves).
  final void Function(String bookId)? onAnyPositions;

  /// The position throttle's clock. A test replaces it, because a frame
  /// dropped by the throttle depends on real time between two reports and
  /// cannot be produced on demand otherwise.
  final DateTime Function() clock;

  // One controller/listener pair per open book tab.
  final Map<String, ItemScrollController> _itemScrollControllers = {};
  final Map<String, ItemPositionsListener> _itemPositionsListeners = {};
  final Map<String, VoidCallback> _positionsListenerRefs = {};

  /// The bookId whose reader list was last served a controller by
  /// [scrollControllerFor]. When the next request is for a *different*
  /// bookId it's a tab switch, so a fresh [ItemScrollController] is handed
  /// to the incoming list. This avoids sharing one controller between the
  /// outgoing list (still animating out inside [AnimatedSwitcher]) and the
  /// incoming list, which trips scrollable_positioned_list's
  /// "_scrollableListState == null" assertion and stalls jumps.
  String? _lastControllerFetchBookId;

  // Track the last EXPLICIT jump request id consumed per book. The tabs
  // provider stamps every openTab-with-position call with a fresh
  // initialJumpId, so comparing ids (instead of the para value) lets a
  // repeat request for the paragraph the reader is already on still jump
  // and fine-scroll to the line.
  final Map<String, int?> _lastInitialJumpId = {};

  // Guards against overlapping jump attempts for the same (bookId, paraId)
  // request racing each other.
  final Map<String, int> _pendingJumpParaId = {};

  // Monotonic token per book so a stale fine-scroll from a superseded jump
  // can never clear jump flags while a newer jump is in progress.
  final Map<String, int> _jumpTokens = {};

  // Pixel-based scroll tracking (per book)
  final Map<String, ScrollOffsetListener> _scrollOffsetListeners = {};

  final Map<String, double> _scrollAccum = {};
  static const double _kScrollThreshold = 20.0; // px

  /// Maximum frames to wait for a fine-scroll target line widget to be
  /// laid out before giving up.
  static const int _kMaxLineScrollRetries = 15;

  /// Precise (fractional) scroll offset per book, updated on every position
  /// callback. Used by tab restoration to reproduce the exact position,
  /// including any within-paragraph scroll. Kept out of the provider so it
  /// doesn't trigger a reader rebuild on every scroll frame.
  ///
  /// A list is not always as tall when a tab comes back as when its place was
  /// saved (the tab strip appears, the window is resized), so a restore needs
  /// the extent to put the paragraph back as far in pixels.
  ///
  /// The index is kept apart from the edge. Read deep inside a paragraph
  /// taller than the list, the edge is below -1, and index plus edge then
  /// decodes to the paragraph before it.
  final Map<String, ReaderRestorePlace> _preciseScrollOffset = {};

  /// Number of controlled scroll operations currently in progress. A counter
  /// is used because a search jump can start before a tab-restore callback
  /// finishes; a boolean would clear too early and leave the app bar stuck.
  int _controlledScrolls = 0;

  /// Whether an initial paragraph jump is in progress (from opening a
  /// book via history, search result, etc.).
  bool isInitialJumpPending = false;

  void beginControlledScroll() {
    _controlledScrolls++;
    suppressAppBarScroll = true;
    isInitialJumpPending = true;
  }

  void endControlledScroll() {
    if (_controlledScrolls > 0) _controlledScrolls--;
    if (_controlledScrolls == 0) {
      suppressAppBarScroll = false;
      isInitialJumpPending = false;
    }
  }

  /// Suppresses app bar collapse/expand during programmatic scrolls
  /// (TTS jumps, TOC jumps, search result jumps, tab restore, etc.).
  /// Set to true before any controlled scroll, cleared when the scroll
  /// animation is expected to be complete. This prevents programmatic
  /// jumps from accidentally hiding or showing the app bar — only real
  /// human finger scrolling should trigger the collapse/expand.
  bool suppressAppBarScroll = false;

  /// Tracks which bookId we already restored position for (prevents
  /// re-snapping on rebuild).
  String? lastRestoredBookId;

  /// Last saved paraId per book (to avoid duplicate saves).
  final Map<String, int> _lastSavedParaIdPerBook = {};

  /// Debounce timer for scroll-based history saves.
  /// One per book: columns save their places too, and a shared timer let
  /// each column's save cancel the active book's.
  final Map<String, Timer> _saveHistoryTimers = {};

  /// Throttle: only update scroll state once per distinct paraId per book.
  final Map<String, int> _lastScrollParaId = {};

  /// Last known viewInsets.bottom — used to detect keyboard-triggered
  /// layout changes (which fire [onPositionsChanged] but are not real
  /// user scrolls). When the keyboard shows/hides while a modal bottom
  /// sheet is open, the viewport shrinks/grows and the scrollable list
  /// reports new positions — we skip those to avoid unwanted scroll saves
  /// and TTS-auto-scroll disabling.
  double _lastViewInsets = 0;

  /// Throttle per book: skip [onPositionsChanged] heavy work if called too
  /// frequently. Per book because columns scroll together.
  final Map<String, DateTime> _lastPositionThrottle = {};
  static const Duration _kPositionThrottleDuration = Duration(milliseconds: 50);

  /// Trailing pass per book: when the throttle drops a report, one timer
  /// runs an unthrottled pass over the positions the list holds when it
  /// fires. The resting position after an animated jump or a fling follows
  /// the frame before it by about 16 ms, so without it the last report of
  /// the burst was always dropped and the tab kept a mid-scroll paragraph.
  final Map<String, Timer> _trailingPositionTimers = {};

  /// The item positions of the reader list for [bookId], or null when the
  /// tab has no mounted list yet (no listener is created by this getter).
  Iterable<ItemPosition>? positionsFor(String bookId) =>
      _itemPositionsListeners[bookId]?.itemPositions.value;

  /// Raw [ItemScrollController] for [bookId] if one was handed out (used by
  /// the drag thumb; does NOT apply the fresh-controller tab-switch logic).
  ItemScrollController? itemScrollControllerFor(String bookId) =>
      _itemScrollControllers[bookId];

  /// Raw [ItemPositionsListener] for [bookId] if one was created (used by
  /// the drag thumb).
  ItemPositionsListener? itemPositionsListenerFor(String bookId) =>
      _itemPositionsListeners[bookId];

  /// The last explicit jump request id consumed for [bookId].
  int? lastInitialJumpId(String bookId) => _lastInitialJumpId[bookId];

  /// Record the explicit jump request id consumed for [bookId].
  void setLastInitialJumpId(String bookId, int? id) {
    _lastInitialJumpId[bookId] = id;
  }

  /// The place to restore [bookId] to: this session's precise record, else
  /// [savedOffset], a tab's saved index plus edge. That one is decoded with
  /// `ceil`, which is right for an edge in (-1, 0]; `floor` would give the
  /// edge plus 1, about a list height off. Read once, as a whole, because a
  /// position callback can replace the record between two separate reads.
  ReaderRestorePlace? restorePlaceFor(String bookId, double? savedOffset) {
    final precise = _preciseScrollOffset[bookId];
    if (precise != null) return precise;
    if (savedOffset == null) return null;
    final index = savedOffset.ceil();
    return (index: index, edge: savedOffset - index, topExtent: null);
  }

  /// Hand [bookId]'s reader list its [ItemScrollController].
  ///
  /// A request for the same bookId as the last fetch means the list element
  /// is being reused (same tab, e.g. a settings/scroll rebuild): keep the
  /// controller that is still attached to it. Creating a new one here would
  /// detach the live list and break jumps. A different bookId (tab switch)
  /// or first time hands the incoming list a fresh controller — the
  /// outgoing list keeps the controller it captured at its own build and
  /// detaches on its own dispose, so the two never share one controller.
  ItemScrollController scrollControllerFor(String bookId) {
    final existing = _itemScrollControllers[bookId];
    if (existing != null && _lastControllerFetchBookId == bookId) {
      return existing;
    }
    final fresh = ItemScrollController();
    _itemScrollControllers[bookId] = fresh;
    _lastControllerFetchBookId = bookId;
    return fresh;
  }

  /// A new [ItemScrollController] for a column list that is mounting now.
  ///
  /// Columns build several books in one frame, so the "same book as the
  /// last fetch" rule of [scrollControllerFor] would swap their controllers
  /// on every rebuild. A column takes one controller when it mounts and
  /// keeps it. The next [scrollControllerFor] call then hands out a fresh
  /// one, because the column's list may still hold this one while the
  /// single-tab list mounts.
  ItemScrollController freshScrollControllerFor(String bookId) {
    final fresh = ItemScrollController();
    _itemScrollControllers[bookId] = fresh;
    _lastControllerFetchBookId = null;
    return fresh;
  }

  ItemPositionsListener positionsListenerFor(String bookId) {
    return _itemPositionsListeners.putIfAbsent(bookId, () {
      final listener = ItemPositionsListener.create();
      void onPositionsChanged() => this.onPositionsChanged(bookId);
      _positionsListenerRefs[bookId] = onPositionsChanged;
      listener.itemPositions.addListener(onPositionsChanged);
      return listener;
    });
  }

  ScrollOffsetListener scrollOffsetListenerFor(String bookId) {
    // NOTE: no stream subscription here on purpose. Scroll deltas are
    // observed via a NotificationListener around the list (see
    // ReaderContentList.onScrollDelta): after any long programmatic jump the
    // package swaps its internal primary/secondary lists, orphaning the
    // listener attached in initState, so its stream goes permanently silent.
    // The listener object is still passed to the package list because the
    // widget API requires it.
    return _scrollOffsetListeners.putIfAbsent(
      bookId,
      ScrollOffsetListener.create,
    );
  }

  // ── Scroll offset tracking (collapsible app bar) ───────────────────
  //
  // Pixel-accurate scroll direction tracking. Accumulates movement in one
  // direction; flips/resets the accumulator if direction reverses. Once the
  // accumulator crosses _kScrollThreshold px, flips the appbar state once
  // and resets.
  //
  // Fix (Issue 2): Don't collapse the appbar when at the top of the
  // document (topIndex == 0). Check the positions listener before
  // collapsing to avoid flicker.
  void onScrollOffsetChanged(String bookId, double delta) {
    if (!isMounted() || delta == 0) return;
    if (ref.read(readerTabsProvider).activeTab?.bookId != bookId) return;
    if (!isPhone()) return;

    // Auto-hide disabled → keep the app bar + bottom toolbar visible.
    if (!ref.read(settingsProvider).autoHideToolbar) {
      if (appBarCollapsed.value) appBarCollapsed.value = false;
      _scrollAccum[bookId] = 0;
      return;
    }

    // Suppress app bar collapse/expand for ALL programmatic scrolls,
    // not just the initial position restoration. This prevents TTS
    // auto-scroll, TOC jumps, search-result jumps, and Follow-TTS
    // button taps from accidentally hiding/showing the app bar.
    // Only real human finger scrolling should trigger this.
    if (isInitialJumpPending || suppressAppBarScroll) return;

    // Issue 2: Check if at top of document before collapsing
    final positions = _itemPositionsListeners[bookId]?.itemPositions.value;
    if (positions != null && positions.isNotEmpty) {
      final topIndex = _topVisibleIndex(positions);
      if (topIndex == 0) {
        // At the very top — never collapse
        if (appBarCollapsed.value) appBarCollapsed.value = false;
        _scrollAccum[bookId] = 0;
        return;
      }
    }

    final acc = _scrollAccum[bookId] ?? 0;
    final sameDirection = acc == 0 || (delta > 0) == (acc > 0);
    final newAcc = sameDirection ? acc + delta : delta;

    if (newAcc > _kScrollThreshold) {
      _scrollAccum[bookId] = 0;
      if (!appBarCollapsed.value) appBarCollapsed.value = true;
    } else if (newAcc < -_kScrollThreshold) {
      _scrollAccum[bookId] = 0;
      if (appBarCollapsed.value) appBarCollapsed.value = false;
    } else {
      _scrollAccum[bookId] = newAcc;
    }
  }

  int _topVisibleIndex(Iterable<ItemPosition> positions) {
    var topIndex = -1;
    var topLeading = double.infinity;
    for (final position in positions) {
      if (position.itemTrailingEdge <= 0) continue;
      if (position.itemLeadingEdge < topLeading) {
        topLeading = position.itemLeadingEdge;
        topIndex = position.index;
      }
    }
    return topIndex;
  }

  // ── Position tracking, silverbar, pagination ─────────────────────────
  //
  // Driven by ItemPositionsListener, which reports the *actual* visible
  // item indices from the layout.
  void onPositionsChanged(String bookId) {
    onAnyPositions?.call(bookId);
    // ── Sheet-open guard: skip provider writes when a modal bottom sheet
    // is open. The dictionary and book-link sheets increment
    // dictionarySheetOpenProvider while open.
    final dictSheetOpen = ref.read(dictionarySheetOpenProvider);
    if (dictSheetOpen > 0) {
      return;
    }

    // ── ViewInsets guard: keyboard show/hide changes the viewport size,
    // which can trigger position callbacks that look like user scrolls.
    // Track the last known value and skip when it changes.
    final insetsBottom = viewInsetsBottom();
    if (insetsBottom != _lastViewInsets) {
      _lastViewInsets = insetsBottom;
      // Also force-expand app bar when keyboard dismisses (sheet closed)
      if (insetsBottom == 0 && appBarCollapsed.value) {
        appBarCollapsed.value = false;
        _scrollAccum[bookId] = 0;
      }
      return;
    }

    // Throttle: skip heavy work if called too frequently (e.g. every scroll frame)
    final now = clock();
    final lastThrottle = _lastPositionThrottle[bookId];
    final shouldThrottle =
        lastThrottle != null &&
        now.difference(lastThrottle) < _kPositionThrottleDuration;

    // Only process positions for the active tab, and for the other columns
    // so their place is saved too. The selection range and the app bar
    // belong to the active tab alone.
    final tabs = ref.read(readerTabsProvider);
    final isActive = tabs.activeTab?.bookId == bookId;
    if (!isActive && !tabs.columns.contains(bookId)) return;

    final listener = _itemPositionsListeners[bookId];
    final positions = listener?.itemPositions.value;
    if (positions == null || positions.isEmpty) return;

    // The item with the smallest (most negative/zero) leading edge that's
    // still at least partially visible (trailingEdge > 0) is the topmost
    // visible item.
    final topIndex = _topVisibleIndex(positions);
    if (topIndex < 0) return;
    final visible = positions.where((p) => p.itemTrailingEdge > 0).toList();
    if (visible.isEmpty) return;
    // ItemPositionsListener normally has only a handful of entries; keep
    // this allocation limited to the position-tracking path, not every
    // pixel-offset callback.
    visible.sort((a, b) => a.itemLeadingEdge.compareTo(b.itemLeadingEdge));
    // Fractional scroll offset: the topmost item's index plus its leading
    // edge (negative when scrolled *down* within the item). This captures
    // the within-paragraph offset so restoration can be exact instead of
    // always snapping the paragraph to the top of the viewport.
    final top = visible.first;
    final scrollOffset = topIndex + top.itemLeadingEdge;

    // Always track precise offset (local map, no rebuild cost)
    _preciseScrollOffset[bookId] = (
      index: topIndex,
      edge: top.itemLeadingEdge,
      topExtent: top.itemTrailingEdge - top.itemLeadingEdge,
    );

    // When throttled, skip all provider writes but keep _preciseScrollOffset
    if (shouldThrottle && _lastScrollParaId[bookId] != null) {
      _scheduleTrailingPass(bookId);
      if (!isActive) return;
      // Still update visible range for selection auto-scroll
      if (visible.isNotEmpty) {
        ref
            .read(readerSelectionProvider.notifier)
            .updateVisibleRange(visible.first.index, visible.last.index);
      }
      if (topIndex == 0 && appBarCollapsed.value) {
        appBarCollapsed.value = false;
        _scrollAccum[bookId] = 0;
      }
      return;
    }
    _lastPositionThrottle[bookId] = now;

    final tabsState = ref.read(readerTabsProvider);
    final tabIndex = tabsState.tabs.indexWhere((t) => t.bookId == bookId);
    if (tabIndex >= 0) {
      final readerState = ref.read(readerDataProvider(bookId));
      // The paragraph being read (the one covering the top band), not the
      // topmost visible one: after a jump the paragraph above the target
      // peeks in at the very top, and storing that made Contents and
      // Outline mark the row before the one tapped.
      final readingIndex = readingParaIndex(positions, readerState) ?? -1;
      if (readingIndex >= 0 && readingIndex < readerState.paragraphs.length) {
        final para = readerState.paragraphs[readingIndex];
        final visibleParaId = para.paraId;
        final visibleLineId = para.lines.isNotEmpty
            ? para.lines.first.lineId
            : null;

        if (_lastScrollParaId[bookId] != visibleParaId) {
          onFirstVisiblePosition?.call(bookId, readingIndex, visibleParaId);
          _lastScrollParaId[bookId] = visibleParaId;

          ref
              .read(readerTabsProvider.notifier)
              .updateScrollOffset(
                tabIndex,
                scrollOffset,
                paraId: visibleParaId,
                lineId: visibleLineId,
              );

          _scheduleSaveHistory(bookId, readerState.bookName, visibleParaId);

          // Detect manual scroll: if TTS is playing and this scroll was NOT
          // a TTS-initiated jump, disable auto-scroll. (Delegated to the TTS
          // controller via the injected hook.)
          onTtsManualScroll(bookId, visible, readerState.paragraphs);
        }
      }
    }

    if (!isActive) return;

    // Track visible range for copy operations
    if (visible.isNotEmpty) {
      ref
          .read(readerSelectionProvider.notifier)
          .updateVisibleRange(visible.first.index, visible.last.index);
    }

    // Always force-expand at the very top of the document.
    if (topIndex == 0 && appBarCollapsed.value) {
      appBarCollapsed.value = false;
      _scrollAccum[bookId] = 0;
    }
  }

  // ── Unified precise jump-by-paraId (and optional lineId) ─────────────
  //
  // Issue 4 fix: When a lineId is provided, create a GlobalKey for that
  // line, pass it to ReadingParagraph via lineKeys, and after the
  // paragraph becomes visible, use Scrollable.ensureVisible() to
  // precisely scroll the specific line into view (instead of guessing
  // alignment from line index ratio).
  Future<void> jumpToParagraph(
    String bookId,
    int paraId, {
    bool animate = true,
    double alignment = 0.0,
    int? lineId,
    int retryCount = 0,
    ReaderRestorePlace? restoreAt,
  }) async {
    // Suppress app bar during this programmatic scroll
    beginControlledScroll();

    _pendingJumpParaId[bookId] = paraId;
    final int jumpToken = (_jumpTokens[bookId] ?? 0) + 1;
    _jumpTokens[bookId] = jumpToken;

    var state = ref.read(readerDataProvider(bookId));
    var index = state.paragraphs.indexWhere((p) => p.paraId == paraId);

    if (index < 0) {
      if (!state.isLoaded) {
        try {
          await ref.read(readerDataProvider(bookId).notifier).waitUntilLoaded();
        } catch (_) {
          // Load was cancelled or the provider disposed before it finished —
          // bail out cleanly instead of leaving the jump flags pending
          // forever (which silently kills every later jump for this book).
          developer.log(
            '[JUMP] book=$bookId paraId=$paraId waitUntilLoaded failed — aborting jump',
            name: 'epitaka.reader',
          );
          _pendingJumpParaId.remove(bookId);
          endControlledScroll();
          return;
        }
        if (!isMounted()) {
          // Screen went away while waiting for the book to load. This jump
          // is dead, but it still holds a controlled-scroll count — release
          // it so the app bar / bottom toolbar can never get wedged hidden
          // (endControlledScroll is mount-safe).
          _pendingJumpParaId.remove(bookId);
          endControlledScroll();
          return;
        }
        if (_pendingJumpParaId[bookId] != paraId) {
          // Superseded by a newer jump while waiting for the book to load
          // (rapid TOC/search taps, tab switch mid-load). This jump is dead,
          // but it still holds a controlled-scroll count — release it for
          // the same reason. The pending marker belongs to the newer jump,
          // so leave it alone.
          endControlledScroll();
          return;
        }

        state = ref.read(readerDataProvider(bookId));
        index = state.paragraphs.indexWhere((p) => p.paraId == paraId);
      }
      if (index < 0) {
        developer.log(
          '[JUMP] book=$bookId paraId=$paraId not found (total=${state.paragraphs.length})',
          name: 'epitaka.reader',
        );
        _pendingJumpParaId.remove(bookId);
        endControlledScroll();
        return;
      }
    }

    // A tab's saved offset is the TOP visible paragraph's index plus its
    // leading edge, while its paragraph id is the one being read, which
    // can sit below the top one. Pairing that id with the offset's edge
    // shifted the restore by the top paragraph's height, so a restore
    // takes both index and edge from the saved place. It is clamped here,
    // after the load wait, because at start-up the restore is scheduled
    // before the book's paragraphs may have loaded.
    if (restoreAt != null && state.paragraphs.isNotEmpty) {
      index = restoreAt.index.clamp(0, state.paragraphs.length - 1);
      alignment = restoreAt.edge;
    }

    final controller = _itemScrollControllers[bookId];
    if (controller == null || !controller.isAttached) {
      // Bounded retry: if the controller never attaches (e.g. the list is
      // still mounting), give up after a short grace period instead of
      // spinning every frame for seconds. The list will attach on its own
      // initState, and any later jump will succeed.
      const maxRetries = 30; // ~0.5s at 60fps
      if (retryCount >= maxRetries) {
        developer.log(
          '[JUMP] book=$bookId paraId=$paraId controller still not attached '
          'after $maxRetries retries — giving up',
          name: 'epitaka.reader.ui',
        );
        _pendingJumpParaId.remove(bookId);
        endControlledScroll();
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // Always balance the begin() above, even when unmounted: the screen
        // may be gone but this controller's flags must not leak — a leaked
        // hold wedges the app bar collapsed and the bottom toolbar
        // off-screen. endControlledScroll is mount-safe.
        // A closed tab's book has been released (readerDataProvider); a retry
        // would read it back in and keep it loaded with no tab showing it.
        if (!isMounted() || !_isInTab(bookId)) {
          endControlledScroll();
          return;
        }
        jumpToParagraph(
          bookId,
          paraId,
          animate: animate,
          alignment: alignment,
          lineId: lineId,
          retryCount: retryCount + 1,
          restoreAt: restoreAt,
        ).then((_) => endControlledScroll());
      });
      return;
    }

    // Resolve the target line. AI-generated citations can reference a line
    // that doesn't exist in this paragraph (search chunks span multiple
    // paragraphs) or a hallucinated number — this used to fall back to
    // alignment 0.0 and land the jump at the paragraph start. Snap to the
    // nearest real line so the fine-scroll still lands on actual text.
    final effectiveLineId = lineId != null && index >= 0
        ? _nearestLineId(state.paragraphs[index], lineId)
        : lineId;

    // NOTE: we deliberately do NOT register a per-line GlobalKey here (the
    // old approach). scrollable_positioned_list builds a second overlay list
    // during long-distance scrollTo transitions and both lists run the same
    // itemBuilder, so a GlobalKey inside the target paragraph gets mounted
    // in TWO live widgets at once → "Multiple widgets used the same
    // GlobalKey" → the jump crashes and silently lands at the paragraph
    // start. The fine-scroll below uses paragraph-geometry instead, which
    // never touches GlobalKeys and cannot conflict.

    // ── Paragraph-level scroll ────────────────────────────────────
    // When a lineId is provided, compute alignment from the line's
    // position within the paragraph so the target line appears at or
    // near the center of the viewport — not just the paragraph start.
    final useAlignment = () {
      if (effectiveLineId != null &&
          index >= 0 &&
          index < state.paragraphs.length) {
        final para = state.paragraphs[index];
        final lineIndex = para.lines.indexWhere(
          (l) => l.lineId == effectiveLineId,
        );
        // One-line paragraphs too: the fine-scroll skips them, and at the
        // caller's 0.0 they sit flush with the top, under the find bar.
        if (lineIndex >= 0) {
          final lineFraction = _estimateLineFraction(para, lineIndex);
          return (0.1 - lineFraction).clamp(0.0, 0.1);
        }
      }
      return alignment;
    }();
    // A throw or hang in the scroll below must never wedge the app-bar
    // suppress flags: if the list is disposed mid-scroll (tab switch on
    // Android) the package's scroll future can throw
    // (_scrollableListState!) or never complete, which used to hold
    // suppressAppBarScroll/isInitialJumpPending forever — leaving the app
    // bar collapsed and the bottom toolbar stuck below the screen.
    try {
      if (animate) {
        await controller
            .scrollTo(
              index: index,
              alignment: useAlignment,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOut,
            )
            .timeout(const Duration(seconds: 5));
      } else {
        controller.jumpTo(index: index, alignment: useAlignment);
        final savedExtent = restoreAt?.topExtent;
        if (savedExtent != null) {
          await _settleRestoredEdge(
            bookId,
            index,
            useAlignment,
            savedExtent,
            jumpToken,
          );
          if (!isMounted()) {
            // The screen went away during the wait: release this jump's hold
            // before any provider read, exactly as the load wait does above.
            _pendingJumpParaId.remove(bookId);
            endControlledScroll();
            return;
          }
        }
      }
    } catch (e) {
      developer.log(
        '[JUMP] book=$bookId paraId=$paraId paragraph scroll failed ($e) — '
        'releasing jump flags',
        name: 'epitaka.reader.ui',
      );
      _pendingJumpParaId.remove(bookId);
      endControlledScroll();
      return;
    }

    // Clear initialParaId / initialLineId
    final tabsNotifier = ref.read(readerTabsProvider.notifier);
    final tabsState = ref.read(readerTabsProvider);
    final tabIndex = tabsState.tabs.indexWhere((t) => t.bookId == bookId);
    if (tabIndex >= 0) {
      tabsNotifier.clearInitialParaId(tabIndex);
    }
    _pendingJumpParaId.remove(bookId);

    // ── Precise line fine-scroll ──────────────────────────────────
    // The paragraph scroll above only positions the whole paragraph.
    // ScrollablePositionedList addresses whole items (paragraphs), not
    // individual lines, so citations previously landed at the paragraph
    // start. Estimate the line's position from the paragraph's rendered
    // span and re-scroll the paragraph so the line sits at ~30% of the
    // viewport. Geometry-based (no GlobalKeys) so it works in every
    // display mode and can never hit the dual-list GlobalKey collision
    // that used to crash line jumps mid-scroll. Jump flags stay
    // suppressed until this fine-scroll finishes.
    if (effectiveLineId != null) {
      _fineScrollByGeometry(
        bookId,
        index,
        effectiveLineId,
        jumpToken: jumpToken,
      );
    } else if (isMounted()) {
      // Programmatic scroll done — clear flags.
      // Use addPostFrameCallback so any in-flight scroll offset
      // notifications from this jump's paragraph scroll are still
      // suppressed.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (isMounted()) {
          endControlledScroll();
        } else {
          // Screen went away before the frame ran: still release this
          // jump's hold (mount-safe) so the flags can never leak.
          endControlledScroll();
        }
      });
    } else {
      // Screen already gone: still release this jump's hold (mount-safe).
      endControlledScroll();
    }
  }

  /// Keeps paragraph [index] at its saved distance from the top of the list
  /// once a restore jump has placed it at [alignment].
  ///
  /// The saved leading edge is a fraction of the list's height when it was
  /// recorded, so [alignment] is the same number of pixels only while the list
  /// keeps that height. The tab strip appearing for a second tab, or a window
  /// resize, makes it another height, and the paragraph comes back shifted.
  /// Its height is the same in both, so its extent now against [savedExtent],
  /// its extent then, is the ratio of the two list heights.
  Future<void> _settleRestoredEdge(
    String bookId,
    int index,
    double alignment,
    double savedExtent,
    int jumpToken,
  ) async {
    // Bounded like the line fine-scroll: the paragraph is laid out a frame
    // after the jump, and a list that never shows it must not hold the jump.
    for (var frame = 0; frame < _kMaxLineScrollRetries; frame++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!isMounted() || _jumpTokens[bookId] != jumpToken) return;
      final positions = _itemPositionsListeners[bookId]?.itemPositions.value;
      ItemPosition? pos;
      if (positions != null) {
        for (final p in positions) {
          if (p.index == index) {
            pos = p;
            break;
          }
        }
      }
      if (pos == null) continue;
      final extent = pos.itemTrailingEdge - pos.itemLeadingEdge;
      if (extent <= 0 || (extent - savedExtent).abs() < 1e-9) return;
      final controller = _itemScrollControllers[bookId];
      if (controller == null || !controller.isAttached) return;
      controller.jumpTo(
        index: index,
        alignment: alignment * extent / savedExtent,
      );
      return;
    }
  }

  /// Allocate a fresh jump token for [bookId] so a stale fine-scroll from a
  /// superseded jump can never clear a newer jump's flags.
  int nextJumpToken(String bookId) {
    final token = (_jumpTokens[bookId] ?? 0) + 1;
    _jumpTokens[bookId] = token;
    return token;
  }

  /// Snap an AI-cited [lineId] to the nearest real line of [para].
  ///
  /// Citation line numbers come from the model and may reference a line
  /// outside this paragraph (search chunks span multiple paragraphs) or a
  /// hallucinated number. Falling back to the raw id previously made the
  /// alignment computation fail and land the jump at the paragraph start.
  int _nearestLineId(ParagraphData para, int lineId) {
    if (para.lines.isEmpty) return lineId;
    if (para.lines.any((l) => l.lineId == lineId)) return lineId;
    var best = para.lines.first;
    var bestDist = (best.lineId - lineId).abs();
    for (final l in para.lines.skip(1)) {
      final dist = (l.lineId - lineId).abs();
      if (dist < bestDist) {
        best = l;
        bestDist = dist;
      }
    }
    developer.log(
      '[JUMP] line=$lineId not in paragraph; snapped to line=${best.lineId}',
      name: 'epitaka.reader.ui',
    );
    return best.lineId;
  }

  /// Precise scroll to a specific line inside the just-scrolled paragraph.
  ///
  /// [jumpToParagraph] scrolls to the containing paragraph, but
  /// ScrollablePositionedList can only address whole items (paragraphs),
  /// not individual lines within them. The per-line GlobalKey registered
  /// via [ttsSyncProvider] is used with `Scrollable.ensureVisible` so the
  /// cited line lands at ~30% of the viewport instead of the paragraph
  /// start. The line widget may not be laid out yet, so this retries for a
  /// few frames until it becomes available.
  void fineScrollToLine(
    String bookId,
    int lineId, {
    required int jumpToken,
    int retryCount = 0,
  }) {
    final key = ref.read(ttsSyncProvider(bookId)).ttsTargetLineKeys[lineId];
    if (key == null) {
      // Key already consumed (fine-scroll done) or superseded by a newer
      // jump — nothing to scroll; make sure flags aren't left hanging.
      _finishJumpFlags(bookId, jumpToken);
      return;
    }
    final lineContext = key.currentContext;
    if (lineContext == null || !lineContext.mounted) {
      // Line widget not laid out yet — retry next frame.
      if (retryCount >= _kMaxLineScrollRetries) {
        ref.read(ttsSyncProvider(bookId).notifier).removeTargetLineKey(lineId);
        _finishJumpFlags(bookId, jumpToken);
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!isMounted()) return;
        fineScrollToLine(
          bookId,
          lineId,
          jumpToken: jumpToken,
          retryCount: retryCount + 1,
        );
      });
      return;
    }
    Scrollable.ensureVisible(
      lineContext,
      alignment: 0.1,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
    ).then((_) {
      if (!isMounted()) return;
      ref.read(ttsSyncProvider(bookId).notifier).removeTargetLineKey(lineId);
      _finishJumpFlags(bookId, jumpToken);
    });
  }

  /// Estimate what fraction through [para] the line at [lineIndex] begins,
  /// accounting for varying line heights from Pali text and any enabled
  /// translations.
  double _estimateLineFraction(ParagraphData para, int lineIndex) {
    if (lineIndex <= 0 || para.lines.length <= 1) return 0.0;
    if (lineIndex >= para.lines.length) return 1.0;

    final settings = ref.read(settingsProvider);
    final showPali = settings.showPali;
    final showTranslation = settings.showTranslation;
    final displayMode = settings.translationDisplayMode;
    final enabledLangs = settings.visibleTranslationLangs;

    // When translations are not shown or joined into a single block (hideJoinLines):
    if (!showTranslation ||
        displayMode == TranslationDisplayMode.hideJoinLines) {
      double cumWeight = 0.0;
      double totalWeight = 0.0;
      for (var i = 0; i < para.lines.length; i++) {
        final line = para.lines[i];
        final chars = (line.paliText?.length ?? 0).toDouble();
        final w = chars.clamp(20.0, 10000.0);
        if (i < lineIndex) cumWeight += w;
        totalWeight += w;
      }
      return totalWeight > 0
          ? (cumWeight / totalWeight).clamp(0.0, 1.0)
          : (lineIndex / para.lines.length);
    }

    if (displayMode == TranslationDisplayMode.sideBySide) {
      // Side-by-side: Pali column and Translation column side by side.
      double cumPali = 0.0;
      double totalPali = 0.0;
      double cumTrans = 0.0;
      double totalTrans = 0.0;
      for (var i = 0; i < para.lines.length; i++) {
        final line = para.lines[i];
        final pChars = (line.paliText?.length ?? 0).toDouble().clamp(
          20.0,
          10000.0,
        );
        if (i < lineIndex) cumPali += pChars;
        totalPali += pChars;

        double tChars = 0.0;
        for (final lang in enabledLangs) {
          final t = line.translations[lang];
          if (t != null && t.isNotEmpty) {
            tChars += t.length.toDouble();
          }
        }
        if (i < lineIndex) cumTrans += tChars;
        totalTrans += tChars;
      }
      final paliFrac = totalPali > 0
          ? cumPali / totalPali
          : lineIndex / para.lines.length;
      final transFrac = totalTrans > 0
          ? cumTrans / totalTrans
          : lineIndex / para.lines.length;
      return ((paliFrac + transFrac) / 2.0).clamp(0.0, 1.0);
    }

    // Line-by-line mode (default stacked view):
    // Each line contains its Pali block + translation blocks for each enabled language + spacing.
    double cumWeight = 0.0;
    double totalWeight = 0.0;
    for (var i = 0; i < para.lines.length; i++) {
      final line = para.lines[i];
      double w = 0.0;
      if (showPali && line.paliText != null && line.paliText!.isNotEmpty) {
        // ~45 characters per visual line, each rendered line ~28px height
        final lines = (line.paliText!.length / 45.0).ceil().clamp(1, 30);
        w += lines * 28.0;
      }
      for (final lang in enabledLangs) {
        final t = line.translations[lang];
        if (t != null && t.isNotEmpty) {
          // ~40 characters per translation visual line, each line ~26px height
          final lines = (t.length / 40.0).ceil().clamp(1, 80);
          w += lines * 26.0 + 8.0; // 8px block padding
        }
      }
      w += 14.0; // 6px line bottom padding + margins/decorations

      if (i < lineIndex) cumWeight += w;
      totalWeight += w;
    }

    return totalWeight > 0
        ? (cumWeight / totalWeight).clamp(0.0, 1.0)
        : (lineIndex / para.lines.length);
  }

  /// How far below the top of its drawn list item the Pāḷi line at
  /// [lineIndex] of [para] is drawn, as a fraction of the viewport height,
  /// or null when the paragraph's joined-Pāḷi block is not drawn, or
  /// [bookId] is not the active tab (paragraph ids repeat across books).
  ///
  /// Measured inside the item so it does not matter which copy of the list
  /// drew it: during a long jump scrollable_positioned_list draws a second
  /// list and swaps it in at the end, and inside one item both draw alike.
  double? _drawnPaliLineOffset(
    String bookId,
    ParagraphData para,
    int lineIndex,
  ) {
    if (ref.read(readerTabsProvider).activeTab?.bookId != bookId) return null;
    final root = contentRoot?.call();
    if (root == null || !root.attached) return null;

    RenderMetaData? block;
    void findBlock(RenderObject node) {
      if (block != null) return;
      if (node is RenderMetaData) {
        final meta = node.metaData;
        if (meta is ReaderLineMetadata &&
            meta.paraId == para.paraId &&
            meta.lineId == null &&
            meta.segment == 'pali') {
          if (node.attached && node.hasSize) block = node;
          return;
        }
      }
      node.visitChildren(findBlock);
    }

    findBlock(root);
    if (block == null) return null;

    // The item is the list sliver's direct child.
    RenderObject? item = block;
    while (item != null && item.parent is! RenderSliver) {
      item = item.parent;
    }
    final RenderObject? viewport = RenderAbstractViewport.maybeOf(block);
    if (item is! RenderBox || viewport is! RenderBox || !viewport.hasSize) {
      return null;
    }

    RenderParagraph? text;
    void findText(RenderObject node) {
      if (text != null) return;
      if (node is RenderParagraph) {
        text = node;
        return;
      }
      node.visitChildren(findText);
    }

    block!.visitChildren(findText);
    final drawn = text;
    if (drawn == null || !drawn.hasSize) return null;

    // Same joining as ReadingParagraph._buildJoinedPali. The drawn text can
    // differ in length (script conversion, stripped variants, removed HTML
    // tags such as <b>), so map the line's start by its share of the joined
    // text.
    final shown = [
      for (final l in para.lines)
        if (l.paliText != null && l.paliText!.trim().isNotEmpty) l.paliText!,
    ];
    final before = [
      for (final l in para.lines.take(lineIndex))
        if (l.paliText != null && l.paliText!.trim().isNotEmpty) l.paliText!,
    ];
    final joinedLength = shown.join(' ').length;
    if (joinedLength == 0) return null;
    final startInJoined = before.isEmpty ? 0 : before.join(' ').length + 1;
    final drawnLength = drawn.text.toPlainText().length;
    final caretIndex = (startInJoined / joinedLength * drawnLength)
        .round()
        .clamp(0, drawnLength);
    final caret = drawn.getOffsetForCaret(
      TextPosition(offset: caretIndex),
      Rect.zero,
    );
    final height = viewport.size.height;
    if (height <= 0) return null;
    return drawn.localToGlobal(caret, ancestor: item).dy / height;
  }

  /// Fine-scroll to [lineId] without per-line widgets (side-by-side /
  /// hideJoinLines display modes, where [fineScrollToLine] can never attach
  /// its GlobalKey).
  ///
  /// The item positions report the target paragraph's rendered fraction of
  /// the viewport (`[itemLeadingEdge, itemTrailingEdge]`); the line's top is
  /// estimated from weighted text lengths through that span, and the paragraph
  /// is re-scrolled so the estimate lands at ~30% of the viewport. Side-by-side
  /// measures the drawn Pāḷi line instead ([_drawnPaliLineOffset]).
  void _fineScrollByGeometry(
    String bookId,
    int paraIndex,
    int lineId, {
    required int jumpToken,
    int retryCount = 0,
  }) {
    // Always balance jumpToParagraph's beginControlledScroll, even when this
    // jump was superseded by a newer one: the counter keeps overlapping
    // jumps balanced, while the token guard in [_finishJumpFlags] would leak
    // one count here and lock the app bar expanded forever.
    void finish() => endControlledScroll();

    final readerState = ref.read(readerDataProvider(bookId));
    if (paraIndex < 0 || paraIndex >= readerState.paragraphs.length) {
      finish();
      return;
    }
    final para = readerState.paragraphs[paraIndex];
    final lineIndex = para.lines.indexWhere((l) => l.lineId == lineId);
    if (lineIndex < 0 || para.lines.length <= 1) {
      // Line not in this paragraph (or a single-line paragraph): the
      // paragraph-level alignment already placed it — nothing to refine.
      finish();
      return;
    }

    final positions = _itemPositionsListeners[bookId]?.itemPositions.value;
    ItemPosition? pos;
    if (positions != null) {
      for (final p in positions) {
        if (p.index == paraIndex) {
          pos = p;
          break;
        }
      }
    }
    if (pos == null) {
      // Paragraph not laid out yet — retry a few frames, then give up
      // (same bounded retry as [fineScrollToLine]).
      if (retryCount >= _kMaxLineScrollRetries) {
        finish();
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!isMounted() || !_isInTab(bookId)) {
          // Screen went away mid-retry: still release this jump's hold
          // (mount-safe) so the flags can never leak.
          finish();
          return;
        }
        _fineScrollByGeometry(
          bookId,
          paraIndex,
          lineId,
          jumpToken: jumpToken,
          retryCount: retryCount + 1,
        );
      });
      return;
    }

    // The paragraph occupies [leading, trailing] as a fraction of the
    // viewport. Estimate the line's top fraction, then compute the item
    // alignment that moves it to ~30% (scrolling the item to alignment `a`
    // shifts every point in it by `a - leading`).
    final span = pos.itemTrailingEdge - pos.itemLeadingEdge;
    if (span <= 0) {
      finish();
      return;
    }
    // Side-by-side draws the Pāḷi as one column of a two-column row, and the
    // translation column is often much taller, so a share of the whole
    // paragraph lands on the translation line and leaves the Pāḷi line
    // screens above (Peṭakopadesa 636 line 27). Scroll to where the Pāḷi
    // line is actually drawn instead.
    final settings = ref.read(settingsProvider);
    double? drawnLineOffset;
    if (settings.translationDisplayMode == TranslationDisplayMode.sideBySide &&
        settings.showPali &&
        settings.showTranslation) {
      // A throw here would skip finish() and wedge the app-bar flags. The
      // first call runs straight after the paragraph scroll, where a debug
      // build asserts if the text still needs layout.
      try {
        drawnLineOffset = _drawnPaliLineOffset(bookId, para, lineIndex);
      } catch (e) {
        developer.log(
          '[JUMP] book=$bookId paraId=${para.paraId} measuring the drawn Pāḷi '
          'line failed ($e) — using the estimate',
          name: 'epitaka.reader.ui',
        );
      }
    }
    final lineFraction = _estimateLineFraction(para, lineIndex);

    // The target line is estimated at `lineFraction * span` viewports from
    // the paragraph top. To place the line at 10% (0.1) of the viewport:
    // targetAlignment = 0.1 - lineFraction * span.
    // Clamped so the top never drops below 0.1 and the bottom never rises
    // above 0.1 (allowing large negative alignments for multi-viewport
    // paragraphs when translations are enabled). The measured side-by-side
    // offset needs no clamp: it already lies inside the item.
    final minAlignment = (0.1 - span).clamp(-100.0, 0.1);
    const maxAlignment = 0.1;
    final targetAlignment = drawnLineOffset != null
        ? 0.1 - drawnLineOffset
        : (0.1 - lineFraction * span).clamp(minAlignment, maxAlignment);

    final controller = _itemScrollControllers[bookId];
    if (controller == null) {
      finish();
      return;
    }
    controller
        .scrollTo(
          index: paraIndex,
          alignment: targetAlignment,
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
        )
        .whenComplete(finish);
  }

  /// Clears the initial-jump pending flag and app-bar scroll suppression
  /// after a programmatic jump (and any fine-scroll) finishes. Only acts if
  /// [jumpToken] is still the latest token for [bookId], so a stale
  /// fine-scroll from a superseded jump can't clobber a newer jump's flags.
  void _finishJumpFlags(String bookId, int jumpToken) {
    if (!isMounted()) return;
    if (_jumpTokens[bookId] != jumpToken) return;
    endControlledScroll();
  }

  /// Get the [paraId] of the paragraph being read: the one covering the
  /// top band of the viewport ([getReadingParaId]). Used by the Contents
  /// and Outline openers, which must name the paragraph the tab stores, not
  /// the topmost visible one. (The jump sheet's action controller keeps
  /// `getCurrentParaId` at its own threshold.)
  int? currentParaId(String bookId) {
    final positions = _itemPositionsListeners[bookId]?.itemPositions.value;
    final readerState = ref.read(readerDataProvider(bookId));
    return getReadingParaId(positions, readerState);
  }

  // ── Reading History ──────────────────────────────────────────────────

  /// Persist the current reading position (best-effort; failures are
  /// silent — history is non-critical).
  Future<void> saveReadingHistory(
    String bookId,
    String? bookName, {
    int? explicitParaId,
    int? explicitLineId,
  }) async {
    try {
      final db = await ref.read(appDbProvider.future);
      final tabsState = ref.read(readerTabsProvider);
      final tab = tabsState.tabs.firstWhere((t) => t.bookId == bookId);
      await db.recordReading(
        bookId: bookId,
        bookName: bookName,
        paraId: explicitParaId ?? tab.currentParaId,
        lineId: explicitLineId ?? tab.currentLineId,
      );
      ref.invalidate(historyProvider);
    } catch (_) {
      // Silently fail — history is non-critical
    }
  }

  /// One trailing pass for [bookId], restarted on every dropped report so
  /// that it runs once, after the burst: the list's positions then are the
  /// resting ones. The pass must not be dropped again, so the throttle
  /// timestamp is cleared first.
  void _scheduleTrailingPass(String bookId) {
    _trailingPositionTimers[bookId]?.cancel();
    _trailingPositionTimers[bookId] = Timer(_kPositionThrottleDuration, () {
      _trailingPositionTimers.remove(bookId);
      if (!isMounted()) return;
      _lastPositionThrottle.remove(bookId);
      onPositionsChanged(bookId);
    });
  }

  void _scheduleSaveHistory(String bookId, String? bookName, int paraId) {
    if (_lastSavedParaIdPerBook[bookId] == paraId) return;
    _lastSavedParaIdPerBook[bookId] = paraId;

    _saveHistoryTimers[bookId]?.cancel();
    _saveHistoryTimers[bookId] = Timer(const Duration(seconds: 3), () {
      _saveHistoryTimers.remove(bookId);
      if (!isMounted()) return;
      saveReadingHistory(bookId, bookName);
    });
  }

  bool _isInTab(String bookId) =>
      ref.read(readerTabsProvider).tabs.any((t) => t.bookId == bookId);

  /// Cancel timers and detach all per-book listeners/subscriptions.
  void dispose() {
    for (final timer in _saveHistoryTimers.values) {
      timer.cancel();
    }
    _saveHistoryTimers.clear();
    for (final timer in _trailingPositionTimers.values) {
      timer.cancel();
    }
    _trailingPositionTimers.clear();
    for (final entry in _itemPositionsListeners.entries) {
      final listener = _positionsListenerRefs[entry.key];
      if (listener != null) {
        entry.value.itemPositions.removeListener(listener);
      }
    }
  }
}
