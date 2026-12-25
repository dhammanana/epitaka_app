// lib/features/reader/services/reader_ai_service.dart
//
// AI prompt construction for the reader, extracted from reader_screen.dart.
// The screen (and its context menu) should not know how to query the
// database or build a long prompt — it only stages one and opens Vīmaṃsā AI.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:drift/drift.dart' show Variable;

import '../../../core/providers/database_provider.dart';
import '../../../features/ai_qa/providers/ai_qa_provider.dart'
    show aiQaInitialPromptProvider;
import '../providers/reader_provider.dart';
import '../providers/reader_tabs_provider.dart';
import 'reader_copy_service.dart';

/// Builds and stages Vīmaṃsā AI prompts from reader context.
class ReaderAiService {
  ReaderAiService._();

  /// Stage a custom [prompt] into the AI QA screen and open it.
  static void stageCustomPrompt(
    BuildContext context,
    WidgetRef ref,
    String prompt,
  ) {
    ref.read(aiQaInitialPromptProvider.notifier).state = prompt;
    if (context.mounted) context.pushReplacement('/ai-qa');
  }

  /// Build an "Explain" prompt for [selectedText] with section context.
  static Future<String> buildExplainPrompt({
    required WidgetRef ref,
    required ReaderTabInfo activeTab,
    required String selectedText,
    required String bookName,
    int? currentParaId,
  }) async {
    String headingContext = '';
    if (currentParaId != null) {
      try {
        final db = await ref.read(epitakaDbProvider.future);
        final rows = await db
            .customSelect(
              'SELECT title FROM headings '
              'WHERE book_id = ? AND para_id <= ? AND level = 10 '
              'ORDER BY para_id DESC LIMIT 1',
              variables: [
                Variable.withString(activeTab.bookId),
                Variable.withInt(currentParaId),
              ],
            )
            .get();
        if (rows.isNotEmpty) {
          final title = rows.first.data['title'] as String?;
          if (title != null && title.isNotEmpty) {
            headingContext =
                'Section heading: "$title" (para_id=$currentParaId)\n';
          }
        }
      } catch (_) {
        // Silently ignore DB errors
      }
    }

    final paraIdStr = currentParaId != null ? ' at para_id=$currentParaId' : '';
    return 'Explain this passage from $bookName (${activeTab.bookId}).\n'
        '$headingContext'
        'Use the get_commentaries tool to fetch the relevant '
        'commentaries (Aṭṭhakathā and Ṭīkā) for this section$paraIdStr.\n\n'
        'Focus on explaining the selected text below, using the '
        'broader section context and commentaries as reference:\n\n'
        '$selectedText';
  }

  /// Stage an "Explain" prompt for [selectedText] and open Vīmaṃsā AI.
  static Future<void> stageExplainPrompt({
    required BuildContext context,
    required WidgetRef ref,
    required ReaderTabInfo activeTab,
    required String selectedText,
    required String bookName,
    int? currentParaId,
  }) async {
    final prompt = await buildExplainPrompt(
      ref: ref,
      activeTab: activeTab,
      selectedText: selectedText,
      bookName: bookName,
      currentParaId: currentParaId,
    );
    if (context.mounted) stageCustomPrompt(context, ref, prompt);
  }

  /// Lightweight section info for the AI ask sheet: the nearest heading at
  /// or before the current position. The sheet attaches this as a
  /// [HeadingAttachment] so Vīmaṃsā fetches the content via its tools —
  /// no large prompt text is built up-front (keeps sheet opens cheap).
  static ({String? title, int? paraId}) getCurrentSectionInfo({
    required ReaderDataState readerState,
    required ReaderTabInfo activeTab,
  }) {
    final paragraphs = readerState.paragraphs;
    final currentParaId = activeTab.currentParaId;
    if (paragraphs.isEmpty || currentParaId == null) {
      return (title: null, paraId: currentParaId);
    }
    for (int i = paragraphs.length - 1; i >= 0; i--) {
      final p = paragraphs[i];
      if (p.paraId <= currentParaId && p.heading != null) {
        return (title: p.heading!.title, paraId: p.paraId);
      }
    }
    return (title: null, paraId: currentParaId);
  }

