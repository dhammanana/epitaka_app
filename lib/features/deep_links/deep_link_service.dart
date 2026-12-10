import 'dart:async';
import 'dart:developer' as developer;

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/supabase_config.dart';
import '../../core/utils/pali_search_utils.dart';
import '../annotations/services/auth_service.dart';
import '../reader/providers/reader_tabs_provider.dart';
import '../sutta_jump/providers/sutta_lookup_provider.dart';
import '../sutta_jump/services/open_sutta.dart';
import '../sutta_jump/services/sutta_code_service.dart';
import '../sutta_jump/widgets/go_to_sutta_dialog.dart';
import '../../router/app_router.dart';
import '../../shared/utils/app_navigation.dart';

/// Handles incoming deep links and navigates to the appropriate app
/// screen.
///
/// Supports two link formats:
///
/// **1. Custom scheme** (`epitaka://`):
///   - `epitaka://reader/{bookId}?paraId={paraId}&lineId={lineId}` — open a
///     book at a specific paragraph/line (both optional).
///   - `epitaka://reader/{bookId}` — open a book.
///   - `epitaka://search?q={query}` — open global search with a query.
///     On Android, `ShareTextActivity` turns text from the share sheet or
///     the text-selection menu into this link.
///
///   - `epitaka://sutta?code={code}` — open a sutta by its code (`an4.126`,
///     `thag1.1`). A code that finds no sutta opens "Go to sutta" with the
///     code typed in.
///
///   The route name is the link's HOST (`search`, `reader`, `sutta`); see
///   [routeSegments].
///
/// **2. Universal / App Links** (`https://epitaka.org/app/...`):
///   - `https://epitaka.org/app/{lang}/{bookId}/{heading-slug}#{paraId}-{lineId}`
///     — the canonical shape the app copies. Opens the book at a specific
///     paragraph/line (both optional). The heading slug (heading-para_id)
///     matches the website's canonical /{lang}/book URL, so the web can
///     rewrite `/app` → `/{lang}/book` keeping everything else identical.
///   - `https://epitaka.org/app/{lang}/{bookId}` — open a book.
///   - Legacy: `https://epitaka.org/app/{bookId}/{paraId}/{lineId}`.
class DeepLinkService {
  DeepLinkService._();

  static DeepLinkService? _instance;
  static DeepLinkService get instance => _instance ??= DeepLinkService._();

  AppLinks? _appLinks;
  StreamSubscription<Uri>? _linkSub;

  /// Whether the service has been initialised.
  bool _initialised = false;

  /// The navigator key attached to GoRouter. Set once during init.
  GlobalKey<NavigatorState>? _navigatorKey;

  /// A link that arrived before the navigator existed. On a cold start the
  /// index gate shows its loading screen first, so the launch link (a shared
  /// text, say) comes in with no screen to open it on. Only the latest link
  /// is kept: a second share before the screens appear replaces the first.
  Uri? _pendingUri;

  /// The `epitaka://` link `main` found in the command-line arguments: how a
  /// desktop launch carries a link (`xdg-open`, a Windows protocol start).
  /// Set before `runApp`.
  static Uri? launchArgLink;

  /// The first `epitaka://` argument of a launch, or null.
  static String? launchLinkOf(List<String> args) {
    for (final arg in args) {
      if (arg.startsWith('epitaka://')) return arg;
    }
    return null;
  }

  /// Stands in for `AppLinks.getInitialLink` in tests, which have no plugin.
  @visibleForTesting
  static Future<Uri?> Function()? initialLinkOverride;

  /// The launch link as `app_links` sees it. Throws when the plugin fails.
  Future<Uri?> _pluginInitialLink() async =>
      initialLinkOverride?.call() ??
      (_appLinks ?? AppLinks()).getInitialLink();

