import 'dart:convert';
import 'dart:io';

import 'package:epitaka/features/desktop/single_instance.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a second launch is refused, nudges the first, and a dead first copy '
      'leaves no stale lock', () async {
    final dir = await Directory.systemTemp.createTemp('single_instance');
    addTearDown(() => dir.delete(recursive: true));

    final flutterRoot = Platform.environment['FLUTTER_ROOT'];
    final dart = flutterRoot == null ? 'dart' : '$flutterRoot/bin/dart';
    final holder = await Process.start(
      dart,
      ['test/support/hold_single_instance.dart', dir.path],
    );
    addTearDown(() => holder.kill(ProcessSignal.sigkill));

    final lines = holder.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .asBroadcastStream();
    final seen = <String>[];
    lines.listen(seen.add, onError: (_) {});
    final nudged = lines.firstWhere((l) => l == 'nudged');
    // Killing the holder closes the stream; without a handler that error
    // would surface as unhandled when the test has already failed elsewhere.
    nudged.catchError((_) => '');
    final claimLine = await lines
        .firstWhere((l) => l.startsWith('claimed:'))
        .timeout(const Duration(seconds: 30));
    expect(claimLine, 'claimed:true');

    // A bare launch: the window comes forward, no link reaches the handler.
    final second = await claimSingleInstance(
      dir,
      onAnotherLaunch: () {},
      onLink: (_) {},
    );
    expect(second, isFalse);
    await nudged.timeout(const Duration(seconds: 5));
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(seen.where((l) => l.startsWith('link:')), isEmpty);

    // A line over 2 KB, and a line with no newline, are refused.
    final port = int.parse(
      (await File('${dir.path}/single_instance.port').readAsString()).trim(),
    );
    Future<void> raw(String text) async {
      final socket = await Socket.connect(InternetAddress.loopbackIPv4, port);
      socket.write(text);
      await socket.flush();
      await socket.close();
      socket.destroy();
    }

    await raw('epitaka://sutta?code=${'a' * 3000}\n');
    await raw('epitaka://sutta?code=an4.126');
    await raw('epitaka://login-callback/?code=x\n');
    await raw('epitaka://sutta/login-callback?code=x\n');
    await raw('epitaka://other?code=x\n');
    await raw('not a link\n');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(seen.where((l) => l.startsWith('link:')), isEmpty);

    // A second launch with a link: the link reaches the first copy.
    final withLink = await claimSingleInstance(
      dir,
      launchLink: 'epitaka://sutta?code=an4.126',
      onAnotherLaunch: () {},
      onLink: (_) {},
    );
    expect(withLink, isFalse);
    await lines
        .firstWhere((l) => l.startsWith('link:'))
        .timeout(const Duration(seconds: 5));
    expect(
      seen.where((l) => l.startsWith('link:')).single,
      'link:epitaka://sutta?code=an4.126',
    );

    // The port file may still hold the port of an earlier run. The second
    // launch keeps trying until the real port is written, and its link arrives.
    final portFile = File('${dir.path}/single_instance.port');
    final dead = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final deadPort = dead.port;
    await dead.close();
    await portFile.writeAsString('$deadPort');
    final restored = Future<void>.delayed(
      const Duration(milliseconds: 600),
      () => portFile.writeAsString('$port'),
    );
    final afterStale = await claimSingleInstance(
      dir,
      launchLink: 'epitaka://sutta?code=mn10',
      onAnotherLaunch: () {},
      onLink: (_) {},
    );
    await restored;
    expect(afterStale, isFalse);
    await lines
        .firstWhere((l) => l == 'link:epitaka://sutta?code=mn10')
        .timeout(const Duration(seconds: 5));

    holder.kill(ProcessSignal.sigkill);
    await holder.exitCode;
    expect(
      await claimSingleInstance(
        dir,
        onAnotherLaunch: () {},
        onLink: (_) {},
      ),
      isTrue,
    );
    // A cold `dart` start for the helper can take longer than the default.
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('a holder that waits for a sign-in gets the sign-in link, one that '
      'does not refuses it', () async {
    final dir = await Directory.systemTemp.createTemp('single_instance_signin');
    addTearDown(() => dir.delete(recursive: true));
    final flutterRoot = Platform.environment['FLUTTER_ROOT'];
    final dart = flutterRoot == null ? 'dart' : '$flutterRoot/bin/dart';

    Future<Stream<String>> start(List<String> args) async {
      final holder = await Process.start(
        dart,
        ['test/support/hold_single_instance.dart', ...args],
      );
      addTearDown(() => holder.kill(ProcessSignal.sigkill));
      final lines = holder.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .asBroadcastStream();
      await lines
          .firstWhere((l) => l.startsWith('claimed:'))
          .timeout(const Duration(seconds: 30));
      return lines;
    }

    const signInLink = 'epitaka://login-callback/?code=abc';

    // A holder with no sign-in waiting: nothing reaches its handler.
    final idle = await start([dir.path]);
    final idleSeen = <String>[];
    idle.listen(idleSeen.add, onError: (_) {});
    expect(
      await claimSingleInstance(
        dir,
        launchLink: signInLink,
        onAnotherLaunch: () {},
        onLink: (_) {},
      ),
      isFalse,
    );
    await Future<void>.delayed(const Duration(milliseconds: 700));
    expect(idleSeen.where((l) => l.startsWith('link:')), isEmpty);

    // A holder that waits: the link reaches its handler.
    final dir2 = await Directory.systemTemp.createTemp('single_instance_wait');
    addTearDown(() => dir2.delete(recursive: true));
    final waiting = await start([dir2.path, 'pending']);
    final got = waiting.firstWhere((l) => l.startsWith('link:'));
    expect(
      await claimSingleInstance(
        dir2,
        launchLink: signInLink,
        onAnotherLaunch: () {},
        onLink: (_) {},
      ),
      isFalse,
    );
    expect(
      await got.timeout(const Duration(seconds: 5)),
      'link:$signInLink',
    );
  }, timeout: const Timeout(Duration(seconds: 90)));

  group('acceptedSocketLink', () {
    test('sutta, reader and search links pass', () {
      expect(
        acceptedSocketLink('epitaka://sutta?code=an4.126\n'),
        Uri.parse('epitaka://sutta?code=an4.126'),
      );
      expect(
        acceptedSocketLink('epitaka://search?q=dhamma'),
        Uri.parse('epitaka://search?q=dhamma'),
      );
      expect(
        acceptedSocketLink('epitaka://reader/dn1?paraId=3&lineId=2'),
        Uri.parse('epitaka://reader/dn1?paraId=3&lineId=2'),
      );
    });

    test('a reader link keeps a numeric position, and nothing else after #', () {
      expect(
        acceptedSocketLink('epitaka://reader/mn1#123-45'),
        Uri.parse('epitaka://reader/mn1#123-45'),
      );
      expect(
        acceptedSocketLink('epitaka://reader/mn1#123'),
        Uri.parse('epitaka://reader/mn1#123'),
      );
      expect(
        acceptedSocketLink('epitaka://reader/mn1#top'),
        Uri.parse('epitaka://reader/mn1'),
      );
    });

    test('a reader link keeps only its book id, and a sutta link no path', () {
      expect(
        acceptedSocketLink('epitaka://reader/dn1/extra?paraId=3'),
        Uri.parse('epitaka://reader/dn1?paraId=3'),
      );
      expect(
        acceptedSocketLink('epitaka://sutta/extra?code=x#frag'),
        Uri.parse('epitaka://sutta?code=x'),
      );
    });

    test('a sign-in link is accepted while a sign-in waits', () {
      expect(
        acceptedSocketLink(
          'epitaka://login-callback/?code=abc',
          signInPending: true,
        ),
        Uri.parse('epitaka://login-callback/?code=abc'),
      );
    });

    test('a sign-in link keeps only the code and error keys', () {
      expect(
        acceptedSocketLink(
          'epitaka://login-callback/?code=abc&foo=1#frag',
          signInPending: true,
        ),
        Uri.parse('epitaka://login-callback/?code=abc'),
      );
      expect(
        acceptedSocketLink(
          'epitaka://login-callback/?error=access_denied&error_description=No',
          signInPending: true,
        ),
        Uri.parse(
          'epitaka://login-callback/?error=access_denied&error_description=No',
        ),
      );
      expect(
        acceptedSocketLink(
          'epitaka://login-callback/?foo=1',
          signInPending: true,
        ),
        isNull,
      );
      expect(
        acceptedSocketLink('epitaka://login-callback/', signInPending: true),
        isNull,
      );
    });

    test('a sign-in link never carries a token through', () {
      // gotrue turns `#` into `&` and, with no `code`, accepts an
      // `access_token` as a ready session: that must never get through.
      expect(
        acceptedSocketLink(
          'epitaka://login-callback/?code=a&access_token=x&refresh_token=r'
          '#access_token=y',
          signInPending: true,
        ),
        Uri.parse('epitaka://login-callback/?code=a'),
      );
      expect(
        acceptedSocketLink(
          'epitaka://login-callback/?access_token=x&refresh_token=r',
          signInPending: true,
        ),
        isNull,
      );
      expect(
        acceptedSocketLink(
          'epitaka://login-callback/#access_token=y&refresh_token=r',
          signInPending: true,
        ),
        isNull,
      );
    });

    test('a sign-in link with a broken % escape is refused, not thrown', () {
      expect(
        acceptedSocketLink(
          'epitaka://login-callback/?code=a%E0%A4%A',
          signInPending: true,
        ),
        isNull,
      );
    });

    test('a sign-in link under another host is refused even while waiting', () {
      expect(
        acceptedSocketLink(
          'epitaka://sutta/login-callback?code=x',
          signInPending: true,
        ),
        isNull,
      );
      expect(
        acceptedSocketLink(
          'epitaka://reader/login-callback?code=x',
          signInPending: true,
        ),
        isNull,
      );
    });

    test('a waiting sign-in does not widen the other rules', () {
      expect(
        acceptedSocketLink('epitaka://other?code=x', signInPending: true),
        isNull,
      );
      expect(
        acceptedSocketLink(
          'https://login-callback/?code=x',
          signInPending: true,
        ),
        isNull,
      );
    });

    test('the sign-in link, other hosts and other schemes are refused', () {
      expect(acceptedSocketLink('epitaka://login-callback/?code=x'), isNull);
      expect(acceptedSocketLink('epitaka://sutta/login-callback?code=x'),
          isNull);
      expect(acceptedSocketLink('epitaka://reader/login-callback'), isNull);
      expect(acceptedSocketLink('epitaka://other?code=x'), isNull);
      expect(acceptedSocketLink('https://epitaka.org/app/sutta?code=x'), isNull);
      expect(acceptedSocketLink('not a link'), isNull);
      expect(acceptedSocketLink(''), isNull);
    });
  });
}