  /// Short user-facing prompt used by the AI ask sheet's quick chips. The
  /// section itself travels as an attachment (see above), so this stays
  /// small — [headingTitle]/[bookName] are only naming hints.
  static String buildSectionQuestion({
    required String kind,
    required String bookName,
    String? headingTitle,
  }) {
    final where = headingTitle != null && headingTitle.isNotEmpty
        ? ' in "$headingTitle" ($bookName)'
        : ' in $bookName';
    switch (kind) {
      case 'explain':
        return 'Please explain this section$where in clear, simple terms. '
            'Unpack the key ideas and any difficult words or phrases.';
      case 'grammar':
        return 'Please analyze the Pāli grammar of this section$where. '
            'Explain the key words, cases, verb forms, and sentence '
            'structure.';
      case 'mindmap':
        return 'Please create a mindmap of this section$where as a '
            'hierarchical bullet outline I can visualize: central theme, '
            'main branches, and sub-points.';
      default:
        return 'Please summarize this section$where. '
            'Include the key teachings, main points, and structure.';
    }
  }

  /// Build a "Summarize chapter" prompt for the current section, or null
  /// when there is no content to summarize.
  static String? buildChapterSummaryPrompt({
    required ReaderTabInfo activeTab,
    required ReaderDataState readerState,
  }) {
    final paragraphs = readerState.paragraphs;
    if (paragraphs.isEmpty) return null;

    final bookName = readerState.bookName ?? activeTab.bookId;
    final currentParaId = activeTab.currentParaId;
    if (currentParaId == null) return null;

    int sectionStart = 0;
    String? headingTitle;
    for (int i = paragraphs.length - 1; i >= 0; i--) {
      final p = paragraphs[i];
      if (p.paraId <= currentParaId && p.heading != null) {
        sectionStart = i;
        headingTitle = p.heading!.title;
        break;
      }
    }

    int sectionEnd = paragraphs.length;
    for (int i = sectionStart + 1; i < paragraphs.length; i++) {
      if (paragraphs[i].heading != null) {
        sectionEnd = i;
        break;
      }
    }

    const int maxParagraphs = 150;
    if (sectionEnd - sectionStart > maxParagraphs) {
      sectionEnd = sectionStart + maxParagraphs;
    }

    final buf = StringBuffer();
    buf.writeln('Book: $bookName');
    if (headingTitle != null && headingTitle.isNotEmpty) {
      buf.writeln('Section: $headingTitle');
    }
    buf.writeln('');

    for (int i = sectionStart; i < sectionEnd; i++) {
      final para = paragraphs[i];
      for (final line in para.lines) {
        if (line.paliText != null && line.paliText!.trim().isNotEmpty) {
          buf.writeln(ReaderCopyService.stripTags(line.paliText!.trim()));
        }
        for (final entry in line.translations.entries) {
          if (entry.value.trim().isNotEmpty) {
            buf.writeln(ReaderCopyService.stripTags(entry.value.trim()));
          }
        }
      }
      if (i < sectionEnd - 1) buf.writeln();
    }

    final chapterText = buf.toString().trim();
    if (chapterText.isEmpty) return null;

    return 'Please summarize this chapter from $bookName. '
        'Include the key teachings, main points, and structure:\n\n$chapterText';
  }

  /// Stage a "Summarize chapter" prompt for the current section and open
  /// Vīmaṃsā AI.
  static void stageChapterSummaryPrompt({
    required BuildContext context,
    required WidgetRef ref,
    required ReaderTabInfo activeTab,
    required ReaderDataState readerState,
  }) {
    final prompt = buildChapterSummaryPrompt(
      activeTab: activeTab,
      readerState: readerState,
    );
    if (prompt == null) return;
    stageCustomPrompt(context, ref, prompt);
  }
}