  /// Initialise the deep link listener. Call from a post-frame callback
  /// in the app's top-level widget.
  ///
  /// [navigatorKey] must be the same [GlobalKey<NavigatorState>] that is
  /// passed to GoRouter so that [GoRouterState.of] resolves correctly.
  Future<void> init(GlobalKey<NavigatorState> navigatorKey) async {
    if (_initialised) return;
    _initialised = true;
    _navigatorKey = navigatorKey;

    // Skip on web — the web version uses standard URL navigation via
    // go_router's URL path strategy, not a custom scheme.
    if (kIsWeb) return;

    try {
      _appLinks = AppLinks();

      // ── Handle link that launched the app ──────────────────────────
      // The argument link counts only when app_links gave nothing, so a link
      // both of them deliver opens once. A plugin failure still lets the
      // argument link open; it only ends the setup, as it always did.
      Uri? fromPlugin;
      Object? pluginError;
      try {
        fromPlugin = await _pluginInitialLink();
      } catch (e) {
        pluginError = e;
      }
      final initialUri = fromPlugin ?? launchArgLink;
      if (initialUri != null) {
        developer.log(
          '[DEEPLINK] Initial link: $initialUri',
          name: 'epitaka.deeplink',
        );
        handleUri(initialUri);
      }
      if (pluginError != null) throw pluginError;

      // ── Subscribe to subsequent links ──────────────────────────────
      _linkSub = dropRepeatedInitialLink(
        _appLinks!.uriLinkStream,
        initialUri,
      ).listen((Uri uri) {
        developer.log(
          '[DEEPLINK] Stream link: $uri',
          name: 'epitaka.deeplink',
        );
        handleUri(uri);
      });
    } catch (e) {
      developer.log(
        '[DEEPLINK] Initialisation failed: $e',
        name: 'epitaka.deeplink',
      );
    }
  }

  /// Dispose the link subscription. Call from [dispose].
  void dispose() {
    _linkSub?.cancel();
    _linkSub = null;
    _appLinks = null;
    _navigatorKey = null;
    _pendingUri = null;
    _instance = null;
    _initialised = false;
  }

  /// Handle the link kept while the navigator did not exist yet. Called by
  /// [PendingDeepLinkRunner] once the app screens appear.
  void runPendingLink() {
    final uri = _pendingUri;
    if (uri == null) return;
    _pendingUri = null;
    handleUri(uri);
  }

  /// Whether a link launched the app. A link already kept for the screens
  /// counts. Android keeps the launch link, so asking again is safe.
  Future<bool> hasLaunchLink() async {
    if (kIsWeb) return false;
    if (_pendingUri != null) return true;
    try {
      return (await _pluginInitialLink() ?? launchArgLink) != null;
    } catch (e) {
      developer.log(
        '[DEEPLINK] Launch link check failed: $e',
        name: 'epitaka.deeplink',
      );
      return launchArgLink != null;
    }
  }

  /// Resolve the current navigator context. Returns null if not mounted.
  BuildContext? get _context => _navigatorKey?.currentContext;

  /// The full string of the last OAuth callback already exchanged. On
  /// Android a cold-start callback is delivered BOTH by
  /// [AppLinks.getInitialLink] AND again by [AppLinks.uriLinkStream] (the
  /// plugin pushes the initial link through the stream when it is first
  /// listened to). The PKCE code is single-use — the second
  /// [AuthService.handleRedirectUri] would throw "Code verifier could not
  /// be found in local storage" because gotrue deletes the verifier after
  /// the first successful exchange. Dedupe on the whole URI so the
  /// exchange runs exactly once regardless of where the params live.
  String? _lastOAuthCallbackUri;

  /// True while a PKCE exchange is in flight; repeat callbacks are ignored
  /// so rapid duplicate deliveries can't race each other.
  bool _oauthExchangeInFlight = false;

