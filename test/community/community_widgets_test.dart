import 'dart:async';
import 'dart:io';

import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/features/annotations/providers/annotations_provider.dart';
import 'package:epitaka/features/annotations/services/auth_service.dart';
import 'package:epitaka/features/community/providers/chat_provider.dart';
import 'package:epitaka/features/community/screens/chat_screen.dart';
import 'package:epitaka/features/community/services/chat_service.dart';
import 'package:epitaka/features/community/services/suggestion_service.dart';
import 'package:epitaka/features/community/widgets/suggest_correction_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

/// `--dart-define=SHOTS=<folder>` also writes pictures of the screens.
const _shots = String.fromEnvironment('SHOTS');

class _FakeChat extends ChatService {
  _FakeChat({this.role = 'member', this.offline = false});
  final String role;
  bool offline;
  final calls = <String>[];
  int _next = 10;
  void Function(ChatMessage, bool)? push;

  final rows = <ChatMessage>[
    _m(1, 'mai', 'Is “heedfulness” better than “diligence” for appamāda?'),
    _m(2, 'ruth', 'See https://suttacentral.net/sn3.17/en/bodhi).', replyTo: 1),
    _m(
      3,
      'mai',
      'Then this line should follow the glossary:',
      passage: const ChatPassage(
        lang: 'en',
        bookId: 'D-i',
        paraId: 5,
        lineId: 2,
        quote: 'Once the Blessed One was travelling on the main road.',
      ),
    ),
    _m(4, 'me', 'Good idea.'),
  ];

  static ChatMessage _m(
    int id,
    String user,
    String body, {
    int? replyTo,
    ChatPassage? passage,
  }) => ChatMessage(
    id: id,
    groupId: 1,
    userId: user,
    body: body,
    replyTo: replyTo,
    passage: passage,
    createdAt: DateTime(2026, 12, 30, 9, id),
  );

  @override
  Future<List<ChatGroup>> groups() async {
    if (offline) throw const SocketException('offline');
    return const [
      ChatGroup(
        id: 1,
        name: 'English translation',
        description: 'How to translate well',
        icon: '📖',
      ),
      ChatGroup(id: 2, name: 'Pāli speaking', icon: '🗣️', readOnly: true),
      ChatGroup(id: 3, name: 'Old group', archived: true),
    ];
  }

  @override
  Future<List<ChatMessage>> messages(int group, {int? before}) async =>
      before == null && group == 1 ? rows.reversed.toList() : [];
  @override
  Future<List<ChatPerson>> people(Iterable<String> ids) async => [
    for (final id in ids)
      ChatPerson(id: id, name: id == 'mai' ? 'Mai Nguyen' : 'Ruth Klein'),
  ];
  @override
  Future<ChatPerson> join() async =>
      ChatPerson(id: 'me', name: 'Me', role: role);
  @override
  Future<Set<String>> blocked() async => {};
  @override
  Future<Map<int, int>> unread() async => {2: 3};
  @override
  Future<void> markRead(int group, int last) async {}
  @override
  Future<ChatMessage> send(
    int group,
    String body, {
    int? replyTo,
    ChatPassage? passage,
  }) async {
    if (body == 'spam') throw const ChatRefused('Too many messages.');
    calls.add('send $body ${replyTo ?? ''}'.trim());
    final m = _m(_next++, 'me', body, replyTo: replyTo);
    rows.add(m);
    return m;
  }

  @override
  Future<void> report(int message, String reason) async =>
      calls.add('report $message $reason');
  @override
  Future<void> block(String user, {bool blocked = true}) async =>
      calls.add('block $user $blocked');

  @override
  Future<void> Function() listen({
    required void Function(ChatMessage, bool) onMessage,
    required void Function(bool) onConnected,
  }) {
    push = onMessage;
    onConnected(true);
    return () async {};
  }
}

class _FakeSuggestions extends SuggestionService {
  Suggestion? sent;
  @override
  Future<SendResult> send(Suggestion suggestion) async {
    sent = suggestion;
    return const SendResult(SendOutcome.sent);
  }
}

const _user = User(
  id: 'me',
  appMetadata: {},
  userMetadata: {},
  aud: '',
  createdAt: '',
);

