import 'package:epitaka/core/providers/settings_provider.dart';
import 'package:epitaka/core/utils/pali_script_converter.dart' show Script;
import 'package:epitaka/core/utils/pali_text_utils.dart';
import 'package:flutter_test/flutter_test.dart';

/// An imported font resolves like a Google font: it is the reading family for
/// every script, with the bundled script font left behind it for glyphs it
/// does not carry.
void main() {
  final custom = ReadingFontFamily.custom('abc', 'My Font');

  tearDown(() => setDownloadedPaliFonts(const {}));

  test('is the reading family for every script', () {
    for (final script in Script.values) {
      expect(paliReadingFontFamily(script, custom), 'ufont_abc');
    }
  });

  test('keeps the bundled script font behind it', () {
    expect(paliFontFallback(Script.sinhala, custom), ['NotoSansSinhala']);
    expect(paliFontFallback(Script.roman, custom), ['NotoSerif']);
    // Thai has no bundled font; the platform font handles it.
    expect(paliFontFallback(Script.thai, custom), isEmpty);
  });

  test('a downloaded catalog font still wins for its scripts', () {
    setDownloadedPaliFonts({Script.sinhala: 'gfont_catalog'});
    expect(
      paliReadingFontFamily(Script.sinhala, custom),
      'gfont_catalog',
    );
    expect(paliReadingFontFamily(Script.roman, custom), 'ufont_abc');
  });
}