  /// Parse an incoming [uri] and navigate accordingly. Also used by in-app
  /// links (the sutta row, dictionary cards) that open without the system.
  void handleUri(Uri uri) {
    developer.log(
      '[DEEPLINK] Handling URI: scheme=${uri.scheme} host=${uri.host} '
      'path=${uri.path} query=${uri.query}',
      name: 'epitaka.deeplink',
    );

    // OAuth PKCE callback — MUST be handled before any path-segment
    // routing AND before the navigator-context check below. The callback
    // URI is `epitaka://login-callback/?code=…` which has an EMPTY path
    // (the route lives in the host), so the `pathSegments.isEmpty` checks
    // below would return early and drop it. Dropping it means the PKCE
    // exchange never completes → the Google sign-in looks like an infinite
    // loop (every account tap starts a fresh OAuth that never finishes).
    //
    // It must also run even when the navigator context is not mounted yet
    // (cold start via the redirect): exchanging the code needs no
    // navigator, but returning early here would lose the only copy of the
    // callback and leave the user stuck in the browser.
    if (uri.scheme == SupabaseConfig.oauthScheme &&
        (uri.host == SupabaseConfig.oauthRedirectPath ||
            (uri.pathSegments.isNotEmpty &&
                uri.pathSegments.first ==
                    SupabaseConfig.oauthRedirectPath))) {
      final uriString = uri.toString();
      if (uriString == _lastOAuthCallbackUri || _oauthExchangeInFlight) {
        developer.log(
          '[DEEPLINK] OAuth callback already being handled — skipping',
          name: 'epitaka.deeplink',
        );
        return;
      }
      developer.log(
        '[DEEPLINK] OAuth callback received — completing session',
        name: 'epitaka.deeplink',
      );
      _lastOAuthCallbackUri = uriString;
      _oauthExchangeInFlight = true;
      AuthService.instance.handleRedirectUri(uri).whenComplete(() {
        _oauthExchangeInFlight = false;
      });
      return;
    }

    final ctx = _context;
    if (ctx == null || !ctx.mounted) {
      developer.log(
        '[DEEPLINK] No valid context to navigate — keeping link: $uri',
        name: 'epitaka.deeplink',
      );
      _pendingUri = uri;
      return;
    }

    // Support both custom scheme (epitaka://reader/...) and universal
    // links (https://epitaka.org/app/...).
    final isEpitaka = uri.scheme == 'epitaka' ||
        uri.host == 'epitaka.org' ||
        uri.host == 'epitaka.app';
    if (!isEpitaka) return;

    final effectiveSegments = routeSegments(uri);
    if (effectiveSegments.isEmpty) return;

    if (uri.scheme != 'epitaka') {
      // Universal links: every epitaka.org/app/... path is a reader link
      // except the explicit /app/search?q=… form. The canonical shape starts
      // with the language code (/app/{lang}/{bookId}/{slug}#{paraId}-{lineId});
      // legacy ones start with the bookId or the old 'reader' prefix.
      if (effectiveSegments.first == 'search') {
        _handleSearchLink(uri, ctx);
      } else if (effectiveSegments.first == 'sutta') {
        unawaited(_handleSuttaLink(uri, ctx));
      } else {
        unawaited(_handleReaderLink(uri, effectiveSegments, ctx));
      }
      return;
    }

    switch (effectiveSegments.first) {
      case 'reader':
        unawaited(_handleReaderLink(uri, effectiveSegments, ctx));
        break;
      case 'search':
        _handleSearchLink(uri, ctx);
        break;
      case 'sutta':
        unawaited(_handleSuttaLink(uri, ctx));
        break;
      default:
        developer.log(
          '[DEEPLINK] Unknown path: ${effectiveSegments.first}',
          name: 'epitaka.deeplink',
        );
    }
  }

  /// The route segments of [uri], in the same shape for both link formats:
  /// `epitaka://search?q=…` and `https://epitaka.org/app/search?q=…` both
  /// give `[search]`.
  ///
  /// Dart parses `epitaka://search?q=…` with `search` as the HOST and no path
  /// segments, so the custom scheme's route name has to be read from the host.
  /// For universal links (epitaka.org/app/...) the first segment is 'app';
  /// strip it so the remaining segments match the same switch cases as
  /// custom scheme links.
  @visibleForTesting
  static List<String> routeSegments(Uri uri) {
    if (uri.scheme == 'epitaka') {
      return [if (uri.host.isNotEmpty) uri.host, ...uri.pathSegments];
    }
    return _stripAppPrefix(uri.pathSegments);
  }

  /// Strip the `/app` prefix from universal link segments so that
  /// `/app/reader/{bookId}` → `[reader, {bookId}]`.
  /// Returns the segments unchanged if the first segment is not 'app'.
  static List<String> _stripAppPrefix(List<String> segments) {
    if (segments.isNotEmpty && segments.first == 'app') {
      return segments.sublist(1);
    }
    return segments;
  }

