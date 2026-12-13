import 'package:epitaka/core/providers/settings_provider.dart';
import 'package:epitaka/features/fonts/models/custom_font.dart';
import 'package:flutter/material.dart' show Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  _clearTests();
  _missingTests();

  group('CustomFont', () {
    const font = CustomFont(
      id: '0123456789abcdef',
      name: 'My Pali Font',
      extension: '.ttf',
    );

    test('round-trips through JSON', () {
      final restored = CustomFont.tryFromJson(font.toJson());
      expect(restored, isNotNull);
      expect(restored!.id, '0123456789abcdef');
      expect(restored.name, 'My Pali Font');
      expect(restored.extension, '.ttf');
      expect(restored.familyName, 'ufont_0123456789abcdef');
    });

    test('reads a record saved with the old script list', () {
      final restored = CustomFont.tryFromJson({
        'id': 'fedcba9876543210',
        'name': 'X',
        'scripts': ['roman', 'klingon'],
        'extension': '.otf',
      });
      expect(restored!.id, 'fedcba9876543210');
      expect(restored.extension, '.otf');
    });

    test('malformed records yield null, not a throw', () {
      final good = font.toJson();
      expect(CustomFont.tryFromJson({...good}..remove('id')), isNull);
      expect(CustomFont.tryFromJson({...good}..remove('name')), isNull);
      expect(CustomFont.tryFromJson({...good}..remove('extension')), isNull);
      expect(CustomFont.tryFromJson({...good, 'id': 5}), isNull);
      expect(CustomFont.tryFromJson({...good, 'extension': '../ttf'}), isNull);
      expect(CustomFont.tryFromJson({}), isNull);
    });

    test('an id that is not a content hash is refused', () {
      final good = font.toJson();
      // Each of these would put the stored file somewhere else.
      for (final id in [
        '/../../etc/x',
        '../0123456789abcd',
        'ABCDEF0123456789',
        '0123456789abcde',
        '0123456789abcdef0',
      ]) {
        expect(CustomFont.tryFromJson({...good, 'id': id}), isNull, reason: id);
      }
    });
  });

  group('ReadingFontFamily custom variant', () {
    test('adapts to a ReadingFontFamily and resolves to its family', () {
      final family = ReadingFontFamily.custom('abc', 'My Font');
      expect(family.code, 'cf:abc');
      expect(family.label, 'My Font');
      expect(family.customId, 'abc');
      expect(family.isCustomFont, isTrue);
      expect(family.isGoogleFont, isFalse);
      expect(family.fontFamily, 'ufont_abc');
    });

    test('round-trips through fromCode', () {
      final family = ReadingFontFamily.fromCode('cf:abc');
      expect(family.code, 'cf:abc');
      expect(family.customId, 'abc');
      expect(family.isCustomFont, isTrue);
      expect(family.fontFamily, 'ufont_abc');
    });

    test('persists through LanguageTypography JSON', () {
      final typography = const LanguageTypography().copyWith(
        fontFamily: ReadingFontFamily.custom('abc', 'My Font'),
      );
      final restored = LanguageTypography.fromJson(typography.toJson());
      expect(restored.fontFamily.code, 'cf:abc');
      expect(restored.fontFamily.fontFamily, 'ufont_abc');
      // Equality compares codes only, so the label needs its own check.
      expect(restored.fontFamily.label, 'My Font');
      expect(restored, typography);
    });
  });

  group('toTextStyle with a custom font', () {
    final custom = ReadingFontFamily.custom('abc', 'My Font');
    final typography = const LanguageTypography().copyWith(fontFamily: custom);

    test('draws in the imported family with the language serif behind it', () {
      final style = typography.toTextStyle(
        fallbackColor: const Color(0xFF000000),
        langCode: 'en',
      );
      expect(style.fontFamily, 'ufont_abc');
      expect(style.fontFamilyFallback, ['NotoSerif']);
    });

    test('a Hindi translation falls back to the bundled Devanagari serif', () {
      final style = typography.toTextStyle(
        fallbackColor: const Color(0xFF000000),
        langCode: 'hi',
      );
      expect(style.fontFamily, 'ufont_abc');
      expect(style.fontFamilyFallback, ['NotoSerifDevanagari']);
    });
  });
}

void _clearTests() {
  group('clearCustomFontFamily', () {
    test('puts every card on the removed font back on Serif', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = SettingsNotifier(null)..init(prefs);
      await Future<void>.delayed(Duration.zero);
      final removed = ReadingFontFamily.custom('abc', 'My Font');
      final kept = ReadingFontFamily.custom('def', 'Other Font');
      final typo = settings.state.typography;
      await settings.setPaliTypography(typo.pali.copyWith(fontFamily: removed));
      await settings.setLanguageTypography(
        'en',
        typo.typographyFor('en').copyWith(fontFamily: removed),
      );
      await settings.setLanguageTypography(
        'hi',
        typo.typographyFor('hi').copyWith(fontFamily: kept),
      );

      await settings.clearCustomFontFamily('abc');

      final after = settings.state.typography;
      expect(after.pali.fontFamily, ReadingFontFamily.serif);
      expect(after.typographyFor('en').fontFamily, ReadingFontFamily.serif);
      expect(after.typographyFor('hi').fontFamily, kept);

      // The reset is saved, not only held in memory.
      final next = SettingsNotifier(null)..init(prefs);
      await Future<void>.delayed(Duration.zero);
      expect(next.state.typography.pali.fontFamily, ReadingFontFamily.serif);
      expect(
        next.state.typography.typographyFor('en').fontFamily,
        ReadingFontFamily.serif,
      );
    });
  });
}

void _missingTests() {
  group('clearMissingCustomFonts', () {
    test('resets only cards whose imported font has no record', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = SettingsNotifier(null)..init(prefs);
      await Future<void>.delayed(Duration.zero);
      final gone = ReadingFontFamily.custom('aaaaaaaaaaaaaaaa', 'Gone Font');
      final stored = ReadingFontFamily.custom('bbbbbbbbbbbbbbbb', 'Kept Font');
      final typo = settings.state.typography;
      await settings.setPaliTypography(typo.pali.copyWith(fontFamily: stored));
      await settings.setLanguageTypography(
        'en',
        typo.typographyFor('en').copyWith(fontFamily: gone),
      );
      await settings.setLanguageTypography(
        'hi',
        typo.typographyFor('hi').copyWith(fontFamily: ReadingFontFamily.mono),
      );

      await settings.clearMissingCustomFonts({'bbbbbbbbbbbbbbbb'});

      final after = settings.state.typography;
      expect(after.pali.fontFamily, stored);
      expect(after.typographyFor('en').fontFamily, ReadingFontFamily.serif);
      expect(after.typographyFor('hi').fontFamily, ReadingFontFamily.mono);
    });
  });
}
