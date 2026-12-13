import 'dart:io';

import 'package:epitaka/core/providers/settings_provider.dart';
import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/features/fonts/models/custom_font.dart';
import 'package:epitaka/features/fonts/providers/font_library_provider.dart';
import 'package:epitaka/features/fonts/services/font_library_service.dart';
import 'package:epitaka/features/fonts/widgets/custom_font_import_sheet.dart';
import 'package:epitaka/features/fonts/widgets/google_font_picker_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The picker lists imported fonts, selects one, and resets the selection when
/// the selected font is removed. The import sheet previews and commits.
///
/// Widget tests run on a fake clock, so every file/font await goes through
/// `runAsync` (a real-time delay) followed by pumps.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.flutter.io/path_provider');
  final service = FontLibraryService.instance;
  late Directory temp;
  late Uint8List fontBytes;
  // The name stored inside the test font, which the import uses.
  const lao = 'Noto Sans Lao';

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    fontBytes = File('assets/fonts/NotoSansLao-Regular.ttf').readAsBytesSync();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    temp = await Directory.systemTemp.createTemp('epitaka_custom_picker_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getApplicationSupportDirectory') {
            return temp.path;
          }
          return null;
        });
    service.resetForTest();
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await temp.delete(recursive: true);
  });

  Future<void> flush(WidgetTester tester) async {
    // Each runAsync slice lets one real File/FontLoader await finish; the
    // pump then runs its continuation on the fake clock.
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Gives real time to file and isolate work until [done] holds. The hash
  /// runs on a background isolate, whose start-up time varies with load, so
  /// a fixed number of slices is not enough.
  Future<void> waitFor(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
    expect(done(), isTrue, reason: 'timed out waiting');
  }

  bool useButtonEnabled(WidgetTester tester) =>
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Use font'))
          .onPressed !=
      null;

  Future<CustomFont> importFont(WidgetTester tester) async {
    final font = await tester.runAsync(() async {
      final font = await service.importCustom(bytes: fontBytes);
      // Complete the startup restore here, as the app does before the picker
      // opens; otherwise the provider awaits an asset/file chain on the fake
      // clock, which never finishes.
      await service.restore();
      return font;
    });
    return font!;
  }

  Future<List<CustomFont>> readFonts(WidgetTester tester) async {
    final fonts = await tester.runAsync(service.customFonts);
    return fonts!;
  }

  Widget host({
    required void Function(BuildContext) onPressed,
    ProviderContainer? container,
  }) {
    final app = MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizationsDelegate.supportedLocales,
      localizationsDelegates: const [
        AppLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => onPressed(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    return container == null
        ? ProviderScope(child: app)
        : UncontrolledProviderScope(container: container, child: app);
  }

  testWidgets('lists a stored custom font and selects it on tap', (
    tester,
  ) async {
    final font = await importFont(tester);
    ReadingFontFamily? result;

    await tester.pumpWidget(
      host(
        onPressed: (context) async {
          result = await showReadingFontPicker(
            context,
            current: ReadingFontFamily.serif,
            sample: 'Evaṃ me sutaṃ…',
          );
        },
      ),
    );
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pump();
    await flush(tester);

    expect(find.text(lao), findsOneWidget);
    await tester.tap(find.text(lao));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(result, ReadingFontFamily.custom(font.id, font.name));
  });

  testWidgets('empty search lists no Google catalog, typing finds one', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        onPressed: (context) async {
          await showReadingFontPicker(
            context,
            current: ReadingFontFamily.serif,
            sample: 'Evaṃ me sutaṃ…',
          );
        },
      ),
    );
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pump();
    await flush(tester);

    expect(
      find.text('Type a font name to search Google Fonts.'),
      findsOneWidget,
    );
    expect(find.text('ABeeZee'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Lora');
    await tester.pump();
    expect(
      find.descendant(of: find.byType(ListView), matching: find.text('Lora')),
      findsOneWidget,
    );
  });

  testWidgets('removing the selected custom font resets every card to serif', (
    tester,
  ) async {
    final font = await importFont(tester);
    final custom = ReadingFontFamily.custom(font.id, font.name);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    // Two cards on the font: the English one opens the picker, the Pāli one
    // must be reset as well.
    final settings = container.read(settingsProvider.notifier);
    final typo = container.read(settingsProvider).typography;
    await settings.setPaliTypography(typo.pali.copyWith(fontFamily: custom));
    await settings.setLanguageTypography(
      'en',
      typo.typographyFor('en').copyWith(fontFamily: custom),
    );
    ReadingFontFamily? result;
    var opened = 0;

    await tester.pumpWidget(
      host(
        container: container,
        onPressed: (context) async {
          opened++;
          result = await showReadingFontPicker(
            context,
            current: opened == 1 ? custom : ReadingFontFamily.serif,
            sample: 'Evaṃ me sutaṃ…',
          );
        },
      ),
    );
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pump();
    await flush(tester);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pump();
    await flush(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pump();
    // Deleting the file and resetting the cards run on real time; the picker
    // closes only when both are done.
    await waitFor(tester, () => result != null);
    await tester.pump(const Duration(milliseconds: 500));

    expect(result, ReadingFontFamily.serif);
    expect(await readFonts(tester), isEmpty);
    final after = container.read(settingsProvider).typography;
    expect(after.pali.fontFamily, ReadingFontFamily.serif);
    expect(after.typographyFor('en').fontFamily, ReadingFontFamily.serif);

    // The list refreshes after the picker has closed; wait for it.
    await waitFor(
      tester,
      () => container.read(fontLibraryProvider).customFonts.isEmpty,
    );
    await tester.pump(const Duration(milliseconds: 500));

    // Opened again, the picker no longer lists the removed font.
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(lao), findsNothing);
    expect(find.text('Serif'), findsOneWidget);
  });

  testWidgets('a search finds imported and built-in fonts too', (tester) async {
    await importFont(tester);

    await tester.pumpWidget(
      host(
        onPressed: (context) async {
          await showReadingFontPicker(
            context,
            current: ReadingFontFamily.serif,
            sample: 'Evaṃ me sutaṃ…',
          );
        },
      ),
    );
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pump();
    await flush(tester);

    await tester.enterText(find.byType(TextField), 'lao');
    await tester.pump();
    // The imported row comes first, under its own heading; the Google
    // catalog's family of the same name follows it.
    expect(find.text('IMPORTED FONTS'), findsOneWidget);
    expect(find.text(lao), findsWidgets);
    expect(
      tester.getTopLeft(find.text(lao).first).dy,
      lessThan(tester.getTopLeft(find.text('GOOGLE FONTS')).dy),
    );
    expect(find.text('Serif'), findsNothing);

    await tester.enterText(find.byType(TextField), 'mono');
    await tester.pump();
    expect(find.text('Monospace'), findsOneWidget);
    expect(find.text(lao), findsNothing);
  });

  testWidgets('import sheet previews both samples and commits the font', (
    tester,
  ) async {
    ReadingFontFamily? result;

    await tester.pumpWidget(
      host(
        onPressed: (context) async {
          result = await showCustomFontImport(
            context,
            bytes: fontBytes,
            name: 'My Font',
            sample: 'Thus have I heard…',
            langCode: 'en',
          );
        },
      ),
    );
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pump();
    await flush(tester);

    expect(find.text('Pāli preview'), findsOneWidget);
    expect(find.text('Translation preview'), findsOneWidget);
    expect(find.text('Thus have I heard…'), findsOneWidget);

    await waitFor(tester, () => useButtonEnabled(tester));
    // Both samples draw in the candidate face, not the default font.
    final translationFace = tester
        .widget<Text>(find.text('Thus have I heard…'))
        .style
        ?.fontFamily;
    expect(translationFace, startsWith('ufont_'));
    final paliFace = tester
        .widget<Text>(find.textContaining('sattā'))
        .style
        ?.fontFamily;
    expect(paliFace, translationFace);

    await tester.tap(find.widgetWithText(FilledButton, 'Use font'));
    await tester.pump();
    await waitFor(tester, () => result != null);

    final records = await readFonts(tester);
    expect(records.single.name, lao);
    expect(result, ReadingFontFamily.custom(records.single.id, lao));
  });

  testWidgets('the Pāli card import shows no translation preview', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        onPressed: (context) async {
          await showCustomFontImport(
            context,
            bytes: fontBytes,
            name: lao,
            sample: 'Evaṃ me sutaṃ…',
          );
        },
      ),
    );
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pump();
    await flush(tester);

    expect(find.text('Pāli preview'), findsOneWidget);
    expect(find.text('Translation preview'), findsNothing);
    expect(find.text('Evaṃ me sutaṃ…'), findsNothing);
  });

  testWidgets('import sheet shows the count-cap error and imports nothing', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'font_library_custom': [
        for (var i = 0; i < FontLibraryService.maxCustomFonts; i++)
          '{"id":"${i.toRadixString(16).padLeft(16, '0')}","name":"Font $i",'
              '"extension":".ttf"}',
      ],
    });
    ReadingFontFamily? result;

    await tester.pumpWidget(
      host(
        onPressed: (context) async {
          result = await showCustomFontImport(
            context,
            bytes: fontBytes,
            name: 'One too many',
            sample: 'Thus have I heard…',
            langCode: 'en',
          );
        },
      ),
    );
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pump();
    await flush(tester);
    await waitFor(tester, () => useButtonEnabled(tester));
    await tester.tap(find.widgetWithText(FilledButton, 'Use font'));
    await tester.pump();
    await waitFor(
      tester,
      () => find.textContaining('16').evaluate().isNotEmpty,
    );

    expect(find.textContaining('16'), findsOneWidget);
    expect(result, isNull);
    expect(await readFonts(tester), hasLength(16));
  });
}