  /// Handle a reader deep link and open the book in a reader tab.
  ///
  /// Custom scheme: `epitaka://reader/{bookId}?paraId={paraId}&lineId={lineId}`
  /// Canonical universal link:
  ///   `https://epitaka.org/app/{lang}/{bookId}/{heading-slug}#{paraId}-{lineId}`
  /// Legacy universal links: `/app/{bookId}[/{paraId}[/{lineId}]]` and
  /// `/app/reader/{bookId}[?paraId=…&lineId=…]`.
  ///
  /// For universal links the `/app` prefix has already been stripped by
  /// [_stripAppPrefix], so [segments] starts at the language code or bookId.
  /// The canonical shape carries the paragraph/line in the URL fragment
  /// (`#paraId-lineId`); legacy shapes use path segments or query params.
  Future<void> _handleReaderLink(
    Uri uri,
    List<String> segments,
    BuildContext context,
  ) async {
    String bookId;
    String? paraIdStr;
    String? lineIdStr;

    // Canonical shape: the position lives in the fragment `#paraId-lineId`.
    final fromFragment = _parseFragmentParaLine(uri.fragment);
    // New-format links start with the language code: /app/{lang}/{bookId}/…
    final hasLangPrefix = segments.length >= 2 && _isTranslationLang(segments[0]);

    if (uri.scheme == 'epitaka') {
      // Custom scheme — bookId is after 'reader', para/line come from query
      // params.
      bookId = segments.length > 1 ? segments[1] : '';
      paraIdStr = uri.queryParameters['paraId'] ?? fromFragment?.$1;
      lineIdStr = uri.queryParameters['lineId'] ?? fromFragment?.$2;
    } else if (hasLangPrefix) {
      // Canonical app link: /app/{lang}/{bookId}[/{slug}]#{paraId}-{lineId}
      // The slug is ignored here — the fragment holds the position.
      bookId = segments[1];
      paraIdStr = fromFragment?.$1;
      lineIdStr = fromFragment?.$2;
    } else if (segments.first == 'reader') {
      // Legacy: /app/reader/{bookId}[?paraId=…&lineId=…]
      bookId = segments.length > 1 ? segments[1] : '';
      paraIdStr = uri.queryParameters['paraId'] ?? fromFragment?.$1;
      lineIdStr = uri.queryParameters['lineId'] ?? fromFragment?.$2;
    } else if (fromFragment != null) {
      // bookId first with the position in the fragment: /app/{bookId}#{paraId}-{lineId}
      bookId = segments[0];
      paraIdStr = fromFragment.$1;
      lineIdStr = fromFragment.$2;
    } else {
      // Legacy path segments: /app/{bookId}[/{paraId}[/{lineId}]]
      bookId = segments[0];
      paraIdStr = segments.length > 1 ? segments[1] : null;
      lineIdStr = segments.length > 2 ? segments[2] : null;
    }

    if (bookId.isEmpty) {
      if (context.mounted) context.go(AppRoutes.reader);
      return;
    }
    if (!context.mounted) return;

    final paraId = paraIdStr != null ? int.tryParse(paraIdStr) : null;
    final lineId = lineIdStr != null ? int.tryParse(lineIdStr) : null;

    // Open the book as a reader tab. The reader screen is tab-driven; the
    // old approach of writing bookId/paraId/lineId into the route query
    // string was never read back, so the book never opened.
    final container = ProviderScope.containerOf(context);
    final bookName = await suttaBookName(container, bookId);
    if (!context.mounted) return;

    container.read(readerTabsProvider.notifier).openTab(
          ReaderTabInfo(
            bookId: bookId,
            bookName: bookName,
            initialParaId: paraId,
            initialLineId: lineId,
          ),
        );
    context.go(AppRoutes.reader);
  }

  /// Parse the canonical fragment `#paraId[-lineId]` into (paraId, lineId)
  /// strings. Returns null when the fragment isn't numeric (e.g. old links
  /// that carried a named anchor instead of a position).
  (String, String?)? _parseFragmentParaLine(String fragment) {
    if (fragment.isEmpty) return null;
    final dashIndex = fragment.indexOf('-');
    final paraPart =
        dashIndex == -1 ? fragment : fragment.substring(0, dashIndex);
    if (int.tryParse(paraPart) == null) return null;
    final linePart = dashIndex == -1 ? null : fragment.substring(dashIndex + 1);
    if (linePart != null && int.tryParse(linePart) == null) return null;
    return (paraPart, linePart);
  }

