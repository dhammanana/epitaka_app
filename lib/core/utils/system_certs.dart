import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Adds the bundled Mozilla root-CA list to [SecurityContext.defaultContext],
/// the context `package:http`'s client uses when no context is given.
///
/// On Windows, Dart reads the roots present at process start. A fresh
/// Windows install (common with a Microsoft Store / MSIX install) may not
/// have the root for github.com cached yet, and Dart does not trigger
/// Windows to fetch it, so the first download fails with
/// `CERTIFICATE_VERIFY_FAILED: unable to get local issuer certificate`.
/// Native tools (curl, browsers) trigger that fetch; Dart does not
/// (dart-lang/http#1146, dart-lang/sdk#52266).
///
/// This only *adds* well-known public roots. Certificate checks stay on:
/// no `badCertificateCallback` bypass, so a wrong certificate still fails.
/// Desktop only; on other platforms the OS store already has the roots.
Future<void> ensureTrustedRoots() async {
  if (kIsWeb || !(Platform.isWindows || Platform.isLinux)) return;
  try {
    final data = await rootBundle.load('assets/certs/ca-bundle.mozilla.pem');
    SecurityContext.defaultContext.setTrustedCertificatesBytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  } catch (_) {
    // No asset or a bad bundle: fall back to the OS roots as before.
    // A failed load must never stop the app from starting.
  }
}
