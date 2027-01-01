import 'dart:convert';
import 'dart:io' show File;

import 'package:clipboard/clipboard.dart';
import 'package:drift/drift.dart' show Variable;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/database/epitaka_database.dart';
import '../../../core/database/translation_database.dart';
import '../../../core/models/translation_version.dart'
    show TranslationFilenameParser;
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/utils/pali_script_converter.dart' show Script;
import '../../../core/utils/pali_text_utils.dart'
    show convertPaliToScriptPreservingHtml;
import '../../../shared/utils/reading_clipboard.dart';
import '../providers/reader_provider.dart';
import '../utils/commentary_quote_match.dart'
    show
        quoteMatchKey,
        quoteMatchMinKeyLen,
        quoteMatchScore,
        quoteMatchThreshold;
import '../utils/reader_quote_utils.dart'
    show buildCitationFromTemplate, firstAvailablePageNumbers, isTitleLine;
import 'jump_service.dart';
import 'reader_copy_service.dart' show ReaderCopyService;

class _CopyLine {
  final int paraId;
  final int lineId;
  final String pali;
  final Map<String, String> translations;
  final Map<String, String> pageNumbers;

  const _CopyLine({
    required this.paraId,
    required this.lineId,
    this.pali = '',
    this.translations = const {},
    this.pageNumbers = const {},
  });
}

class _CopyPara {
  final int paraId;
  final String? headingTitle;
  final int? headingLevel;
  final String? headingScId;
  final List<_CopyLine> lines;
  final Map<String, String> pageNumbers;

  const _CopyPara({
    required this.paraId,
    this.headingTitle,
    this.headingLevel,
    this.headingScId,
    this.lines = const [],
    this.pageNumbers = const {},
  });
}

class _CommentaryBlock {
  final String bookId;
  final String bookName;
  final String type;
  final String typeLabel;
  final String? headingTitle;
  final String? headingScId;
  final List<_CopyLine> lines;

  const _CommentaryBlock({
    required this.bookId,
    required this.bookName,
    required this.type,
    required this.typeLabel,
    this.headingTitle,
    this.headingScId,
    this.lines = const [],
  });
}

/// What happened when writing copy output, so callers can tell the user
/// when Android's clipboard size limit forced a downgrade.
enum _CopyOutcome {
  /// Full styled (rich HTML) copy, or plain on platforms without rich
  /// support — nothing was stripped for size reasons.
  full,

  /// Too large for styled copy on Android — pasted as plain text instead.
  strippedToPlain,

  /// Too large even for plain clipboard on Android — sent to share instead.
  shared,
}

class SectionCopyService {
  SectionCopyService._();

  static const int _maxCommentarySections = 30;

  /// Android truncates clipboard writes above ~20k chars (observed with
  /// Vietnamese UTF text), so anything bigger goes straight to the system
  /// share sheet as a file instead of the clipboard.
  static const int _richCopyMaxChars = 20000;

  /// Above this plain-text size the content goes straight to the system
  /// share sheet (full text, user picks the target app) instead of the
  /// clipboard.
  static const int _plainCopyMaxChars = 20000;

  static ({int start, int endExclusive}) sectionRange(
    List<ParagraphData> paragraphs,
    ParagraphHeading heading,
  ) {
    final start = heading.paraId;
    final len = heading.chapterLen ?? 0;
    if (len > 0) return (start: start, endExclusive: start + len);
    // A level-10 heading spans to the next level-10 marker.
    if (heading.level >= 10) {
      var end = start + 1;
      var foundStart = false;
      for (final p in paragraphs) {
        if (p.paraId == start) {
          foundStart = true;
          continue;
        }
        if (!foundStart) continue;
        final h = p.heading;
        if (h != null && h.level == 10) {
          end = p.paraId;
          break;
        }
        end = p.paraId + 1;
      }
      return (start: start, endExclusive: end);
    }
    var end = start + 1;
    var foundStart = false;
    for (final p in paragraphs) {
      if (p.paraId == start) {
        foundStart = true;
        continue;
      }
      if (!foundStart) continue;
      final h = p.heading;
      if (h != null && h.level <= heading.level) {
        end = p.paraId;
        break;
      }
      end = p.paraId + 1;
    }
    return (start: start, endExclusive: end);
  }

  static List<ParagraphData> sliceParagraphs(
    List<ParagraphData> paragraphs,
    int start,
    int endExclusive,
  ) {
    return paragraphs
        .where((p) => p.paraId >= start && p.paraId < endExclusive)
        .toList();
  }

  static Future<void> copySection({
    required WidgetRef ref,
    required BuildContext context,
    required String bookId,
    required ParagraphHeading heading,
    required CopyScope scope,
    required bool withCommentaries,
  }) async {
    if (context.mounted && withCommentaries) {
      _snack(context, 'Copying with commentaries…');
    }
    try {
      final db = await ref.read(epitakaDbProvider.future);
      final settings = ref.read(settingsProvider);
      final enabledLangs = settings.enabledTranslations.isNotEmpty
          ? settings.enabledTranslations.toList()
          : (settings.showTranslation
                ? [settings.primaryTranslationLang]
                : <String>[]);
      final script = settings.paliScript;

      final range = await _resolveRangeFromDb(db, bookId, heading);
      final bookName =
          await JumpService(db).getBookName(bookId) ??
          ref.read(readerDataProvider(bookId)).bookName ??
          bookId;
      final paras = await _fetchMainRange(
        ref,
        db,
        bookId,
        range.start,
        range.endExclusive,
        enabledLangs,
      );
      if (paras.isEmpty) {
        if (context.mounted) _snack(context, 'Nothing to copy');
        return;
      }

      final citation = buildCitationFromTemplate(
        settings.quoteTemplate,
        bookId,
        bookName,
        heading,
        await _startPages(db, bookId, paras),
        paraId: range.start,
      );
      final link = _sectionLink(
        settings.copyIncludeLink,
        lang: settings.primaryTranslationLang,
        bookId: bookId,
        heading: heading,
        paraId: range.start,
      );
      Color paliColor;
      Color transColor;
      try {
        // The catch below gives the fallback colours.
        if (!context.mounted) throw StateError('unmounted');
        final brightness = Theme.of(context).brightness;
        paliColor = settings.paliColorPair.resolve(brightness);
        transColor = settings.translationColorFor(brightness);
      } catch (_) {
        paliColor = const Color(0xFF7A2E1D);
        transColor = const Color(0xFF33312E);
      }

      if (!withCommentaries) {
        final outcome = await _copyMain(
          bookId: bookId,
          bookName: bookName,
          mainHeading: heading,
          paras: paras,
          scope: scope,
          citation: citation,
          link: link,
          enabledLangs: enabledLangs.toSet(),
          script: script,
          paliColor: paliColor,
          transColor: transColor,
        );
        if (context.mounted) {
          _snack(context, _copiedMessage(outcome, 'Section'));
        }
        return;
      }

      final verseKeys = _verseKeysForCommentaryMatch(paras);
      final commentaries = await _fetchCommentariesFull(
        ref,
        db,
        bookId,
        range.start,
        range.endExclusive,
        enabledLangs,
        firstVerseText: verseKeys.first,
        lastVerseText: verseKeys.last,
      );
      if (!context.mounted) return;
      final outcome = await _copyWithCommentaries(
        bookId: bookId,
        bookName: bookName,
        mainHeading: heading,
        paras: paras,
        commentaries: commentaries,
        scope: scope,
        citation: citation,
        link: link,
        enabledLangs: enabledLangs.toSet(),
        script: script,
        paliColor: paliColor,
        transColor: transColor,
      );
      if (context.mounted) {
        _snack(
          context,
          _copiedMessage(
            outcome,
            commentaries.isEmpty
                ? 'Section (no commentaries found)'
                : 'Section (+ ${commentaries.length} commentaries)',
          ),
        );
      }
    } catch (_) {
      if (context.mounted) _snack(context, 'Copy failed');
    }
  }