Future<void> _loadFonts() async {
  if (_shots.isEmpty) return;
  final root = Platform.environment['FLUTTER_ROOT'];
  for (final (family, file) in [
    ('Roboto', 'Roboto-Regular.ttf'),
    ('MaterialIcons', 'MaterialIcons-Regular.otf'),
  ]) {
    final bytes = File(
      '$root/bin/cache/artifacts/material_fonts/$file',
    ).readAsBytesSync();
    await (FontLoader(
      family,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

void main() {
  setUpAll(_loadFonts);

  Future<void> show(
    WidgetTester tester,
    Widget home, {
    required List<Override> overrides,
    bool signedIn = true,
    Size size = const Size(400, 800),
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            (ref) => Stream.value(
              signedIn
                  ? const AuthState(status: AuthStatus.signedIn, user: _user)
                  : const AuthState(status: AuthStatus.signedOut),
            ),
          ),
          ...overrides,
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            colorSchemeSeed: const Color(0xFF8B5E3C),
            brightness: brightness,
          ),
          supportedLocales: AppLocalizationsDelegate.supportedLocales,
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> shot(String name) async {
    if (_shots.isEmpty) return;
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_shots/$name.png'),
    );
  }

  Future<_FakeChat> chat(
    WidgetTester tester, {
    _FakeChat? service,
    bool signedIn = true,
    Size size = const Size(400, 800),
    Brightness brightness = Brightness.light,
  }) async {
    final fake = service ?? _FakeChat();
    await show(
      tester,
      const ChatScreen(),
      signedIn: signedIn,
      size: size,
      brightness: brightness,
      overrides: [chatServiceProvider.overrideWithValue(fake)],
    );
    return fake;
  }

  group('chat', () {
    testWidgets('phone: groups, then messages, then back', (tester) async {
      await chat(tester);
      expect(find.text('Old group'), findsNothing);
      expect(find.text('3'), findsOneWidget);
      await shot('app-groups');
      await tester.tap(find.text('English translation'));
      await tester.pumpAndSettle();
      expect(find.text('Good idea.'), findsOneWidget);
      expect(find.text('D-i 5.2'), findsOneWidget);
      await shot('app-chat');
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.text('Pāli speaking'), findsOneWidget);
    });

    testWidgets('sends, answers and shows a refusal', (tester) async {
      final fake = await chat(tester, size: const Size(1100, 760));
      await tester.tap(find.text('English translation'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Hello');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(fake.calls, ['send Hello']);
      expect(find.text('Hello'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.more_vert).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reply'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Yes');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(fake.calls.last, 'send Yes 1');

      await tester.enterText(find.byType(TextField), 'spam');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Too many messages.'), findsOneWidget);
      expect(find.text('spam'), findsOneWidget, reason: 'the text is kept');
      await shot('app-chat-wide');
    });

    testWidgets('report and block', (tester) async {
      final fake = await chat(tester);
      await tester.tap(find.text('English translation'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.more_vert).last);
      await tester.pumpAndSettle();
      expect(find.text('Ban for good'), findsNothing);
      await tester.tap(find.text('Report'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'rude');
      await tester.tap(find.widgetWithText(FilledButton, 'Report'));
      await tester.pumpAndSettle();
      expect(fake.calls.last, 'report 1 rude');

      await tester.tap(find.byIcon(Icons.more_vert).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Block this person'));
      await tester.pumpAndSettle();
      expect(fake.calls.last, 'block mai true');
      expect(find.text('Mai Nguyen'), findsNothing);
    });

    testWidgets('a moderator can ban and delete', (tester) async {
      await chat(tester, service: _FakeChat(role: 'moderator'));
      expect(find.text('Old group'), findsOneWidget);
      await tester.tap(find.text('English translation'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.more_vert).last);
      await tester.pumpAndSettle();
      expect(find.text('Ban for good'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
    });

    testWidgets('live messages appear; elsewhere they count', (tester) async {
      final fake = await chat(tester, size: const Size(1100, 760));
      await tester.tap(find.text('English translation'));
      await tester.pumpAndSettle();
      fake.push!(_FakeChat._m(50, 'ruth', 'Live!'), true);
      await tester.pumpAndSettle();
      expect(find.text('Live!'), findsOneWidget);
      fake.push!(
        ChatMessage(
          id: 51,
          groupId: 2,
          userId: 'ruth',
          body: 'x',
          createdAt: DateTime(2026),
        ),
        true,
      );
      await tester.pumpAndSettle();
      expect(find.text('4'), findsOneWidget);
    });

    testWidgets('signed out can read; offline can retry', (tester) async {
      await chat(tester, signedIn: false, brightness: Brightness.dark);
      await tester.tap(find.text('English translation'));
      await tester.pumpAndSettle();
      expect(find.text('Good idea.'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Sign in'), findsOneWidget);
      await shot('app-chat-dark');
    });

    testWidgets('offline can retry', (tester) async {
      final fake = await chat(tester, service: _FakeChat(offline: true));
      expect(find.text('Try again'), findsOneWidget);
      fake.offline = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('English translation'), findsOneWidget);
    });
  });

  group('suggest correction', () {
    late _FakeSuggestions fake;

    Future<void> open(WidgetTester tester, {bool signedIn = true}) async {
      fake = _FakeSuggestions();
      await show(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showSuggestCorrectionDialog(
                context,
                langs: const ['en', 'th'],
                bookId: 'D-i',
                paraId: 5,
                lineId: 2,
              ),
              child: const Text('open'),
            ),
          ),
        ),
        signedIn: signedIn,
        overrides: [
          suggestionServiceProvider.overrideWithValue(fake),
          translationLineProvider.overrideWith(
            (ref, key) async => (
              pali: 'evaṃ me sutaṃ',
              text: key.lang == 'en' ? 'Thus I heard' : 'ข้าพเจ้าได้ฟัง',
            ),
          ),
        ],
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('sends the changed line', (tester) async {
      await open(tester);
      FilledButton send() =>
          tester.widget(find.widgetWithText(FilledButton, 'Send'));
      expect(send().onPressed, isNull, reason: 'nothing changed yet');
      await tester.enterText(find.byType(TextField).first, 'Thus have I heard');
      await tester.pumpAndSettle();
      expect(find.byType(DiffText), findsOneWidget);
      await tester.tap(find.text('Better term'));
      await tester.pumpAndSettle();
      await shot('app-suggest');
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(fake.sent!.text, 'Thus have I heard');
      expect(fake.sent!.seen, 'Thus I heard');
      expect(fake.sent!.reason, 'term');
      expect(fake.sent!.lang, 'en');
      expect(find.byType(SuggestCorrectionDialog), findsNothing);
      expect(find.textContaining('Thank you!'), findsOneWidget);
    });

    testWidgets('the other language has its own text', (tester) async {
      await open(tester);
      await tester.tap(find.text('TH'));
      await tester.pumpAndSettle();
      expect(find.text('ข้าพเจ้าได้ฟัง'), findsOneWidget);
    });

    testWidgets('signed out is asked to sign in', (tester) async {
      await open(tester, signedIn: false);
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Send'), findsNothing);
    });
  });
}
