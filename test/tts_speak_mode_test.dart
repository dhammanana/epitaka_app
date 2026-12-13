import 'package:flutter_test/flutter_test.dart';

import 'package:epitaka/core/database/app_database.dart' show TtsReplacement;
import 'package:epitaka/core/providers/settings_provider.dart';
import 'package:epitaka/features/reader/providers/reader_provider.dart';
import 'package:epitaka/features/reader/providers/reader_tts_controller.dart';
import 'package:epitaka/features/reader/widgets/reader_tts_widgets.dart';
import 'package:epitaka/features/settings/providers/tts_provider.dart';

const _sinhalaRange = (0x0D80, 0x0DFF);

bool _isSinhala(String text) =>
    text.runes.any((r) => r >= _sinhalaRange.$1 && r <= _sinhalaRange.$2);

ParagraphData _para(int paraId, List<LineData> lines) =>
    ParagraphData(paraId: paraId, lines: lines);

LineData _line(
  int lineId, {
  String? pali,
  Map<String, String> translations = const {},
}) => LineData(
  lineId: lineId,
  paliText: pali,
  translations: translations,
  normalizedText: '',
);

void main() {
  group('paliToSinhalaForTts', () {
    test('converts Roman Pāli with diacritics to Sinhala', () {
      final out = ReaderTtsController.paliToSinhalaForTts('dhammo');
      // Sinhala ක-ෆ block: expect a Sinhala word, not Roman.
      expect(out, isNot('dhammo'));
      expect(out.runes.any((r) => r >= 0x0D80 && r <= 0x0DFF), isTrue);
    });

    test('strips HTML before converting', () {
      final out = ReaderTtsController.paliToSinhalaForTts(
        '<i>evaṃ</i> me sutaṃ',
      );
      expect(out.contains('<i>'), isFalse);
      expect(out.contains('e'), isFalse); // no Roman letters remain
      expect(out.runes.any((r) => r >= 0x0D80 && r <= 0x0DFF), isTrue);
    });

    test('handles already non-Roman Pāli (Myanmar) input', () {
      final out = ReaderTtsController.paliToSinhalaForTts('ဓမ္မ');
      expect(out.runes.any((r) => r >= 0x0D80 && r <= 0x0DFF), isTrue);
    });

    test('empty/whitespace input returns empty string', () {
      expect(ReaderTtsController.paliToSinhalaForTts(''), '');
      expect(ReaderTtsController.paliToSinhalaForTts('   '), '');
    });
  });

  group('buildTtsLines', () {
    final paragraphs = [
      _para(1, [
        _line(1, pali: 'dhammo', translations: {'en': 'the dhamma'}),
        _line(2, pali: 'sabbo', translations: {'en': 'all'}),
      ]),
    ];
    final emptyReplacements = <TtsReplacement>[];

    test('translation mode: only translation items with the lang', () {
      final lines = ReaderTtsController.buildTtsLines(
        paragraphs,
        langs: const ['en'],
        mode: TtsSpeakMode.translation,
        activeReplacements: emptyReplacements,
      );
      expect(lines.length, 2);
      expect(lines[0].text, 'the dhamma');
      expect(lines[0].language, 'en');
      expect(lines[1].text, 'all');
    });

    test('pali mode: only Sinhala-converted Pāli items with language si', () {
      final lines = ReaderTtsController.buildTtsLines(
        paragraphs,
        langs: const ['en'],
        mode: TtsSpeakMode.pali,
        activeReplacements: emptyReplacements,
      );
      expect(lines.length, 2);
      expect(lines[0].language, 'si');
      expect(lines[0].text, isNot('dhammo'));
      expect(_isSinhala(lines[0].text), isTrue);
      expect(lines[0].text.contains('the dhamma'), isFalse);
    });

    test('pali items carry the Roman source for engine fallback', () {
      final lines = ReaderTtsController.buildTtsLines(
        paragraphs,
        langs: const ['en'],
        mode: TtsSpeakMode.pali,
        activeReplacements: emptyReplacements,
      );
      expect(lines[0].paliRoman, 'dhammo');
      expect(lines[1].paliRoman, 'sabbo');
      // Translation items carry no Roman source.
      final both = ReaderTtsController.buildTtsLines(
        paragraphs,
        langs: const ['en'],
        mode: TtsSpeakMode.both,
        activeReplacements: emptyReplacements,
      );
      expect(both[0].paliRoman, isNotNull);
      expect(both[1].paliRoman, isNull); // translation line
    });

    test('both mode: Pāli item first, then translation, same lineId', () {
      final lines = ReaderTtsController.buildTtsLines(
        paragraphs,
        langs: const ['en'],
        mode: TtsSpeakMode.both,
        activeReplacements: emptyReplacements,
      );
      expect(lines.length, 4);
      expect(lines[0].lineId, 1);
      expect(lines[0].language, 'si');
      expect(lines[1].lineId, 1);
      expect(lines[1].language, 'en');
      expect(lines[1].text, 'the dhamma');
      expect(lines[2].language, 'si');
      expect(lines[3].language, 'en');
      expect(lines[3].text, 'all');
    });

    final defaultBracketRule = [
      TtsReplacement(
        id: 1,
        pattern: r'\[.*?\]',
        replacement: '',
        isRegex: true,
        enabled: true,
        createdAt: DateTime(2026),
      ),
    ];

    test('default bracket rule cleans Pali and translation lines alike', () {
      final bracketed = [
        _para(1, [
          _line(
            1,
            pali: 'dhammo [dhamma] hoti',
            translations: {'en': 'the [true] dhamma'},
          ),
        ]),
      ];

      // Without the rule the bracketed alternative reaches the engine.
      final uncleaned = ReaderTtsController.buildTtsLines(
        bracketed,
        langs: const ['en'],
        mode: TtsSpeakMode.both,
        activeReplacements: emptyReplacements,
      );
      expect(uncleaned[0].text.contains('['), isTrue);

      final cleaned = ReaderTtsController.buildTtsLines(
        bracketed,
        langs: const ['en'],
        mode: TtsSpeakMode.both,
        activeReplacements: defaultBracketRule,
      );
      // Pali line (Sinhala) and its Roman fallback source are cleaned too.
      expect(cleaned[0].text.contains('['), isFalse);
      expect(cleaned[0].paliRoman, 'dhammo  hoti');
      // Translation line cleaned as well.
      expect(cleaned[1].text, 'the  dhamma');
    });

    test('both mode reads every enabled translation in display order', () {
      final multiLang = [
        _para(1, [
          _line(
            1,
            pali: 'dhammo',
            translations: {'en': 'the dhamma', 'th': 'the teaching (th)'},
          ),
        ]),
      ];
      final lines = ReaderTtsController.buildTtsLines(
        multiLang,
        langs: const ['en', 'th'],
        mode: TtsSpeakMode.both,
        activeReplacements: emptyReplacements,
      );
      expect(lines.map((l) => l.language), ['si', 'en', 'th']);
      expect(lines.map((l) => l.lineId), [1, 1, 1]);
      expect(lines[2].text, 'the teaching (th)');
    });

    test('skips a translation language missing from a line', () {
      final partial = [
        _para(1, [
          _line(1, pali: 'dhammo', translations: {'en': 'the dhamma'}),
        ]),
      ];
      final lines = ReaderTtsController.buildTtsLines(
        partial,
        langs: const ['en', 'th'],
        mode: TtsSpeakMode.translation,
        activeReplacements: emptyReplacements,
      );
      expect(lines.map((l) => l.language), ['en']);
    });

    test('ttsTranslationLangs respects the first-translation-only option', () {
      const settings = AppSettings(
        enabledTranslations: ['en', 'th'],
        ttsFirstTranslationOnly: true,
      );
      expect(settings.ttsTranslationLangs, ['en']);
      expect(
        settings.copyWith(ttsFirstTranslationOnly: false).ttsTranslationLangs,
        ['en', 'th'],
      );
      // Off by default: every enabled translation is read.
      expect(const AppSettings().ttsFirstTranslationOnly, isFalse);
    });

    test('applies TTS replacement rules to translation text', () {
      final rules = [
        TtsReplacement(
          id: 1,
          pattern: 'dhamma',
          replacement: 'damma',
          isRegex: false,
          enabled: true,
          createdAt: DateTime(2026),
        ),
      ];
      final lines = ReaderTtsController.buildTtsLines(
        paragraphs,
        langs: const ['en'],
        mode: TtsSpeakMode.translation,
        activeReplacements: rules,
      );
      expect(lines[0].text, 'the damma');
    });

    test('skips empty translations and empty Pāli', () {
      final withEmpty = [
        _para(1, [
          _line(1, pali: null, translations: {'en': ''}),
          _line(2, pali: '', translations: {'en': 'ok'}),
        ]),
      ];
      final lines = ReaderTtsController.buildTtsLines(
        withEmpty,
        langs: const ['en'],
        mode: TtsSpeakMode.both,
        activeReplacements: emptyReplacements,
      );
      // Line 1 has neither Pāli nor translation; line 2's Pāli is empty
      // so only its translation remains.
      expect(lines.length, 1);
      expect(lines[0].lineId, 2);
      expect(lines[0].language, 'en');
      expect(lines[0].text, 'ok');
    });
  });

  group('paliSpeechText', () {
    const sinhala = 'ධම්මො'; // Sinhala conversion of 'dhammo'
    const roman = 'dhammo';

    test('Sinhala script keeps the Sinhala text', () {
      final speech = TtsNotifier.paliSpeechText(
        sinhala,
        roman,
        script: 'si',
        language: 'si',
      );
      expect(speech.language, 'si');
      expect(speech.text, sinhala);
    });

    test('Devanagari script converts to Devanagari + Hindi', () {
      final speech = TtsNotifier.paliSpeechText(
        sinhala,
        roman,
        script: 'hi',
        language: 'hi',
      );
      expect(speech.language, 'hi');
      expect(speech.text.runes.any((r) => r >= 0x0900 && r <= 0x097F), isTrue);
      expect(_isSinhala(speech.text), isFalse);
    });

    test('Kannada script converts to Kannada + kn', () {
      final speech = TtsNotifier.paliSpeechText(
        sinhala,
        roman,
        script: 'kn',
        language: 'kn',
      );
      expect(speech.language, 'kn');
      expect(speech.text.runes.any((r) => r >= 0x0C80 && r <= 0x0CFF), isTrue);
      expect(speech.text.runes.any((r) => r >= 0x0900 && r <= 0x097F), isFalse);
    });

    test('Telugu script converts to Telugu + te', () {
      final speech = TtsNotifier.paliSpeechText(
        sinhala,
        roman,
        script: 'te',
        language: 'te',
      );
      expect(speech.language, 'te');
      expect(speech.text.runes.any((r) => r >= 0x0C00 && r <= 0x0C7F), isTrue);
      expect(_isSinhala(speech.text), isFalse);
    });

    test('unsupported scripts fall back to ASCII Roman', () {
      // Only Sinhala and Devanagari (Hindi) are offered now; anything
      // else degrades to readable Roman so a voice always exists.
      final th = TtsNotifier.paliSpeechText(
        sinhala,
        roman,
        script: 'th',
        language: 'th',
      );
      expect(th.language, 'th');
      expect(th.text, roman);

      final my = TtsNotifier.paliSpeechText(
        sinhala,
        roman,
        script: 'my',
        language: 'my',
      );
      expect(my.language, 'my');
      expect(my.text, roman);
    });

    test('Roman script strips diacritics and uses the given language', () {
      final speech = TtsNotifier.paliSpeechText(
        sinhala,
        'evaṃ me sutaṃ',
        script: 'roman',
        language: 'en',
      );
      expect(speech.language, 'en');
      expect(speech.text, 'evam me sutam');
    });
  });

  group('translateTtsLanguageFor', () {
    test('maps translation codes to Google Translate tl codes', () {
      expect(TtsNotifier.translateTtsLanguageFor('en'), 'en');
      expect(TtsNotifier.translateTtsLanguageFor('si'), 'si');
      expect(TtsNotifier.translateTtsLanguageFor('my'), 'my');
      expect(TtsNotifier.translateTtsLanguageFor('kn'), 'kn');
      expect(TtsNotifier.translateTtsLanguageFor('te'), 'te');
    });

    test('collapses nissaya/version suffixes to the base language', () {
      expect(TtsNotifier.translateTtsLanguageFor('my_nissaya'), 'my');
    });

    test('maps Chinese to the code the endpoint expects', () {
      expect(TtsNotifier.translateTtsLanguageFor('zh'), 'zh-CN');
      expect(TtsNotifier.translateTtsLanguageFor('zh-CN'), 'zh-CN');
    });

    test('returns null for languages with no Google TTS voice', () {
      expect(TtsNotifier.translateTtsLanguageFor('lo'), isNull);
    });

    test('empty falls back to English', () {
      expect(TtsNotifier.translateTtsLanguageFor(''), 'en');
    });
  });

  group('asciiRomanPali', () {
    test('strips IAST diacritics so any voice can read Pāli', () {
      expect(
        TtsNotifier.asciiRomanPali('evaṃ me sutaṃ – ekaṃ samayaṃ'),
        'evam me sutam – ekam samayam',
      );
      expect(TtsNotifier.asciiRomanPali('dhammo'), 'dhammo');
      expect(
        TtsNotifier.asciiRomanPali('vuttañhetaṃ bhagavatā'),
        'vuttanhetam bhagavata',
      );
      expect(TtsNotifier.asciiRomanPali(''), '');
    });
  });

  group('ttsPaliSpeed setting', () {
    test('defaults to 1.0 and persists separately from ttsSpeed', () {
      const settings = AppSettings();
      expect(settings.ttsSpeed, 1.0);
      expect(settings.ttsPaliSpeed, 1.0);

      final updated = settings.copyWith(ttsSpeed: 3.0, ttsPaliSpeed: 0.7);
      expect(updated.ttsSpeed, 3.0);
      expect(updated.ttsPaliSpeed, 0.7);

      // Changing one must not affect the other.
      final onlySpeed = settings.copyWith(ttsSpeed: 2.0);
      expect(onlySpeed.ttsPaliSpeed, 1.0);
    });
  });

  group('filterVoicesForLanguage', () {
    final voices = [
      {'name': 'English US', 'locale': 'en-US'},
      {'name': 'English UK', 'locale': 'en-GB'},
      {'name': 'Sinhala', 'locale': 'si-LK'},
      {'name': 'Deutsch', 'locale': 'de-DE'},
      {'name': 'Thai', 'locale': 'th-TH'},
    ];

    test('keeps only voices matching the language', () {
      final out = filterVoicesForLanguage(
        voices,
        'en',
        selectedVoice: 'default',
      );
      expect(out.map((v) => v['name']), ['English US', 'English UK']);
    });

    test('returns all voices when none match (never empty)', () {
      final out = filterVoicesForLanguage(
        voices,
        'ja',
        selectedVoice: 'default',
      );
      expect(out.length, voices.length);
    });

    test('keeps the selected voice even when it does not match', () {
      final out = filterVoicesForLanguage(voices, 'en', selectedVoice: 'Thai');
      expect(out.map((v) => v['name']), contains('Thai'));
    });
  });

  group('TTS start position resolution', () {
    test('builds lines starting from target paragraph index', () {
      final paragraphs = [
        _para(101, [
          _line(1, pali: 'para 1', translations: {'en': 'Trans 1'}),
        ]),
        _para(102, [
          _line(2, pali: 'para 2', translations: {'en': 'Trans 2'}),
        ]),
        _para(103, [
          _line(3, pali: 'para 3', translations: {'en': 'Trans 3'}),
        ]),
      ];

      // Starting from paragraph 102 (index 1)
      final lines = ReaderTtsController.buildTtsLines(
        paragraphs.sublist(1),
        langs: const ['en'],
        mode: TtsSpeakMode.translation,
        activeReplacements: [],
      );

      expect(lines.length, 2);
      expect(lines.first.paraId, 102);
      expect(lines.first.text, 'Trans 2');
    });
  });
}