  static Future<void> copyWholeBook({
    required WidgetRef ref,
    required BuildContext context,
    required String bookId,
    required CopyScope scope,
  }) async {
    if (context.mounted) _snack(context, 'Copying book…');
    try {
      final db = await ref.read(epitakaDbProvider.future);
      final settings = ref.read(settingsProvider);
      final enabledLangs = settings.enabledTranslations.isNotEmpty
          ? settings.enabledTranslations.toList()
          : (settings.showTranslation
                ? [settings.primaryTranslationLang]
                : <String>[]);
      final bookName =
          await JumpService(db).getBookName(bookId) ??
          ref.read(readerDataProvider(bookId)).bookName ??
          bookId;
      final paras = await _fetchMainRange(
        ref,
        db,
        bookId,
        null,
        null,
        enabledLangs,
      );
      if (paras.isEmpty) {
        if (context.mounted) _snack(context, 'Nothing to copy');
        return;
      }
      Color paliColor;
      Color transColor;
      try {
        // The catch below gives the fallback colours.
        if (!context.mounted) throw StateError('unmounted');
        final brightness = Theme.of(context).brightness;
        paliColor = settings.paliColorPair.resolve(brightness);
        transColor = settings.translationColorFor(brightness);
      } catch (_) {
        paliColor = const Color(0xFF7A2E1D);
        transColor = const Color(0xFF33312E);
      }
      final notifier = ref.read(readerDataProvider(bookId).notifier);
      ParagraphHeading? nearby;
      try {
        nearby = notifier.findNearbyHeading(paras.first.paraId);
      } catch (_) {
        nearby = null;
      }
      final citation = buildCitationFromTemplate(
        settings.quoteTemplate,
        bookId,
        bookName,
        nearby,
        await _startPages(db, bookId, paras),
        paraId: paras.first.paraId,
      );
      final link = _sectionLink(
        settings.copyIncludeLink,
        lang: settings.primaryTranslationLang,
        bookId: bookId,
        heading: nearby,
        paraId: paras.first.paraId,
      );
      final outcome = await _copyMain(
        bookId: bookId,
        bookName: bookName,
        mainHeading: nearby,
        paras: paras,
        scope: scope,
        citation: citation,
        link: link,
        enabledLangs: enabledLangs.toSet(),
        script: settings.paliScript,
        paliColor: paliColor,
        transColor: transColor,
      );
      if (context.mounted) {
        _snack(context, _copiedMessage(outcome, 'Book'));
      }
    } catch (_) {
      if (context.mounted) _snack(context, 'Copy failed');
    }
  }

  static Future<({int start, int endExclusive})> _resolveRangeFromDb(
    dynamic db,
    String bookId,
    ParagraphHeading heading,
  ) async {
    final start = heading.paraId;
    try {
      final rows = await db
          .customSelect(
            'SELECT chapter_len FROM headings '
            'WHERE book_id = ? AND para_id = ? LIMIT 1',
            variables: [Variable.withString(bookId), Variable.withInt(start)],
          )
          .get();
      if (rows.isNotEmpty) {
        final len = rows.first.data['chapter_len'] as int?;
        if (len != null && len > 0) {
          return (start: start, endExclusive: start + len);
        }
      }
    } catch (_) {}
    try {
      if (heading.level >= 10) {
        final rows = await db
            .customSelect(
              'SELECT para_id FROM headings '
              'WHERE book_id = ? AND para_id > ? AND level = 10 '
              'ORDER BY para_id ASC LIMIT 1',
              variables: [Variable.withString(bookId), Variable.withInt(start)],
            )
            .get();
        if (rows.isNotEmpty) {
          return (
            start: start,
            endExclusive: rows.first.data['para_id'] as int,
          );
        }
      } else {
        final rows = await db
            .customSelect(
              'SELECT para_id FROM headings '
              'WHERE book_id = ? AND para_id > ? AND level <= ? AND level < 10 '
              'ORDER BY para_id ASC LIMIT 1',
              variables: [
                Variable.withString(bookId),
                Variable.withInt(start),
                Variable.withInt(heading.level),
              ],
            )
            .get();
        if (rows.isNotEmpty) {
          return (
            start: start,
            endExclusive: rows.first.data['para_id'] as int,
          );
        }
      }
    } catch (_) {}
    try {
      final rows = await db
          .customSelect(
            'SELECT MAX(para_id) AS m FROM sentences WHERE book_id = ?',
            variables: [Variable.withString(bookId)],
          )
          .get();
      if (rows.isNotEmpty && rows.first.data['m'] != null) {
        return (start: start, endExclusive: (rows.first.data['m'] as int) + 1);
      }
    } catch (_) {}
    return (start: start, endExclusive: start + 1000000);
  }

