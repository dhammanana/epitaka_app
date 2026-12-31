// lib/features/community/providers/chat_provider.dart
//
// State of the open chat screen: groups, the open group with its messages,
// who I am, unread counts. Lives only while the screen is open.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../annotations/providers/annotations_provider.dart';
import '../services/chat_service.dart';

final chatServiceProvider = Provider<ChatService>((ref) => const ChatService());

@immutable
class ChatState {
  final bool loading;

  /// The chat could not be reached.
  final bool failed;
  final List<ChatGroup> groups;
  final ChatGroup? group;

  /// Messages of [group], oldest first; null while they load.
  final List<ChatMessage>? messages;
  final bool hasOlder;
  final Map<String, ChatPerson> people;
  final Set<String> blocked;
  final Map<int, int> unread;
  final ChatPerson? me;

  const ChatState({
    this.loading = true,
    this.failed = false,
    this.groups = const [],
    this.group,
    this.messages,
    this.hasOlder = false,
    this.people = const {},
    this.blocked = const {},
    this.unread = const {},
    this.me,
  });

  ChatState copyWith({
    bool? loading,
    bool? failed,
    List<ChatGroup>? groups,
    ChatGroup? Function()? group,
    List<ChatMessage>? Function()? messages,
    bool? hasOlder,
    Map<String, ChatPerson>? people,
    Set<String>? blocked,
    Map<int, int>? unread,
    ChatPerson? Function()? me,
  }) => ChatState(
    loading: loading ?? this.loading,
    failed: failed ?? this.failed,
    groups: groups ?? this.groups,
    group: group == null ? this.group : group(),
    messages: messages == null ? this.messages : messages(),
    hasOlder: hasOlder ?? this.hasOlder,
    people: people ?? this.people,
    blocked: blocked ?? this.blocked,
    unread: unread ?? this.unread,
    me: me == null ? this.me : me(),
  );
}

final chatProvider = StateNotifierProvider.autoDispose<ChatNotifier, ChatState>(
  (ref) {
    final notifier = ChatNotifier(ref.watch(chatServiceProvider));
    ref.listen(
      currentUserProvider.select((user) => user?.id),
      (_, id) => notifier.identify(id),
    );
    notifier.start(ref.read(currentUserProvider)?.id);
    return notifier;
  },
);

class ChatNotifier extends StateNotifier<ChatState> {
  ChatNotifier(this._service) : super(const ChatState());

  final ChatService _service;
  Future<void> Function()? _stop;
  Timer? _poll;
  bool _live = false;
  bool _loadingOlder = false;

