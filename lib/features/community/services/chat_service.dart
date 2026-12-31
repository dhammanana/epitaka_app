// lib/features/community/services/chat_service.dart
//
// The community chat on Supabase. Everybody may read; all writing goes
// through database functions (supabase/migrations/0002_chat.sql) that hold the
// rules: limits, roles, reports and bans.

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

@immutable
class ChatGroup {
  final int id;
  final String name;
  final String description;
  final String icon;
  final String? lang;
  final bool readOnly;
  final bool archived;

  const ChatGroup({
    required this.id,
    required this.name,
    this.description = '',
    this.icon = '💬',
    this.lang,
    this.readOnly = false,
    this.archived = false,
  });

  factory ChatGroup.fromJson(Map<String, dynamic> j) => ChatGroup(
    id: j['id'] as int,
    name: j['name'] as String,
    description: j['description'] as String? ?? '',
    icon: j['icon'] as String? ?? '💬',
    lang: j['lang'] as String?,
    readOnly: j['read_only'] as bool? ?? false,
    archived: j['archived'] as bool? ?? false,
  );
}

@immutable
class ChatPerson {
  final String id;
  final String name;
  final String avatarUrl;
  final String role;

  const ChatPerson({
    required this.id,
    required this.name,
    this.avatarUrl = '',
    this.role = 'member',
  });

  bool get isStaff => role == 'admin' || role == 'moderator';

  factory ChatPerson.fromJson(Map<String, dynamic> j) => ChatPerson(
    id: j['user_id'] as String,
    name: j['display_name'] as String,
    avatarUrl: j['avatar_url'] as String? ?? '',
    role: j['role'] as String? ?? 'member',
  );
}

/// A line of a book that a message is about.
@immutable
class ChatPassage {
  final String lang;
  final String bookId;
  final int paraId;
  final int lineId;
  final String quote;

  const ChatPassage({
    required this.lang,
    required this.bookId,
    required this.paraId,
    required this.lineId,
    this.quote = '',
  });

  static ChatPassage? fromJson(Object? json) {
    if (json is! Map) return null;
    final para = int.tryParse('${json['para_id']}');
    final book = json['book_id'];
    if (para == null || book is! String || book.isEmpty) return null;
    return ChatPassage(
      lang: '${json['lang'] ?? 'en'}',
      bookId: book,
      paraId: para,
      lineId: int.tryParse('${json['line_id']}') ?? 1,
      quote: '${json['quote'] ?? ''}',
    );
  }

  Map<String, dynamic> toJson() => {
    'lang': lang,
    'book_id': bookId,
    'para_id': paraId,
    'line_id': lineId,
    'quote': quote.length > 300 ? quote.substring(0, 300) : quote,
  };
}

@immutable
class ChatMessage {
  final int id;
  final int groupId;
  final String userId;
  final String body;
  final int? replyTo;
  final ChatPassage? passage;
  final String status;
  final DateTime createdAt;
  final bool edited;

  const ChatMessage({
    required this.id,
    required this.groupId,
    required this.userId,
    required this.body,
    required this.createdAt,
    this.replyTo,
    this.passage,
    this.status = 'visible',
    this.edited = false,
  });

  bool get isVisible => status == 'visible';

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
    id: j['id'] as int,
    groupId: j['group_id'] as int,
    userId: j['user_id'] as String,
    body: j['body'] as String? ?? '',
    replyTo: j['reply_to'] as int?,
    passage: ChatPassage.fromJson(j['passage']),
    status: j['status'] as String? ?? 'visible',
    createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
    edited: j['edited_at'] != null,
  );
}

/// A refusal in words meant for the user (too many messages, banned, …).
class ChatRefused implements Exception {
  final String message;
  const ChatRefused(this.message);
}

class ChatService {
  const ChatService();

  static const pageSize = 50;

  SupabaseClient get _db => Supabase.instance.client;