  static Future<List<_CopyPara>> _fetchMainRange(
    WidgetRef ref,
    dynamic db,
    String bookId,
    int? start,
    int? endExclusive,
    List<String> enabledLangs,
  ) async {
    final hasRange = start != null && endExclusive != null;
    final rangeSql = hasRange ? 'AND para_id >= ? AND para_id < ?' : '';
    final List<Variable> rangeVars = [];
    if (start != null && endExclusive != null) {
      rangeVars.add(Variable.withInt(start));
      rangeVars.add(Variable.withInt(endExclusive));
    }

    final sentenceRows = await db
        .customSelect(
          'SELECT para_id, line_id, pali, vripage, ptspage, thaipage, mypage '
          'FROM sentences WHERE book_id = ? $rangeSql '
          'ORDER BY para_id, line_id',
          variables: [Variable.withString(bookId), ...rangeVars],
        )
        .get();
    if (sentenceRows.isEmpty) return [];

    var headingRows = <dynamic>[];
    try {
      headingRows = await db
          .customSelect(
            'SELECT para_id, title, level, sc_id FROM headings '
            'WHERE book_id = ? $rangeSql AND level < 10 '
            'ORDER BY para_id ASC',
            variables: [Variable.withString(bookId), ...rangeVars],
          )
          .get();
    } catch (_) {}
    final headingByPara = <int, Map<String, Object?>>{};
    for (final r in headingRows) {
      headingByPara[r.data['para_id'] as int] = r.data;
    }

    final transByLang = <String, Map<int, Map<int, String>>>{};
    for (final lang in enabledLangs) {
      try {
        if (TranslationFilenameParser.isNissaya(lang)) {
          final filename = TranslationFilenameParser.build(lang);
          final ndb = await ref.read(
            nissayaDbByFilenameProvider(filename).future,
          );
          if (ndb == null) continue;
          final rows = await ndb
              .customSelect(
                'SELECT para_id, line_id, content FROM sentences '
                'WHERE book_id = ? $rangeSql ORDER BY para_id, line_id',
                variables: [Variable.withString(bookId), ...rangeVars],
              )
              .get();
          final m = <int, Map<int, String>>{};
          for (final r in rows) {
            final text = _formatNissaya(r.data['content'] as String?);
            if (text.isEmpty) continue;
            final p = r.data['para_id'] as int;
            final l = r.data['line_id'] as int;
            m.putIfAbsent(p, () => {})[l] = text;
          }
          if (m.isNotEmpty) transByLang[lang] = m;
        } else {
          final TranslationDatabase? tdb = await ref.read(
            translationDbProvider(lang).future,
          );
          if (tdb == null) continue;
          final rows = await tdb
              .customSelect(
                'SELECT para_id, line_id, translation FROM sentences '
                'WHERE book_id = ? $rangeSql ORDER BY para_id, line_id',
                variables: [Variable.withString(bookId), ...rangeVars],
              )
              .get();
          final m = <int, Map<int, String>>{};
          for (final r in rows) {
            final text = r.data['translation'] as String?;
            if (text == null || text.trim().isEmpty) continue;
            final p = r.data['para_id'] as int;
            final l = r.data['line_id'] as int;
            m.putIfAbsent(p, () => {})[l] = text;
          }
          if (m.isNotEmpty) transByLang[lang] = m;
        }
      } catch (_) {}
    }

    final paras = <_CopyPara>[];
    var curParaId = -1;
    var curLines = <_CopyLine>[];
    var curPages = <String, String>{};
    String? curTitle;
    String? curScId;
    int? curLevel;

    void flush() {
      if (curParaId < 0) return;
      paras.add(
        _CopyPara(
          paraId: curParaId,
          headingTitle: curTitle,
          headingLevel: curLevel,
          headingScId: curScId,
          lines: List.of(curLines),
          pageNumbers: Map.of(curPages),
        ),
      );
    }

    for (final r in sentenceRows) {
      final d = r.data;
      final p = d['para_id'] as int;
      if (p != curParaId) {
        if (curParaId >= 0) flush();
        curParaId = p;
        curLines = [];
        curPages = {};
        final h = headingByPara[p];
        curTitle = (h?['title'] as String?)?.trim().isNotEmpty == true
            ? (h!['title'] as String).trim()
            : null;
        final sc = (h?['sc_id'] as String?)?.trim();
        curScId = (sc == null || sc.isEmpty) ? null : sc;
        curLevel = h?['level'] as int?;
      }
      for (final e in {
        'vri': d['vripage'],
        'pts': d['ptspage'],
        'thai': d['thaipage'],
        'my': d['mypage'],
      }.entries) {
        final v = (e.value as String?)?.trim() ?? '';
        if (v.isNotEmpty) curPages[e.key] = v;
      }
      final pali = (d['pali'] as String?) ?? '';
      final lineId = d['line_id'] as int;
      final trans = <String, String>{};
      for (final lang in transByLang.keys) {
        final t = transByLang[lang]?[p]?[lineId];
        if (t != null && t.trim().isNotEmpty) trans[lang] = t;
      }
      if (pali.trim().isEmpty && trans.isEmpty) continue;
      curLines.add(
        _CopyLine(
          paraId: p,
          lineId: lineId,
          pali: pali,
          translations: trans,
          pageNumbers: const {},
        ),
      );
    }
    flush();
    return paras.where((p) => p.lines.isNotEmpty).toList();
  }

