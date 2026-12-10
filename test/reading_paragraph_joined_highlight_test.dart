/// Regression: in side-by-side (joined) mode the reader draws each
/// translation language as ONE block joining every line's text. A highlight
/// anchored per line (the storage format) must still be handed to that block
/// and painted; previously only the heading slot (lineId -1) was passed, so
/// highlights made in side-by-side mode never appeared.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/core/providers/database_provider.dart';
import '../lib/core/providers/settings_provider.dart';
import '../lib/core/utils/app_localizations.dart';
import '../lib/core/utils/pali_script_converter.dart';
import '../lib/features/annotations/models/annotation.dart';
import '../lib/features/reader/providers/reader_provider.dart'
    show LineData, ParagraphData;
import '../lib/shared/widgets/reading_paragraph.dart';

void main() {
  final now = DateTime(2026, 1, 1);

  ParagraphData paragraph() => const ParagraphData(
    paraId: 1,
    lines: [
      LineData(
        lineId: 1,
        paliText: 'dhamma',
        normalizedText: '',
        translations: {'en': 'the teaching'},
      ),
      LineData(
        lineId: 2,
        paliText: 'saṅgha',
        normalizedText: '',
        translations: {'en': 'the community'},
      ),
    ],
  );

  Annotation highlightOnLine2() => Annotation(
    id: 'a1',
    type: AnnotationType.highlight,
    bookId: 'b',
    paraId: 1,
    lineId: 2,
    segment: 'translation',
    langCode: 'en',
    startOffset: 0,
    endOffset: 13,
    exactText: 'the community',
    prefixText: '',
    suffixText: '',
    color: HighlightColor.yellow,
    createdAt: now,
    updatedAt: now,
  );

  /// The text of the first painted span containing [needle], or null.
  String? paintedSpan(WidgetTester tester, String needle) {
    for (final w in tester.widgetList<Text>(find.byType(Text))) {
      final root = w.textSpan;
      if (root == null) continue;
      String? hit;
      void walk(InlineSpan span) {
        if (span is! TextSpan) return;
        final text = span.text;
        if (text != null &&
            text.contains(needle) &&
            span.style?.backgroundColor != null) {
          hit = text;
        }
        for (final child in span.children ?? const <InlineSpan>[]) {
          walk(child);
        }
      }

      walk(root);
      if (hit != null) return hit;
    }
    return null;
  }

  testWidgets('sideBySide: translation highlight paints in the joined block', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          translationDbProvider('en').overrideWith((ref) async => null),
          settingsProvider.overrideWith((ref) => SettingsNotifier(null)),
        ],
        child: MaterialApp(
          localizationsDelegates: const [AppLocalizationsDelegate()],
          supportedLocales: AppLocalizationsDelegate.supportedLocales,
          home: Scaffold(
            body: ReadingParagraph(
              paragraph: paragraph(),
              script: Script.roman,
              pageNumberingSystem: 'vri',
              displayMode: ParagraphDisplayMode.sideBySide,
              enabledLangCodes: const ['en'],
              annotations: [highlightOnLine2()],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(paintedSpan(tester, 'the community'), 'the community');
  });
}
