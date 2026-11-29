import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../providers/reader_provider.dart';

/// Fraction of the viewport height, from the top, that a paragraph's top
/// edge must lie inside for the paragraph to count as the one being read
/// (see [getReadingParaId]). The owner's figure, open to tuning.
const double kReadingBand = 0.1;

/// Slack added to [kReadingBand] when comparing top edges. The list reports
/// edges rounded to whole pixels (`itemOffset.round() / viewportDimension`),
/// and a first-line jump parks its paragraph's top at exactly
/// `jumpToParagraph`'s 0.1 alignment: on half the viewport heights that top
/// reads just above 0.1 (805 px → 81 px → 0.1006) and would fall outside
/// the band. This is two pixels at a 800 px viewport.
const double kReadingBandSlack = 0.0025;

/// Get the [paraId] of the paragraph being read: the one that covers the
/// top [band] of the viewport, based on [positions] and [readerState].
///
/// Among the visible paragraphs (any part on screen), the one with the
/// greatest top edge that lies inside the band (top edge <= [band] plus
/// [kReadingBandSlack] for the list's whole-pixel rounding, so a first-line
/// jump parked at exactly 0.1 counts). A heading parked just under the top
/// edge after a jump therefore counts at
/// once; a long paragraph whose top has scrolled past still counts while
/// it fills the top; a heading whose top is below the band does not count
/// yet (the paragraph above stays). When no visible top lies inside the
/// band, the topmost visible paragraph is taken. Returns `null` when
/// nothing is visible.
///
/// Unlike [getCurrentParaId], a paragraph whose top is *above* the band is
/// not skipped: it covers the band while the next paragraph's top is still
/// below it.
int? getReadingParaId(
  Iterable<ItemPosition>? positions,
  ReaderDataState readerState, {
  double band = kReadingBand,
}) {
  final index = readingParaIndex(positions, readerState, band: band);
  return index == null ? null : readerState.paragraphs[index].paraId;
}

/// The list index (into `readerState.paragraphs`) of the paragraph being
/// read, by the rule of [getReadingParaId]; `null` when nothing is visible
/// or the index is outside the paragraphs.
int? readingParaIndex(
  Iterable<ItemPosition>? positions,
  ReaderDataState readerState, {
  double band = kReadingBand,
}) {
  if (positions == null || positions.isEmpty) return null;

  final visible = positions.where((p) => p.itemTrailingEdge > 0).toList()
    ..sort((a, b) => a.itemLeadingEdge.compareTo(b.itemLeadingEdge));

  if (visible.isEmpty) return null;

  // Ascending by top edge, so the last one inside the band is the greatest.
  final edge = band + kReadingBandSlack;
  final target = visible.lastWhere(
    (p) => p.itemLeadingEdge <= edge,
    orElse: () => visible.first,
  );

  if (target.index >= 0 && target.index < readerState.paragraphs.length) {
    return target.index;
  }
  return null;
}

/// Get the [paraId] of the paragraph the user is actually reading, based on
/// [positions] and [readerState].
///
/// Returns the [paraId] of the first paragraph whose leading edge is past
/// [threshold] (fraction of the viewport from the top), falling back to the
/// topmost visible paragraph if none is found past that threshold. Returns
/// `null` if there are no visible positions or paragraphs.
///
/// - [threshold] 0.0: the first paragraph whose top has fully scrolled past
///   the top of the viewport. After a programmatic jump the target paragraph
///   sits a few percent below the top (alignment 0.05), so the PREVIOUS
///   paragraph still peeks in at the very top and would be reported as
///   "topmost"; 0.0 finds the first paragraph whose top is at or below the
///   viewport top. The TOC and Outline openers use [getReadingParaId]
///   instead; the jump sheet's action controller keeps this rule.
/// - [threshold] 0.3: the paragraph approximately 1/3 from the top.
int? getCurrentParaId(
  Iterable<ItemPosition>? positions,
  ReaderDataState readerState, {
  double threshold = 0.3,
}) {
  if (positions == null || positions.isEmpty) return null;

  final visible = positions.where((p) => p.itemTrailingEdge > 0).toList()
    ..sort((a, b) => a.itemLeadingEdge.compareTo(b.itemLeadingEdge));

  if (visible.isEmpty) return null;

  // Find the first paragraph with leading edge past the threshold
  int? targetIndex;
  for (final pos in visible) {
    if (pos.itemLeadingEdge >= threshold) {
      targetIndex = pos.index;
      break;
    }
  }
  // Fallback to the topmost visible paragraph
  targetIndex ??= visible.first.index;

  if (targetIndex >= 0 && targetIndex < readerState.paragraphs.length) {
    return readerState.paragraphs[targetIndex].paraId;
  }
  return null;
}

/// Check whether the TTS paragraph ([ttsParaId]) is currently visible in the
/// viewport, based on [positions] and [readerState].
///
/// Returns `true` if any visible paragraph position maps to a paragraph with
/// the given [ttsParaId]. Returns `false` if [ttsParaId] is null or if the
/// paragraph is not visible.
bool isTtsLineVisible(
  Iterable<ItemPosition>? positions,
  ReaderDataState readerState,
  int? ttsParaId,
) {
  if (ttsParaId == null) return false;
  if (positions == null || positions.isEmpty) return false;

  final visibleIndices = positions
      .where((p) => p.itemTrailingEdge > 0)
      .map((p) => p.index)
      .toSet();
  if (visibleIndices.isEmpty) return false;

  for (final idx in visibleIndices) {
    if (idx >= 0 && idx < readerState.paragraphs.length) {
      if (readerState.paragraphs[idx].paraId == ttsParaId) return true;
    }
  }
  return false;
}