  static Future<List<_CommentaryBlock>> _fetchCommentariesFull(
    WidgetRef ref,
    dynamic db,
    String bookId,
    int start,
    int endExclusive,
    List<String> enabledLangs, {
    String? firstVerseText,
    String? lastVerseText,
  }) async {
    try {
      final jump = JumpService(db);
      final l10rows = await db
          .customSelect(
            'SELECT para_id, title FROM headings '
            'WHERE book_id = ? AND para_id >= ? AND para_id < ? AND level = 10 '
            'ORDER BY para_id ASC',
            variables: [
              Variable.withString(bookId),
              Variable.withInt(start),
              Variable.withInt(endExclusive),
            ],
          )
          .get();
      var sectionNumbers = <int>[];
      for (final r in l10rows) {
        final n = int.tryParse((r.data['title'] as String? ?? '').trim());
        if (n != null) sectionNumbers.add(n);
      }
      if (sectionNumbers.isEmpty) {
        final single = await jump.getSectionNumber(bookId, start);
        if (single != null) sectionNumbers = [single];
      }
      if (sectionNumbers.isEmpty) return [];

      final linkedBooks = await jump.getLinkedBooks(bookId);
      if (linkedBooks.isEmpty) return [];

      // One spanning block per linked book: from the level-10 marker
      // matching the FIRST section in the copied range to the end of the
      // section matching the LAST one (first para of the next section,
      // or end of book when there is no next section).
      final out = <_CommentaryBlock>[];
      final seenBooks = <String>{};
      for (final link in linkedBooks) {
        if (out.length >= _maxCommentarySections) break;
        if (!seenBooks.add(link.bookId)) continue;
        try {
          final firstMatch = await jump.findHeadingInBook(
            link.bookId,
            sectionNumbers.first,
            type: link.type,
          );
          final lastMatch = await jump.findHeadingInBook(
            link.bookId,
            sectionNumbers.last,
            type: link.type,
          );
          if (firstMatch == null || lastMatch == null) continue;
          var sectionStart = await _l10AtOrBefore(
            db,
            link.bookId,
            firstMatch.paraId,
          );
          if (sectionStart == null) continue;
          var lastSectionStart = await _l10AtOrBefore(
            db,
            link.bookId,
            lastMatch.paraId,
          );
          if (lastSectionStart == null) continue;
          // Commentary books may number sections differently from the
          // mūla (e.g. Sn 786–793 vs Pj-ii 787–794). Re-anchor to the
          // sections that actually quote the first/last verse.
          final adjustedFirst = await _adjustAnchorByQuote(
            db,
            link.bookId,
            sectionStart.paraId,
            firstVerseText,
          );
          if (adjustedFirst != null) {
            sectionStart = adjustedFirst;
          }
          if (sectionNumbers.length > 1) {
            final adjustedLast = await _adjustAnchorByQuote(
              db,
              link.bookId,
              lastSectionStart.paraId,
              lastVerseText,
            );
            if (adjustedLast != null) {
              lastSectionStart = adjustedLast;
            }
          } else {
            lastSectionStart = sectionStart;
          }
          if (lastSectionStart.paraId < sectionStart.paraId) {
            // Quote adjustment crossed the anchors: fall back to the
            // number-matched span rather than an inverted range.
            continue;
          }
          final nextAfterLast = await _nextL10After(
            db,
            link.bookId,
            lastSectionStart.paraId,
          );
          final int sectionEnd;
          if (nextAfterLast != null) {
            sectionEnd = nextAfterLast;
          } else {
            final maxPlusOne = await _maxParaPlusOne(db, link.bookId);
            if (maxPlusOne == null) continue;
            sectionEnd = maxPlusOne;
          }
          if (sectionEnd <= sectionStart.paraId) continue;
          final firstTitle = (sectionStart.title ?? '').trim();
          final lastTitle = (lastSectionStart.title ?? '').trim();
          final rangeTitle = firstTitle.isEmpty || firstTitle == lastTitle
              ? sectionStart.title
              : '$firstTitle–$lastTitle';
          final block = await _fetchRange(
            ref,
            db,
            link.bookId,
            sectionStart.paraId,
            sectionEnd,
            link.type,
            rangeTitle,
            enabledLangs,
            headingScId: sectionStart.scId,
          );
          if (block != null && block.lines.isNotEmpty) out.add(block);
        } catch (_) {}
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  static Future<({int paraId, String? title, String? scId})?> _l10AtOrBefore(
    dynamic db,
    String bookId,
    int paraId,
  ) async {
    final rows = await db
        .customSelect(
          'SELECT para_id, title, sc_id FROM headings '
          'WHERE book_id = ? AND para_id <= ? AND level = 10 '
          'ORDER BY para_id DESC LIMIT 1',
          variables: [Variable.withString(bookId), Variable.withInt(paraId)],
        )
        .get();
    if (rows.isEmpty) return null;
    final sc = (rows.first.data['sc_id'] as String?)?.trim();
    return (
      paraId: rows.first.data['para_id'] as int,
      title: rows.first.data['title'] as String?,
      scId: (sc == null || sc.isEmpty) ? null : sc,
    );
  }

  static Future<int?> _nextL10After(
    dynamic db,
    String bookId,
    int paraId,
  ) async {
    final rows = await db
        .customSelect(
          'SELECT para_id FROM headings '
          'WHERE book_id = ? AND para_id > ? AND level = 10 '
          'ORDER BY para_id ASC LIMIT 1',
          variables: [Variable.withString(bookId), Variable.withInt(paraId)],
        )
        .get();
    if (rows.isEmpty) return null;
    return rows.first.data['para_id'] as int;
  }

  static Future<int?> _maxParaPlusOne(dynamic db, String bookId) async {
    final rows = await db
        .customSelect(
          'SELECT MAX(para_id) AS m FROM sentences WHERE book_id = ?',
          variables: [Variable.withString(bookId)],
        )
        .get();
    if (rows.isEmpty || rows.first.data['m'] == null) return null;
    return (rows.first.data['m'] as int) + 1;
  }

  /// First/last verse text of the copied main range, used to re-anchor
  /// commentary sections by quoted text (see [_adjustAnchorByQuote]).
  /// The last key prefers the last numbered verse line so trailing
  /// colophons (`…niṭṭhitaṃ`) don't become the anchor.
  static ({String? first, String? last}) _verseKeysForCommentaryMatch(
    List<_CopyPara> paras,
  ) {
    String? first;
    String? last;
    String? lastNumbered;
    final numRe = RegExp(r'^\s*\d+\s*[\.\)]');
    for (final p in paras) {
      for (final l in p.lines) {
        final t = l.pali.trim();
        if (t.isEmpty) continue;
        first ??= t;
        last = t;
        if (numRe.hasMatch(_stripTags(t))) lastNumbered = t;
      }
    }
    return (first: first, last: lastNumbered ?? last);
  }

  /// Neighbouring level-10 sections around [anchorParaId], nearest first
  /// (anchor itself, then ±1, ±2, ±3). Used to find the section that
  /// actually quotes a verse when editions number sections differently.
  static Future<List<int>> _l10Neighbors(
    dynamic db,
    String bookId,
    int anchorParaId,
  ) async {
    const radius = 3;
    final self = await _l10AtOrBefore(db, bookId, anchorParaId);
    final base = self?.paraId ?? anchorParaId;
    var prev = <int>[];
    var next = <int>[];
    try {
      final prevRows = await db
          .customSelect(
            'SELECT para_id FROM headings '
            'WHERE book_id = ? AND para_id < ? AND level = 10 '
            'ORDER BY para_id DESC LIMIT $radius',
            variables: [Variable.withString(bookId), Variable.withInt(base)],
          )
          .get();
      prev = [for (final r in prevRows) r.data['para_id'] as int];
    } catch (_) {}
    try {
      final nextRows = await db
          .customSelect(
            'SELECT para_id FROM headings '
            'WHERE book_id = ? AND para_id > ? AND level = 10 '
            'ORDER BY para_id ASC LIMIT $radius',
            variables: [Variable.withString(bookId), Variable.withInt(base)],
          )
          .get();
      next = [for (final r in nextRows) r.data['para_id'] as int];
    } catch (_) {}
    final out = <int>[base];
    for (var i = 0; i < radius; i++) {
      if (i < prev.length) out.add(prev[i]);
      if (i < next.length) out.add(next[i]);
    }
    return out.toSet().toList();
  }

  /// Opening lines of the section starting at [sectionStartPara], as the
  /// raw text window in which a verse quote is looked for. Bounded by the
  /// next level-10 marker so a neighbour's quote can't leak in and win.
  static Future<String> _sectionQuoteWindow(
    dynamic db,
    String bookId,
    int sectionStartPara,
  ) async {
    try {
      final next = await _nextL10After(db, bookId, sectionStartPara);
      final rangeSql = next != null
          ? 'AND para_id >= ? AND para_id < ?'
          : 'AND para_id >= ?';
      final rangeVars = next != null
          ? [Variable.withInt(sectionStartPara), Variable.withInt(next)]
          : [Variable.withInt(sectionStartPara)];
      final rows = await db
          .customSelect(
            'SELECT pali FROM sentences '
            'WHERE book_id = ? $rangeSql '
            'ORDER BY para_id, line_id LIMIT 8',
            variables: [Variable.withString(bookId), ...rangeVars],
          )
          .get();
      return rows
          .map((r) => (r.data['pali'] as String?) ?? '')
          .where((t) => t.trim().isNotEmpty)
          .join('\n');
    } catch (_) {
      return '';
    }
  }

  /// Re-anchor a number-matched commentary section to the neighbour whose
  /// opening lines quote [verseText]. Returns null when nothing quotes
  /// the verse well enough — the caller then keeps the number anchor.
  static Future<({int paraId, String? title, String? scId})?>
  _adjustAnchorByQuote(
    dynamic db,
    String bookId,
    int anchorParaId,
    String? verseText,
  ) async {
    if (verseText == null || verseText.trim().isEmpty) return null;
    final key = quoteMatchKey(verseText);
    if (key.length < quoteMatchMinKeyLen) return null;
    final cands = await _l10Neighbors(db, bookId, anchorParaId);
    var bestPara = -1;
    var bestScore = 0;
    for (final c in cands) {
      final window = await _sectionQuoteWindow(db, bookId, c);
      if (window.isEmpty) continue;
      final s = quoteMatchScore(key, window);
      if (s > bestScore) {
        bestScore = s;
        bestPara = c;
      }
    }
    if (bestPara < 0 || bestScore < quoteMatchThreshold) return null;
    if (bestPara == anchorParaId) {
      return _l10AtOrBefore(db, bookId, anchorParaId);
    }
    return _l10AtOrBefore(db, bookId, bestPara);
  }

  static Future<_CommentaryBlock?> _fetchRange(
    WidgetRef ref,
    dynamic db,
    String bookId,
    int sectionStart,
    int sectionEndExclusive,
    String type,
    String? headingTitle,
    List<String> enabledLangs, {
    String? headingScId,
  }) async {
    final rangeSql = 'AND para_id >= ? AND para_id < ?';
    final rangeVars = [
      Variable.withInt(sectionStart),
      Variable.withInt(sectionEndExclusive),
    ];

    final sentenceRows = await db
        .customSelect(
          'SELECT para_id, line_id, pali FROM sentences '
          'WHERE book_id = ? $rangeSql ORDER BY para_id, line_id',
          variables: [Variable.withString(bookId), ...rangeVars],
        )
        .get();
    if (sentenceRows.isEmpty) return null;

    var paraMin = sentenceRows.first.data['para_id'] as int;
    var paraMax = paraMin;
    for (final r in sentenceRows) {
      final p = r.data['para_id'] as int;
      if (p < paraMin) paraMin = p;
      if (p > paraMax) paraMax = p;
    }

    final transByLang = <String, Map<int, Map<int, String>>>{};
    for (final lang in enabledLangs) {
      try {
        if (TranslationFilenameParser.isNissaya(lang)) {
          final filename = TranslationFilenameParser.build(lang);
          final ndb = await ref.read(
            nissayaDbByFilenameProvider(filename).future,
          );
          if (ndb == null) continue;
          final rows = await ndb
              .customSelect(
                'SELECT para_id, line_id, content FROM sentences '
                'WHERE book_id = ? AND para_id >= ? AND para_id <= ? '
                'ORDER BY para_id, line_id',
                variables: [
                  Variable.withString(bookId),
                  Variable.withInt(paraMin),
                  Variable.withInt(paraMax),
                ],
              )
              .get();
          final m = <int, Map<int, String>>{};
          for (final r in rows) {
            final text = _formatNissaya(r.data['content'] as String?);
            if (text.isEmpty) continue;
            m.putIfAbsent(
              r.data['para_id'] as int,
              () => {},
            )[r.data['line_id'] as int] = text;
          }
          if (m.isNotEmpty) transByLang[lang] = m;
        } else {
          final TranslationDatabase? tdb = await ref.read(
            translationDbProvider(lang).future,
          );
          if (tdb == null) continue;
          final rows = await tdb
              .customSelect(
                'SELECT para_id, line_id, translation FROM sentences '
                'WHERE book_id = ? AND para_id >= ? AND para_id <= ? '
                'ORDER BY para_id, line_id',
                variables: [
                  Variable.withString(bookId),
                  Variable.withInt(paraMin),
                  Variable.withInt(paraMax),
                ],
              )
              .get();
          final m = <int, Map<int, String>>{};
          for (final r in rows) {
            final text = r.data['translation'] as String?;
            if (text == null || text.isEmpty) continue;
            m.putIfAbsent(
              r.data['para_id'] as int,
              () => {},
            )[r.data['line_id'] as int] = text;
          }
          if (m.isNotEmpty) transByLang[lang] = m;
        }
      } catch (_) {}
    }

    final bookRow = await db
        .customSelect(
          'SELECT book_name FROM books WHERE book_id = ? LIMIT 1',
          variables: [Variable.withString(bookId)],
        )
        .get();
    final bookName = bookRow.isNotEmpty
        ? (bookRow.first.data['book_name'] as String? ?? bookId)
        : bookId;

    final lines = <_CopyLine>[];
    for (final r in sentenceRows) {
      final p = r.data['para_id'] as int;
      final l = r.data['line_id'] as int;
      final trans = <String, String>{};
      for (final e in transByLang.entries) {
        final t = e.value[p]?[l];
        if (t != null) trans[e.key] = t;
      }
      lines.add(
        _CopyLine(
          paraId: p,
          lineId: l,
          pali: (r.data['pali'] as String?) ?? '',
          translations: trans,
        ),
      );
    }

    return _CommentaryBlock(
      bookId: bookId,
      bookName: bookName,
      type: type,
      typeLabel: _typeLabel(type),
      headingTitle: headingTitle,
      headingScId: headingScId,
      lines: lines,
    );
  }

  /// The passage link appended to copied text, or '' when the user turned
  /// it off in Settings.
  static String _sectionLink(
    bool enabled, {
    required String lang,
    required String bookId,
    required ParagraphHeading? heading,
    required int paraId,
  }) {
    if (!enabled) return '';
    final title = heading?.title.trim() ?? '';
    final slug = title.isNotEmpty
        ? ReaderCopyService.headingSlug(title, heading!.paraId)
        : null;
    return ReaderCopyService.buildShareUrl(
      lang: lang.trim().isNotEmpty ? lang : 'en',
      bookId: bookId,
      slug: slug,
      paraId: paraId,
    );
  }

  /// Returns how the output was delivered (full styled copy, plain text
  /// after Android's size limit stripped the styling, or share sheet).
  static Future<_CopyOutcome> _copyMain({
    required String bookId,
    required String bookName,
    required ParagraphHeading? mainHeading,
    required List<_CopyPara> paras,
    required CopyScope scope,
    required String citation,
    required String link,
    required Set<String> enabledLangs,
    required Script script,
    required Color paliColor,
    required Color transColor,
  }) async {
    final plain = StringBuffer();
    final html = StringBuffer(
      '<div style="color:${_toCss(transColor)};font-family:Georgia,serif;font-size:16px;line-height:1.6;">',
    );
    // Georgia has no Indic glyphs: Pāli lines need a script-appropriate
    // stack or pasted Sinhala/Myanmar/Thai etc. breaks shaping in
    // Word/Docs (dotted circles). See _paliFontStack.
    final paliStyle =
        'color:${_toCss(paliColor)};font-family:${_paliFontStack(script)};font-size:16px;font-weight:400;';

    plain.writeln('$bookName ($bookId)');
    html.writeln(
      '<h2 style="margin:0 0 4px 0;">${_escape(bookName)} (${_escape(bookId)})</h2>',
    );
    final headTitle = (mainHeading?.title ?? '').trim();
    if (headTitle.isNotEmpty || (mainHeading?.scId ?? '').trim().isNotEmpty) {
      final label = _headingLabel(mainHeading?.scId, headTitle);
      plain.writeln(label);
      html.writeln('<h3 style="margin:0 0 8px 0;">${_escape(label)}</h3>');
    }
    plain.writeln();

    _appendCopyParas(
      plain,
      html,
      paras,
      scope,
      enabledLangs,
      script,
      paliStyle,
      skipFirstHeading: headTitle.isNotEmpty,
    );

    if (citation.isNotEmpty) {
      plain.writeln();
      plain.writeln(citation);
      html.writeln(
        '<p style="margin-top:12px;color:#888;font-style:italic;font-size:13px;">${_escape(citation)}</p>',
      );
    }
    if (link.isNotEmpty) {
      plain.writeln();
      plain.writeln(link);
      html.writeln(
        '<p style="margin-top:12px;font-size:13px;">'
        '<a href="${_escape(link)}">${_escape(link)}</a></p>',
      );
    }
    html.writeln('</div>');
    return _writeClipboard(
      plainText: plain.toString().trim(),
      htmlBody: html.toString(),
      shareSubject: '$bookName ($bookId)',
      bookId: bookId,
    );
  }

  static Future<_CopyOutcome> _copyWithCommentaries({
    required String bookId,
    required String bookName,
    required ParagraphHeading mainHeading,
    required List<_CopyPara> paras,
    required List<_CommentaryBlock> commentaries,
    required CopyScope scope,
    required String citation,
    required String link,
    required Set<String> enabledLangs,
    required Script script,
    required Color paliColor,
    required Color transColor,
  }) async {
    final plain = StringBuffer();
    final html = StringBuffer(
      '<div style="color:${_toCss(transColor)};font-family:Georgia,serif;font-size:16px;line-height:1.6;">',
    );
    // Georgia has no Indic glyphs: Pāli lines need a script-appropriate
    // stack or pasted Sinhala/Myanmar/Thai etc. breaks shaping in
    // Word/Docs (dotted circles). See _paliFontStack.
    final paliStyle =
        'color:${_toCss(paliColor)};font-family:${_paliFontStack(script)};font-size:16px;font-weight:400;';

    plain.writeln('# $bookName ($bookId)');
    html.writeln(
      '<h2 style="margin:0 0 4px 0;">${_escape(bookName)} (${_escape(bookId)})</h2>',
    );
    final headTitle = mainHeading.title.trim();
    if (headTitle.isNotEmpty || (mainHeading.scId ?? '').trim().isNotEmpty) {
      final label = _headingLabel(mainHeading.scId, headTitle);
      plain.writeln('## $label');
      html.writeln('<h3 style="margin:0 0 8px 0;">${_escape(label)}</h3>');
    }
    plain.writeln();
    plain.writeln('---');
    plain.writeln();
    html.writeln('<hr/>');

    _appendCopyParas(
      plain,
      html,
      paras,
      scope,
      enabledLangs,
      script,
      paliStyle,
      skipFirstHeading: headTitle.isNotEmpty,
    );

    for (var i = 0; i < commentaries.length; i++) {
      final c = commentaries[i];
      final label = _commentaryLabel(c, index: i + 1);
      plain.writeln();
      plain.writeln('---');
      plain.writeln();
      plain.writeln(label);
      plain.writeln();
      html.writeln(
        '<br/><hr/><h3 style="margin:12px 0 8px 0;">${_escape(label)}</h3>',
      );
      var prevPara = -1;
      for (final line in c.lines) {
        if (line.paraId != prevPara) {
          prevPara = line.paraId;
          if (line.paraId != c.lines.first.paraId) {
            plain.writeln();
            html.writeln('<br/>');
          }
        }
        if (scope != CopyScope.translation) {
          final pali = line.pali.trim();
          if (pali.isNotEmpty) {
            final converted = _cleanForClipboard(
              convertPaliToScriptPreservingHtml(pali, script),
            );
            plain.writeln(_stripTags(converted));
            html.writeln(
              '<p style="${paliStyle}margin:0 0 4px 0;"><i>${_htmlFromTaggedText(converted)}</i></p>',
            );
          }
        }
        if (scope != CopyScope.pali) {
          final entries = enabledLangs.isNotEmpty
              ? line.translations.entries.where(
                  (e) => enabledLangs.contains(e.key),
                )
              : line.translations.entries;
          for (final e in entries) {
            final text = e.value.trim();
            if (text.isEmpty) continue;
            plain.writeln(_stripTags(text));
            html.writeln(
              '<p style="margin:0 0 2px 0;padding-left:16px;">${_htmlFromTaggedText(text)}</p>',
            );
          }
        }
      }
    }

    if (citation.isNotEmpty) {
      plain.writeln();
      plain.writeln('---');
      plain.writeln(citation);
      html.writeln(
        '<p style="margin-top:12px;color:#888;font-style:italic;font-size:13px;">${_escape(citation)}</p>',
      );
    }
    if (link.isNotEmpty) {
      plain.writeln();
      plain.writeln(link);
      html.writeln(
        '<p style="margin-top:12px;font-size:13px;">'
        '<a href="${_escape(link)}">${_escape(link)}</a></p>',
      );
    }
    html.writeln('</div>');
    return _writeClipboard(
      plainText: plain.toString().trim(),
      htmlBody: html.toString(),
      shareSubject: '$bookName ($bookId)',
      bookId: bookId,
    );
  }

  static void _appendCopyParas(
    StringBuffer plain,
    StringBuffer html,
    List<_CopyPara> paras,
    CopyScope scope,
    Set<String> enabledLangs,
    Script script,
    String paliStyle, {
    bool skipFirstHeading = false,
  }) {
    for (int pi = 0; pi < paras.length; pi++) {
      final para = paras[pi];
      final title = (para.headingTitle ?? '').trim();
      final label = _headingLabel(para.headingScId, title);
      final isFirst = pi == 0;
      if (title.isNotEmpty && !(isFirst && skipFirstHeading)) {
        plain.writeln();
        plain.writeln('### $label');
        plain.writeln();
        html.writeln('<h4 style="margin:8px 0;">${_escape(label)}</h4>');
      }
      for (final line in para.lines) {
        if (scope != CopyScope.translation) {
          final pali = line.pali.trim();
          if (pali.isNotEmpty) {
            final converted = _cleanForClipboard(
              convertPaliToScriptPreservingHtml(pali, script),
            );
            plain.writeln(_stripTags(converted));
            html.writeln(
              '<p style="${paliStyle}margin:0 0 4px 0;"><i>${_htmlFromTaggedText(converted)}</i></p>',
            );
          }
        }
        if (scope != CopyScope.pali) {
          final entries = enabledLangs.isNotEmpty
              ? line.translations.entries.where(
                  (e) => enabledLangs.contains(e.key),
                )
              : line.translations.entries;
          for (final e in entries) {
            final text = e.value.trim();
            if (text.isEmpty) continue;
            plain.writeln(_stripTags(text));
            html.writeln(
              '<p style="margin:0 0 2px 0;padding-left:16px;">${_htmlFromTaggedText(text)}</p>',
            );
          }
        }
      }
      if (pi < paras.length - 1) {
        plain.writeln();
        html.writeln('<br/>');
      }
    }
  }

  /// The pages the copied text starts on. The database marks a page only on
  /// the line where it starts, so the mark is usually before the range. Title
  /// lines are skipped: a new page is marked on the text under the title.
  static Future<Map<String, String>> _startPages(
    EpitakaDatabase db,
    String bookId,
    List<_CopyPara> paras,
  ) async {
    final text = paras
        .expand((p) => p.lines.map((line) => (para: p, line: line)))
        .where((e) {
          final title = e.para.headingTitle;
          final level = e.para.headingLevel;
          if (e.line.pali.trim().isEmpty) return false;
          // Level 10 is a paragraph number, not a title.
          if (title == null || level == null || level >= 10) return true;
          return !isTitleLine(e.line.pali, title);
        })
        .firstOrNull;
    if (text == null) return _firstPages(paras);

    const columns = {
      'vri': 'vripage',
      'pts': 'ptspage',
      'thai': 'thaipage',
      'my': 'mypage',
    };
    final marks = [
      for (final e in columns.entries)
        '(SELECT ${e.value} FROM sentences WHERE book_id = ?1 '
            "AND ${e.value} != '' AND (para_id, line_id) <= (?2, ?3) "
            'ORDER BY para_id DESC, line_id DESC LIMIT 1) AS ${e.key}',
    ].join(', ');
    final row = await db
        .customSelect(
          'SELECT $marks',
          variables: [
            Variable.withString(bookId),
            Variable.withInt(text.line.paraId),
            Variable.withInt(text.line.lineId),
          ],
        )
        .getSingle();
    return {
      ..._firstPages(paras),
      for (final key in columns.keys)
        if ((row.data[key] as String?)?.isNotEmpty ?? false)
          key: row.data[key] as String,
    };
  }

  static Map<String, String> _firstPages(List<_CopyPara> paras) {
    if (paras.isEmpty) return const {};
    if (paras.first.pageNumbers.values.any((v) => v.trim().isNotEmpty)) {
      return paras.first.pageNumbers;
    }
    for (final p in paras) {
      if (p.pageNumbers.values.any((v) => v.trim().isNotEmpty)) {
        return p.pageNumbers;
      }
    }
    final pageMap = <String, String>{};
    try {
      final asParagraphs = paras
          .map(
            (p) => ParagraphData(
              paraId: p.paraId,
              pageNumbers: p.pageNumbers,
              pageNumber: p.pageNumbers.values.firstOrNull,
            ),
          )
          .toList();
      return firstAvailablePageNumbers(asParagraphs);
    } catch (_) {
      return pageMap;
    }
  }

  static String _commentaryLabel(_CommentaryBlock c, {required int index}) {
    final title = (c.headingTitle ?? '').trim();
    final id = c.bookId.trim();
    var name = c.bookName.trim().isEmpty ? id : c.bookName.trim();
    // Show every book's own id next to its name (mūla, aṭṭhakathā, ṭīkā).
    if (id.isNotEmpty && id != name) name = '$name ($id)';
    final typeSuffix = c.typeLabel.trim().isEmpty
        ? ''
        : ' (${c.typeLabel.trim()})';
    final heading = _headingLabel(c.headingScId, title);
    if (heading.isNotEmpty) {
      return '## Commentary $index: $name$typeSuffix — $heading';
    }
    return '## Commentary $index: $name$typeSuffix';
  }

  /// A heading line with its `sc_id` (SuttaCentral code) shown first, when
  /// present: `an1.1-10 — 1. Rūpādivaggo`.
  static String _headingLabel(String? scId, String title) {
    final id = (scId ?? '').trim();
    final t = title.trim();
    if (id.isEmpty) return t;
    if (t.isEmpty) return id;
    return '$id — $t';
  }

  static String _typeLabel(String type) {
    switch (type) {
      case 'mula':
        return 'Mūla';
      case 'attha':
        return 'Aṭṭhakathā';
      case 'tika':
        return 'Ṭīkā';
      default:
        return type == 'other' ? '' : type;
    }
  }

  static String _formatNissaya(String? content) {
    if (content == null || content.isEmpty) return '';
    final trimmed = content.trim();
    if (!trimmed.startsWith('[')) return content;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! List) return content;
      final parts = <String>[];
      for (final item in decoded) {
        if (item is Map) {
          final pali = (item['pali'] as String?) ?? '';
          final meaning = (item['meaning'] as String?) ?? '';
          if (pali.isEmpty && meaning.isEmpty) continue;
          if (meaning.isEmpty) {
            parts.add(pali);
          } else {
            parts.add('$pali: $meaning');
          }
        } else {
          parts.add(item.toString());
        }
      }
      return parts.join(' | ');
    } catch (_) {
      return content;
    }
  }

  /// Only Android funnels the clipboard through a ~1MB binder transaction
  /// that truncates large payloads. Other platforms copy without size caps,
  /// so they always get the full styled content.
  static bool get _sizeCapped =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static String _copiedMessage(_CopyOutcome outcome, String what) {
    switch (outcome) {
      case _CopyOutcome.full:
        return '$what copied';
      case _CopyOutcome.strippedToPlain:
        return '$what copied as plain text — too large for styled copy on Android';
      case _CopyOutcome.shared:
        return '$what too large for the Android clipboard — opened share instead';
    }
  }

  /// Writes to the clipboard. On Android content up to 20k chars goes as
  /// styled copy and anything bigger goes to the share sheet as a file;
  /// other platforms always get the full styled copy with no stripping.
  static Future<_CopyOutcome> _writeClipboard({
    required String plainText,
    required String htmlBody,
    required String shareSubject,
    required String bookId,
  }) async {
    if (plainText.isEmpty) return _CopyOutcome.full;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.linux) {
      try {
        await Clipboard.setData(ClipboardData(text: plainText));
      } catch (_) {}
      return _CopyOutcome.full;
    }
    if (_sizeCapped && plainText.length > _plainCopyMaxChars) {
      await _shareFile(text: plainText, bookId: bookId, subject: shareSubject);
      return _CopyOutcome.shared;
    }
    final useRich = !_sizeCapped || plainText.length <= _richCopyMaxChars;
    if (useRich) {
      final htmlDoc =
          '<!DOCTYPE html>\n<html>\n<head><meta charset="utf-8">'
          '<meta name="generator" content="ePitaka"></head>\n<body>\n$htmlBody\n</body>\n</html>';
      try {
        await FlutterClipboard.copyRichText(text: plainText, html: htmlDoc);
        return _CopyOutcome.full;
      } catch (_) {}
    }
    try {
      await Clipboard.setData(ClipboardData(text: plainText));
      return useRich ? _CopyOutcome.full : _CopyOutcome.strippedToPlain;
    } catch (_) {
      await _shareFile(text: plainText, bookId: bookId, subject: shareSubject);
      return _CopyOutcome.shared;
    }
  }