  /// The functions raise P0001 with a message for people; everything else is
  /// a technical failure and stays one.
  Future<T> _rpc<T>(String name, [Map<String, dynamic>? args]) async {
    try {
      return await _db.rpc<T>(name, params: args);
    } on PostgrestException catch (e) {
      if (e.code == 'P0001') throw ChatRefused(e.message);
      rethrow;
    }
  }

  Future<List<ChatGroup>> groups() async {
    final rows = await _db
        .from('chat_groups')
        .select()
        .order('position', ascending: true)
        .order('id', ascending: true);
    return rows.map(ChatGroup.fromJson).toList();
  }

  /// Newest first; [before] pages back in time.
  Future<List<ChatMessage>> messages(int group, {int? before}) async {
    var query = _db.from('chat_messages').select().eq('group_id', group);
    if (before != null) query = query.lt('id', before);
    final rows = await query.order('id', ascending: false).limit(pageSize);
    return rows.map(ChatMessage.fromJson).toList();
  }

  Future<List<ChatPerson>> people(Iterable<String> ids) async {
    final rows = await _db
        .from('chat_profiles')
        .select()
        .inFilter('user_id', ids.toList());
    return rows.map(ChatPerson.fromJson).toList();
  }

  Future<ChatPerson> join() async =>
      ChatPerson.fromJson(await _rpc<Map<String, dynamic>>('chat_join'));

  Future<Set<String>> blocked() async {
    final rows = await _db.from('chat_blocks').select('blocked_id');
    return {for (final r in rows) r['blocked_id'] as String};
  }

  Future<Map<int, int>> unread() async {
    final rows = await _rpc<List<dynamic>>('chat_unread');
    return {
      for (final r in rows.cast<Map<String, dynamic>>())
        r['group_id'] as int: r['unread'] as int,
    };
  }

  Future<ChatMessage> send(
    int group,
    String body, {
    int? replyTo,
    ChatPassage? passage,
  }) async => ChatMessage.fromJson(
    await _rpc<Map<String, dynamic>>('chat_send', {
      'p_group': group,
      'p_body': body,
      'p_reply_to': replyTo,
      'p_passage': passage?.toJson(),
    }),
  );

  Future<void> edit(int message, String body) =>
      _rpc<void>('chat_edit', {'p_message': message, 'p_body': body});
  Future<void> delete(int message) =>
      _rpc<void>('chat_delete', {'p_message': message});
  Future<void> markRead(int group, int last) =>
      _rpc<void>('chat_mark_read', {'p_group': group, 'p_last': last});
  Future<void> report(int message, String reason) =>
      _rpc<void>('chat_report', {'p_message': message, 'p_reason': reason});
  Future<void> block(String user, {bool blocked = true}) =>
      _rpc<void>('chat_block', {'p_user': user, 'p_blocked': blocked});
  Future<void> rename(String name) =>
      _rpc<void>('chat_rename', {'new_name': name});
  Future<void> ban(String user, int days) =>
      _rpc<void>('chat_ban', {'p_user': user, 'p_days': days});

  /// Removes the account with its notes and messages from Supabase.
  Future<void> deleteAccount() => _rpc<void>('delete_my_account');

  /// Calls [onMessage] for every new or changed message and [onConnected] each
  /// time the live connection (re)starts, to catch up. Returns the way to stop.
  Future<void> Function() listen({
    required void Function(ChatMessage message, bool isNew) onMessage,
    required void Function(bool connected) onConnected,
  }) {
    final db = _db;
    final channel = db.channel('chat');
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'chat_messages',
          callback: (change) {
            if (change.eventType == PostgresChangeEvent.delete) return;
            onMessage(
              ChatMessage.fromJson(change.newRecord),
              change.eventType == PostgresChangeEvent.insert,
            );
          },
        )
        .subscribe(
          (status, _) => onConnected(status == RealtimeSubscribeStatus.subscribed),
        );
    return () async {
      await db.removeChannel(channel);
    };
  }
}