  /// True when [code] is a translation language that may prefix the bookId
  /// in a canonical app link (/app/{lang}/{bookId}/…).
  ///
  /// The website has one prefix per translation language (en, vi, my, si,
  /// th, lo, ta, de, pt, zh, bn, cs, es, fr, hi, id, ja, km, ko, mr, ms, ne,
  /// ru, te, …). Rather than re-listing them — a stale list made the app
  /// treat a copied link in an unlisted language as a bookId and open the
  /// wrong thing — accept any two-letter lowercase code. Book ids are never
  /// two lowercase letters ("Dhp", "It", "D-i", …).
  bool _isTranslationLang(String code) =>
      _translationLangCodes.contains(code) ||
      RegExp(r'^[a-z]{2}$').hasMatch(code);

  static const Set<String> _translationLangCodes = {
    'en',
    'vi',
    'my',
    'si',
    'th',
    'lo',
    'ta',
    'de',
    'pt',
    // 'pi' is kept for legacy links that referenced the Pali text directly.
    'pi',
  };

  /// Handle a sutta deep link: `epitaka://sutta?code={code}`. A hit opens the
  /// sutta like "Go to sutta" does; a miss opens that box with the code typed
  /// in, so the reader sees what ePitaka does hold under it.
  Future<void> _handleSuttaLink(Uri uri, BuildContext context) async {
    final code = uri.queryParameters['code'] ?? '';
    developer.log('[DEEPLINK] Sutta link: code=$code', name: 'epitaka.deeplink');
    final container = ProviderScope.containerOf(context, listen: false);
    SuttaTarget? target;
    // The lookup provider disposes itself without a listener, which could
    // drop it between the read and the end of the load.
    final keepAlive = container.listen(suttaLookupProvider, (_, _) {});
    try {
      final cache = await container.read(suttaLookupProvider.future);
      target = resolveSuttaCode(cache, code);
    } catch (e) {
      developer.log(
        '[DEEPLINK] Sutta lookup failed for "$code": $e',
        name: 'epitaka.deeplink',
      );
    } finally {
      keepAlive.close();
    }
    if (!context.mounted) return;
    if (target == null) {
      developer.log('[DEEPLINK] Sutta miss: $code', name: 'epitaka.deeplink');
      await showGoToSuttaDialog(context, initialText: code);
      return;
    }
    developer.log(
      '[DEEPLINK] Sutta hit: $code -> ${target.bookId}:${target.paraId}',
      name: 'epitaka.deeplink',
    );
    await openSuttaTarget(context, target);
  }

  /// Handle a search deep link.
  ///
  /// Format: `epitaka://search?q={query}`
  void _handleSearchLink(Uri uri, BuildContext context) {
    openSearchRoute(context, searchQueryOf(uri));
  }

  /// The cleaned search text of a search link's `q` parameter.
  @visibleForTesting
  static String searchQueryOf(Uri uri) =>
      cleanIncomingSearchText(uri.queryParameters['q'] ?? '');

  /// [links] without its first event when that event is [initial].
  ///
  /// On Android, app_links hands the launch link to [AppLinks.getInitialLink]
  /// AND pushes it again as the stream's first event when the stream is first
  /// listened to (AppLinksPlugin.onListen). Handling both would run a shared
  /// search, or any other launch link, twice.
  @visibleForTesting
  static Stream<Uri> dropRepeatedInitialLink(Stream<Uri> links, Uri? initial) {
    var first = true;
    return links.where((uri) {
      final repeat = first && uri == initial;
      first = false;
      return !repeat;
    });
  }
}

/// Runs the link [DeepLinkService] kept while the app screens did not exist.
/// Sits just inside the index gate, so it first mounts when the screens do.
class PendingDeepLinkRunner extends StatefulWidget {
  const PendingDeepLinkRunner({super.key, required this.child});

  final Widget child;

  @override
  State<PendingDeepLinkRunner> createState() => _PendingDeepLinkRunnerState();
}

class _PendingDeepLinkRunnerState extends State<PendingDeepLinkRunner> {
  @override
  void initState() {
    super.initState();
    // After this frame, so the navigator below has built and its key resolves.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => DeepLinkService.instance.runPendingLink(),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