  /// Shares over-cap content as a `.md` file. Sharing the text inline would
  /// hit the same ~1MB binder ceiling as the clipboard; a content-URI file
  /// has no size limit, so the full text always arrives intact.
  static Future<void> _shareFile({
    required String text,
    required String bookId,
    required String subject,
  }) async {
    try {
      final dir = await getTemporaryDirectory();
      final safe = bookId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final file = File(p.join(dir.path, 'epitaka_$safe.md'));
      await file.writeAsString(text);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'text/markdown')],
          subject: subject,
          text: '$subject — exported from ePitaka',
        ),
      );
      return;
    } catch (_) {}
    try {
      await SharePlus.instance.share(ShareParams(text: text, subject: subject));
    } catch (_) {
      try {
        await Clipboard.setData(ClipboardData(text: text));
      } catch (_) {}
    }
  }

  static void _snack(BuildContext context, String message) {
    try {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {}
  }

  /// Strip invisible hyphenation points before writing to the clipboard.
  ///
  /// Defensive: a U+00AD soft hyphen sitting inside a non-Roman grapheme
  /// cluster (e.g. between a Sinhala vowel sign and the next consonant)
  /// breaks shaping in other apps (dotted circles), while Flutter renders
  /// through it so the corruption goes unnoticed in-app. U+200D (ZWJ) is
  /// NOT stripped: Sinhala yansaya/rakāra need it.
  static String _cleanForClipboard(String s) =>
      s.replaceAll('\u00AD', '').replaceAll('\u200B', '');

  /// CSS font stack for Pāli clipboard HTML in [script].
  ///
  /// The body uses Georgia, which has no Indic glyphs — pasting Sinhala /
  /// Myanmar / Thai etc. with that family breaks shaping in Word/Docs.
  /// Each stack names a Noto/Pyidaungsu font first, then the OS system
  /// fonts that carry the script on Windows/macOS/iOS/Android.
  static String _paliFontStack(Script script) {
    switch (script) {
      case Script.sinhala:
        return "'Noto Sans Sinhala','Nirmala UI','Iskoola Pota','Sinhala Sangam MN',sans-serif";
      case Script.devanagari:
        return "'Noto Sans Devanagari','Nirmala UI','Mangal','Devanagari Sangam MN',sans-serif";
      case Script.myanmar:
        return "'Pyidaungsu','Myanmar Text','Noto Sans Myanmar','Myanmar Sangam MN',sans-serif";
      case Script.thai:
        return "'Noto Sans Thai','Leelawadee UI','Thonburi',sans-serif";
      case Script.laos:
        return "'Noto Sans Lao','Lao UI','Saysettha OT',sans-serif";
      case Script.khmer:
        return "'Noto Sans Khmer','Khmer UI','Khmer Sangam MN',sans-serif";
      case Script.bengali:
        return "'Noto Sans Bengali','Nirmala UI','Vrinda',sans-serif";
      case Script.gurmukhi:
        return "'Noto Sans Gurmukhi','Nirmala UI','Raavi',sans-serif";
      case Script.gujarati:
        return "'Noto Sans Gujarati','Nirmala UI','Shruti',sans-serif";
      case Script.telugu:
        return "'Noto Sans Telugu','Nirmala UI','Gautami',sans-serif";
      case Script.kannada:
        return "'Noto Sans Kannada','Nirmala UI','Tunga',sans-serif";
      case Script.malayalam:
        return "'Noto Sans Malayalam','Nirmala UI','Kartika',sans-serif";
      case Script.tamil:
        return "'Noto Sans Tamil','Nirmala UI','Latha',sans-serif";
      case Script.korean:
        return "'Noto Sans KR','Malgun Gothic','Apple SD Gothic Neo',sans-serif";
      case Script.taitham:
        return "'Noto Sans Tai Tham','Leelawadee UI',sans-serif";
      case Script.brahmi:
        return "'Noto Sans Brahmi',sans-serif";
      case Script.tibetan:
        return "'Noto Serif Tibetan','Noto Sans Tibetan','Microsoft Himalaya',sans-serif";
      case Script.cyrillic:
      case Script.roman:
        return 'Georgia,serif';
    }
  }

  static String _toCss(Color c) {
    final r = (c.r * 255).round().toRadixString(16).padLeft(2, '0');
    final g = (c.g * 255).round().toRadixString(16).padLeft(2, '0');
    final b = (c.b * 255).round().toRadixString(16).padLeft(2, '0');
    return '#$r$g$b';
  }

  static String _escape(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  static String _stripTags(String s) => s
      .replaceAll('<br>', '\n')
      .replaceAll('<br/>', '\n')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('\u00AD', '')
      .replaceAll('\u200B', '')
      .split('\n')
      .map((line) => line.replaceAll(RegExp(r'\s+'), ' ').trim())
      .where((line) => line.isNotEmpty)
      .join('\n');

  static String _htmlFromTaggedText(String text) {
    String result = text
        .replaceAll('<br>', '<br/>')
        .replaceAllMapped(
          RegExp(r'<b>(.*?)</b>', caseSensitive: false, dotAll: true),
          (m) => '<strong>${m[1]}</strong>',
        )
        .replaceAllMapped(
          RegExp(r'<i>(.*?)</i>', caseSensitive: false, dotAll: true),
          (m) => '<em>${m[1]}</em>',
        )
        .replaceAllMapped(
          RegExp(r'<u>(.*?)</u>', caseSensitive: false, dotAll: true),
          (m) => '<u>${m[1]}</u>',
        );
    result = result.replaceAllMapped(RegExp(r'[^<>]+'), (m) => _escape(m[0]!));
    return result;
  }
}
