// Run as a separate process by single_instance_test.dart: the lock only
// excludes another process, never a second claim from the same one.
import 'dart:async';
import 'dart:io';

import 'package:epitaka/features/desktop/single_instance.dart';

Future<void> main(List<String> args) async {
  final claimed = await claimSingleInstance(
    Directory(args.first),
    onAnotherLaunch: () => stdout.writeln('nudged'),
    onLink: (uri) => stdout.writeln('link:$uri'),
    // A second argument `pending` stands for a sign-in that waits.
    signInPending: args.length > 1 && args[1] == 'pending' ? () => true : null,
  );
  stdout.writeln('claimed:$claimed');
  await Completer<void>().future;
}
