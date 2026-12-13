import 'dart:convert';
import 'dart:io';

import 'package:epitaka/features/fonts/services/font_library_service.dart';
import 'package:epitaka/features/fonts/services/font_validation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A custom font must survive the import → restore → remove cycle, a restore
/// must never drop a font it merely failed to read, and two changes running
/// at once must not lose each other's record.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.flutter.io/path_provider');
  final service = FontLibraryService.instance;
  late Directory temp;
  late Uint8List fontBytes;
  late Uint8List boldBytes;
  var storageFails = false;

  Directory fontDir() => Directory('${temp.path}/fonts');

  setUpAll(() {
    fontBytes = File('assets/fonts/NotoSansLao-Regular.ttf').readAsBytesSync();
    boldBytes = File('assets/fonts/NotoSansLao-Bold.ttf').readAsBytesSync();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storageFails = false;
    temp = await Directory.systemTemp.createTemp('epitaka_custom_fonts_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getApplicationSupportDirectory') {
            if (storageFails) {
              throw PlatformException(code: 'unavailable');
            }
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

  test('import stores the file and a record named from the font', () async {
    final font = await service.importCustom(
      bytes: fontBytes,
      fallbackName: 'file-name',
    );

    expect(font.id, hasLength(16));
    expect(font.extension, '.ttf');
    expect(font.familyName, 'ufont_${font.id}');
    expect(font.name, 'Noto Sans Lao');
    final file = File('${fontDir().path}/ufont_${font.id}.ttf');
    expect(await file.exists(), isTrue);
    expect(await file.readAsBytes(), fontBytes);
    expect(await File('${file.path}.part').exists(), isFalse);

    final records = await service.customFonts();
    expect(records.single.name, 'Noto Sans Lao');
  });

  test('restore is shared while it runs and fresh afterwards', () async {
    await service.importCustom(bytes: fontBytes);

    final first = service.restore();
    final second = service.restore();
    expect(identical(first, second), isTrue);
    final snapshot = await first;
    expect(snapshot.custom.single.name, 'Noto Sans Lao');

    // A finished restore is not reused: a later call sees a later import.
    await service.importCustom(bytes: boldBytes);
    final later = await service.restore();
    expect(later, isNot(same(snapshot)));
    expect(later.custom.map((f) => f.name), [
      'Noto Sans Lao',
      'Noto Sans Lao Bold',
    ]);
  });

  test('a vanished file drops the record', () async {
    final font = await service.importCustom(bytes: fontBytes);
    await File('${fontDir().path}/ufont_${font.id}.ttf').delete();

    final snapshot = await service.restore();
    expect(snapshot.custom, isEmpty);
    expect(await service.customFonts(), isEmpty);
  });

  test('storage that fails at start-up keeps every record', () async {
    final font = await service.importCustom(bytes: fontBytes);
    storageFails = true;

    final snapshot = await service.restore();
    expect(snapshot.custom.single.id, font.id);
    expect(await service.customFonts(), hasLength(1));

    storageFails = false;
    expect(
      await File('${fontDir().path}/ufont_${font.id}.ttf').exists(),
      isTrue,
    );
  });

  test('a font file that cannot be read keeps its record and file', () async {
    // Written straight to disk, so this session has not registered it and the
    // restore has to read the file.
    const id = '00000000deadbeef';
    await fontDir().create(recursive: true);
    final file = File('${fontDir().path}/ufont_$id.ttf');
    await file.writeAsBytes(fontBytes);
    SharedPreferences.setMockInitialValues({
      'font_library_custom': [
        jsonEncode({'id': id, 'name': 'Locked', 'extension': '.ttf'}),
      ],
    });
    await Process.run('chmod', ['000', file.path]);
    addTearDown(() => Process.run('chmod', ['644', file.path]));

    final snapshot = await service.restore();
    expect(snapshot.custom.single.id, id);
    expect(await service.customFonts(), hasLength(1));
    expect(await file.exists(), isTrue);
    // chmod is not there on Windows; the read error is made the same way on
    // the Linux and macOS machines the suite runs on.
  }, skip: Platform.isWindows);

  test('a font folder that cannot be read keeps every record', () async {
    // `File.exists()` is false for a file in an unreadable folder, so this
    // must not be taken for a deleted font.
    const id = '00000000c0ffee00';
    await fontDir().create(recursive: true);
    final file = File('${fontDir().path}/ufont_$id.ttf');
    await file.writeAsBytes(fontBytes);
    SharedPreferences.setMockInitialValues({
      'font_library_custom': [
        jsonEncode({'id': id, 'name': 'Hidden', 'extension': '.ttf'}),
      ],
    });
    await Process.run('chmod', ['000', fontDir().path]);
    addTearDown(() => Process.run('chmod', ['755', fontDir().path]));

    final snapshot = await service.restore();
    expect(snapshot.custom.single.id, id);
    expect(await service.customFonts(), hasLength(1));
  }, skip: Platform.isWindows);

  test('a font file with no record is swept on restore', () async {
    await fontDir().create(recursive: true);
    final orphan = File('${fontDir().path}/ufont_00000000abcdef00.ttf');
    await orphan.writeAsBytes(fontBytes);

    await service.restore();
    expect(await orphan.exists(), isFalse);
  });

  test('an import during a running restore shows in the next one', () async {
    // The restore is started and left running, as at a slow start-up.
    final running = service.restore();
    final font = await service.importCustom(bytes: fontBytes);

    final next = service.restore();
    expect(identical(next, running), isFalse);
    expect((await next).custom.map((f) => f.id), contains(font.id));
    await running;
  });

  test('two imports at the same time both keep their record', () async {
    await Future.wait([
      service.importCustom(bytes: fontBytes),
      service.importCustom(bytes: boldBytes),
    ]);

    final names = (await service.customFonts()).map((f) => f.name).toSet();
    expect(names, {'Noto Sans Lao', 'Noto Sans Lao Bold'});
  });

  test('remove deletes the file and the record', () async {
    final font = await service.importCustom(bytes: fontBytes);

    await service.removeCustom(font.id);
    expect(
      await File('${fontDir().path}/ufont_${font.id}.ttf').exists(),
      isFalse,
    );
    expect(await service.customFonts(), isEmpty);
    expect((await service.restore()).custom, isEmpty);
  });

  test('a stale .part file is swept on restore', () async {
    await fontDir().create(recursive: true);
    final stale = File('${fontDir().path}/ufont_deadbeef.ttf.part');
    await stale.writeAsBytes([0x00, 0x01, 0x00, 0x00]);

    await service.restore();
    expect(await stale.exists(), isFalse);
  });

  test('re-importing the same bytes keeps one record', () async {
    final first = await service.importCustom(bytes: fontBytes);
    final second = await service.importCustom(bytes: fontBytes);

    expect(second.id, first.id);
    expect(await service.customFonts(), hasLength(1));
  });

  test('rejects a bad magic and imports nothing', () async {
    await expectLater(
      service.importCustom(bytes: Uint8List.fromList([0x74, 0x74, 0x63, 0x66])),
      throwsA(isA<FontValidationException>()),
    );
    expect(await service.customFonts(), isEmpty);
    expect(await fontDir().exists(), isFalse);
  });

  test('rejects a damaged font and imports nothing', () async {
    final cut = Uint8List.sublistView(fontBytes, 0, fontBytes.length ~/ 2);
    await expectLater(
      service.importCustom(bytes: cut),
      throwsA(isA<FontValidationException>()),
    );
    expect(await service.customFonts(), isEmpty);
  });

  test('rejects a new font when the library holds 16', () async {
    final records = [
      for (var i = 0; i < FontLibraryService.maxCustomFonts; i++)
        jsonEncode({
          'id': i.toRadixString(16).padLeft(16, '0'),
          'name': 'Font $i',
          'extension': '.ttf',
        }),
    ];
    SharedPreferences.setMockInitialValues({'font_library_custom': records});

    await expectLater(
      service.importCustom(bytes: fontBytes),
      throwsA(
        isA<FontValidationException>().having(
          (e) => e.message,
          'message',
          contains('16'),
        ),
      ),
    );
    expect(await service.customFonts(), hasLength(16));
  });

  test('rejects a font larger than 32 MB', () async {
    final huge = Uint8List(maxCustomFontBytes + 1)
      ..[0] = 0x00
      ..[1] = 0x01
      ..[2] = 0x00
      ..[3] = 0x00;

    await expectLater(
      service.importCustom(bytes: huge),
      throwsA(
        isA<FontValidationException>().having(
          (e) => e.message,
          'message',
          contains('32 MB'),
        ),
      ),
    );
  });
}