  Future<void> start(String? userId) async {
    if (!mounted) return;
    state = state.copyWith(loading: true, failed: false);
    try {
      final groups = await _service.groups();
      if (!mounted) return;
      state = state.copyWith(loading: false, groups: groups);
      await identify(userId);
      if (!mounted || _stop != null) return;
      _stop = _service.listen(
        onMessage: _onMessage,
        onConnected: (connected) {
          if (connected && !_live) unawaited(catchUp());
          _live = connected;
        },
      );
      // Only while the live connection is down.
      _poll = Timer.periodic(const Duration(seconds: 20), (_) {
        if (!_live) unawaited(catchUp());
      });
    } catch (e) {
      debugPrint('[CHAT] start failed: $e');
      if (mounted) state = state.copyWith(loading: false, failed: true);
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    unawaited(_stop?.call());
    super.dispose();
  }

  Future<void> identify(String? userId) async {
    if (!mounted || userId == state.me?.id) return;
    if (userId == null) {
      state = state.copyWith(me: () => null, blocked: {}, unread: {});
      return;
    }
    try {
      final me = await _service.join();
      final blocked = await _service.blocked();
      final unread = await _service.unread();
      if (!mounted) return;
      state = state.copyWith(
        me: () => me,
        blocked: blocked,
        unread: {...unread}..remove(state.group?.id),
        people: {...state.people, me.id: me},
      );
    } catch (e) {
      debugPrint('[CHAT] sign-in to the chat failed: $e');
    }
  }

  Future<void> _needPeople(Iterable<ChatMessage> messages) async {
    final missing = {
      for (final m in messages)
        if (!state.people.containsKey(m.userId)) m.userId,
    };
    if (missing.isEmpty) return;
    final found = await _service.people(missing);
    if (!mounted) return;
    state = state.copyWith(
      people: {...state.people, for (final p in found) p.id: p},
    );
  }

  Future<void> open(ChatGroup? group) async {
    state = state.copyWith(group: () => group, messages: () => null);
    if (group == null) return;
    try {
      final rows = await _service.messages(group.id);
      await _needPeople(rows);
      if (!mounted || state.group?.id != group.id) return;
      state = state.copyWith(
        messages: () => rows.reversed.toList(),
        hasOlder: rows.length == ChatService.pageSize,
        failed: false,
      );
      _markRead();
    } catch (e) {
      debugPrint('[CHAT] messages failed: $e');
      if (mounted && state.group?.id == group.id) {
        state = state.copyWith(messages: () => const [], failed: true);
      }
    }
  }

  Future<void> loadOlder() async {
    final group = state.group, messages = state.messages;
    if (_loadingOlder || !state.hasOlder || group == null) return;
    if (messages == null || messages.isEmpty) return;
    _loadingOlder = true;
    try {
      final rows = await _service.messages(group.id, before: messages.first.id);
      await _needPeople(rows);
      if (!mounted || state.group?.id != group.id) return;
      state = state.copyWith(
        messages: () => [...rows.reversed, ...?state.messages],
        hasOlder: rows.length == ChatService.pageSize,
      );
    } catch (e) {
      debugPrint('[CHAT] older messages failed: $e');
    } finally {
      _loadingOlder = false;
    }
  }

  void _onMessage(ChatMessage message, bool isNew) {
    if (!mounted) return;
    if (message.groupId == state.group?.id) {
      unawaited(_take([message]));
    } else if (isNew &&
        state.me != null &&
        message.userId != state.me!.id &&
        !state.blocked.contains(message.userId)) {
      final n = state.unread[message.groupId] ?? 0;
      state = state.copyWith(unread: {...state.unread, message.groupId: n + 1});
    }
  }

  Future<void> _take(List<ChatMessage> rows) async {
    try {
      await _needPeople(rows);
    } catch (_) {
      // The name is shown once it can be read.
    }
    if (!mounted || state.messages == null) return;
    final byId = {
      for (final m in state.messages!) m.id: m,
      for (final m in rows)
        if (m.groupId == state.group?.id) m.id: m,
    };
    state = state.copyWith(
      messages: () => byId.values.toList()..sort((a, b) => a.id - b.id),
    );
    _markRead();
  }

  /// Fetch what the live connection may have missed.
  Future<void> catchUp() async {
    final group = state.group;
    if (!mounted || group == null) return;
    try {
      await _take(await _service.messages(group.id));
    } catch (_) {
      // Offline: the next round tries again.
    }
  }

  void _markRead() {
    final group = state.group, last = state.messages?.lastOrNull?.id;
    if (state.me == null || group == null || last == null) return;
    state = state.copyWith(unread: {...state.unread}..remove(group.id));
    unawaited(_service.markRead(group.id, last).catchError((Object _) {}));
  }

  Future<void> send(String body, {int? replyTo, ChatPassage? passage}) async {
    final group = state.group!;
    final sent = await _service.send(
      group.id,
      body,
      replyTo: replyTo,
      passage: passage,
    );
    await _take([sent]);
  }

  Future<void> edit(ChatMessage m, String body) async {
    await _service.edit(m.id, body);
    await catchUp();
  }

  Future<void> delete(ChatMessage m) async {
    await _service.delete(m.id);
    await catchUp();
  }

  Future<void> report(ChatMessage m, String reason) async {
    await _service.report(m.id, reason);
    await catchUp();
  }

  Future<void> setBlocked(String user, bool blocked) async {
    await _service.block(user, blocked: blocked);
    if (!mounted) return;
    state = state.copyWith(
      blocked: blocked
          ? {...state.blocked, user}
          : ({...state.blocked}..remove(user)),
    );
  }

  Future<void> ban(String user, int days) => _service.ban(user, days);

  Future<void> rename(String name) async {
    await _service.rename(name);
    final me = await _service.join();
    if (!mounted) return;
    state = state.copyWith(me: () => me, people: {...state.people, me.id: me});
  }
}
