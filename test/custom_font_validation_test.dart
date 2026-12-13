import 'dart:io';
import 'dart:typed_data';

import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/features/fonts/services/font_validation.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

Uint8List _magic(List<int> bytes) => Uint8List.fromList(bytes);

void main() {
  group('fontExtensionFromMagic', () {
    test('accepts TrueType, CFF and Apple TrueType headers', () {
      expect(fontExtensionFromMagic(_magic([0x00, 0x01, 0x00, 0x00])), '.ttf');
      expect(fontExtensionFromMagic(_magic([0x4F, 0x54, 0x54, 0x4F])), '.otf');
      expect(fontExtensionFromMagic(_magic([0x74, 0x72, 0x75, 0x65])), '.ttf');
    });

    test('rejects collections and web fonts with a specific message', () {
      expect(
        () => fontExtensionFromMagic(_magic([0x74, 0x74, 0x63, 0x66])),
        throwsA(
          isA<FontValidationException>().having(
            (e) => e.message,
            'message',
            contains('.ttc'),
          ),
        ),
      );
      expect(
        () => fontExtensionFromMagic(_magic([0x77, 0x4F, 0x46, 0x46])),
        throwsA(
          isA<FontValidationException>().having(
            (e) => e.message,
            'message',
            contains('.woff'),
          ),
        ),
      );
      expect(
        () => fontExtensionFromMagic(_magic([0x77, 0x4F, 0x46, 0x32])),
        throwsA(
          isA<FontValidationException>().having(
            (e) => e.message,
            'message',
            contains('.woff2'),
          ),
        ),
      );
    });

    test('rejects unreadable and unrecognised bytes', () {
      expect(
        () => fontExtensionFromMagic(_magic([0x00, 0x01])),
        throwsA(isA<FontValidationException>()),
      );
      expect(
        () => fontExtensionFromMagic(_magic([0xDE, 0xAD, 0xBE, 0xEF])),
        throwsA(isA<FontValidationException>()),
      );
    });
  });

  group('isOverSizeCap', () {
    test('accepts 32 MB and rejects one byte more', () {
      expect(isOverSizeCap(Uint8List(maxCustomFontBytes)), isFalse);
      expect(isOverSizeCap(Uint8List(maxCustomFontBytes + 1)), isTrue);
    });
  });

  group('inspectFont', () {
    Uint8List asset(String name) =>
        File('assets/fonts/$name').readAsBytesSync();

    test('reads the name stored inside the font, without "Regular"', () {
      final regular = inspectFont(asset('NotoSansLao-Regular.ttf'));
      expect(regular.extension, '.ttf');
      expect(regular.name, 'Noto Sans Lao');
      expect(
        inspectFont(asset('NotoSansLao-Bold.ttf')).name,
        'Noto Sans Lao Bold',
      );
      expect(inspectFont(asset('DejaVuSans.ttf')).name, 'DejaVu Sans');
    });

    test('rejects a cut-off copy of a real font', () {
      final whole = asset('NotoSansLao-Regular.ttf');
      final cut = Uint8List.sublistView(whole, 0, whole.length ~/ 2);
      expect(
        () => inspectFont(cut),
        throwsA(
          isA<FontValidationException>().having(
            (e) => e.message,
            'message',
            contains('damaged'),
          ),
        ),
      );
    });

    test('rejects a valid header followed by junk', () {
      final junk = Uint8List(4096)
        ..[1] = 0x01
        ..[4] = 0x00
        ..[5] = 0x03;
      for (var i = 12; i < junk.length; i++) {
        junk[i] = i % 251;
      }
      expect(() => inspectFont(junk), throwsA(isA<FontValidationException>()));
    });
  });

  group('localizedMessage', () {
    test('gives every rejection a text of its own', () {
      final loc = const AppLocalizations(Locale('en'));
      final seen = <String>{};
      for (final e in [
        FontValidationException(FontValidationException.tooSmall),
        FontValidationException(FontValidationException.collection),
        FontValidationException(FontValidationException.woff),
        FontValidationException(FontValidationException.woff2),
        FontValidationException(FontValidationException.notAFont),
        FontValidationException(FontValidationException.damaged),
        FontValidationException(FontValidationException.tooLarge),
        FontValidationException(FontValidationException.libraryFull),
      ]) {
        final text = e.localizedMessage(loc);
        expect(text, e.message, reason: e.message);
        expect(seen.add(text), isTrue, reason: 'duplicate: $text');
      }
      // A message with no entry of its own is shown as it is.
      expect(
        const FontValidationException('Other').localizedMessage(loc),
        'Other',
      );
    });
  });
}
