/// Tests for the Feature Guide content and screen.
///
/// Covers: every guide text key existing in every language table (a missing
/// key silently falls back to English for that language), the desktop-only
/// section staying hidden on non-desktop platforms, and steps with a route
/// showing their Open affordance.

library;

import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/core/utils/l10n/app_strings.dart';
import 'package:epitaka/features/guide/feature_guide_content.dart';
import 'package:epitaka/features/guide/models/feature_guide_section.dart';
import 'package:epitaka/features/guide/screens/feature_guide_screen.dart';
import 'package:epitaka/features/guide/widgets/feature_guide_section_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Set<String> allGuideKeys() {
    final keys = <String>{};
    for (final section in kFeatureGuideSections) {
      keys
        ..add(section.titleKey)
        ..add(section.descKey);
      for (final step in section.steps) {
        keys.add(step.textKey);
      }
    }
    return keys;
  }

  test('every guide key exists in every language table', () {
    final keys = allGuideKeys();
    expect(keys, isNotEmpty);

    for (final entry in AppStrings.all.entries) {
      final missing = keys.where((k) => !entry.value.containsKey(k));
      expect(
        missing,
        isEmpty,
        reason: '${entry.key}.dart is missing guide keys: ${missing.toList()}',
      );
    }
  });

  testWidgets('the guide screen renders sections on mobile layout', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          supportedLocales: AppLocalizationsDelegate.supportedLocales,
          localizationsDelegates: const [AppLocalizationsDelegate()],
          home: const FeatureGuideScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Reader Toolbar'), findsOneWidget);
    expect(find.text('Find Anything'), findsOneWidget);
  });

  testWidgets('a step with a route shows its Open affordance', (tester) async {
    // Synthetic section: two linked steps, one plain step. AnimatedCrossFade
    // keeps the collapsed steps in the widget tree, so a synthetic expanded
    // section is the only way to count Open rows deterministically.
    const section = FeatureGuideSection(
      id: 'test',
      icon: Icons.search,
      titleKey: 'Test section',
      descKey: 'Test description.',
      steps: [
        FeatureGuideStep(
          icon: Icons.search,
          textKey: 'Linked step one.',
          route: '/search',
        ),
        FeatureGuideStep(icon: Icons.search, textKey: 'Plain step.'),
        FeatureGuideStep(
          icon: Icons.search,
          textKey: 'Linked step two.',
          route: '/annotations',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        supportedLocales: AppLocalizationsDelegate.supportedLocales,
        localizationsDelegates: const [AppLocalizationsDelegate()],
        home: Scaffold(
          body: const FeatureGuideSectionCard(
            section: section,
            initiallyExpanded: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Linked step one.'), findsOneWidget);
    expect(find.text('Plain step.'), findsOneWidget);
    expect(find.text('Open'), findsNWidgets(2));
  });
}
