// lib/features/community/screens/chat_screen.dart
//
// Community chat: the groups, and the messages of the open one. Side by side
// on wide windows, one after the other on phones. Reading needs no account.
// Groups are made and ordered on the website (epitaka.org/chat).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/app_localizations.dart';
import '../../annotations/providers/annotations_provider.dart';
import '../providers/chat_provider.dart';
import '../widgets/chat_composer.dart';
import '../widgets/chat_message_tile.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  static const _wide = 760.0;
  bool _busy = false;

  Future<void> _signIn() async {
    setState(() => _busy = true);
    final ok = await ref.read(authServiceProvider).signInWithGoogle();
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) _say(AppLocalizations.of(context).signInFailed);
  }

  void _say(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _settings(ChatState chat) async {
    final loc = AppLocalizations.of(context);
    final name = TextEditingController(text: chat.me!.name);
    final wanted = await showDialog<String>(
      context: context,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          final now = ref.watch(chatProvider);
          return AlertDialog(
            title: Text(loc.t('Chat settings')),
            scrollable: true,
            content: SizedBox(
              width: 400,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: name,
                    maxLength: 60,
                    decoration: InputDecoration(
                      labelText: loc.t('Name shown in the chat'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  if (now.blocked.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      loc.t('Blocked people'),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    for (final id in now.blocked)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(now.people[id]?.name ?? '…'),
                        trailing: TextButton(
                          onPressed: () => runChatAction(
                            context,
                            () => ref
                                .read(chatProvider.notifier)
                                .setBlocked(id, false),
                          ),
                          child: Text(loc.t('Unblock')),
                        ),
                      ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(loc.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(name.text.trim()),
                child: Text(loc.save),
              ),
            ],
          );
        },
      ),
    );
    if (!mounted || wanted == null || wanted.isEmpty) return;
    if (wanted == chat.me!.name) return;
    await runChatAction(
      context,
      () => ref.read(chatProvider.notifier).rename(wanted),
    );
  }

  Widget _groupList(ChatState chat) {
    final colors = Theme.of(context).colorScheme;
    final groups = [
      for (final g in chat.groups)
        if (!g.archived || (chat.me?.isStaff ?? false)) g,
    ];
    return RefreshIndicator(
      onRefresh: () => ref.read(chatProvider.notifier).start(chat.me?.id),
      child: ListView.builder(
        padding: const EdgeInsets.all(10),
        itemCount: groups.length,
        itemBuilder: (context, i) {
          final g = groups[i];
          final unread = chat.unread[g.id] ?? 0;
          return Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              selected: g.id == chat.group?.id,
              selectedTileColor: colors.primaryContainer.withValues(alpha: 0.4),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              leading: Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(g.icon, style: const TextStyle(fontSize: 20)),
              ),
              title: Text(
                g.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: g.description.isEmpty
                  ? null
                  : Text(
                      g.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
              trailing: unread == 0
                  ? null
                  : Badge(
                      label: Text(unread > 99 ? '99+' : '$unread'),
                      backgroundColor: colors.primary,
                      textColor: colors.onPrimary,
                    ),
              onTap: () => ref.read(chatProvider.notifier).open(g),
            ),
          );
        },
      ),
    );
  }

  Widget _notice(IconData icon, String text, {Widget? action}) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 44, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 14),
          Text(text, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 16), action],
        ],
      ),
    ),
  );

  Widget _thread(ChatState chat) {
    final loc = AppLocalizations.of(context);
    final group = chat.group;
    if (group == null) return _notice(Icons.forum_outlined, loc.t('Choose a group'));
    final staff = chat.me?.isStaff ?? false;
    final Widget footer;
    if (chat.me == null) {
      footer = Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
        child: Column(
          children: [
            Text(
              loc.t(
                'Sign in to write. Please be kind: no spam and nothing offensive.',
              ),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busy ? null : _signIn,
              child: Text(loc.signIn),
            ),
          ],
        ),
      );
    } else if (group.archived || (group.readOnly && !staff)) {
      footer = Padding(
        padding: const EdgeInsets.all(16),
        child: Text(loc.t('Only moderators can write here.')),
      );
    } else {
      footer = ChatComposer(key: ValueKey(group.id));
    }
    return Column(
      children: [
        Expanded(child: _messages(chat)),
        SafeArea(top: false, child: footer),
      ],
    );
  }

  Widget _messages(ChatState chat) {
    final loc = AppLocalizations.of(context);
    final all = chat.messages;
    if (all == null) return const Center(child: CircularProgressIndicator());
    if (all.isEmpty && chat.failed) return _offline(chat);
    final shown = [
      for (final m in all)
        if (!chat.blocked.contains(m.userId)) m,
    ];
    if (shown.isEmpty) {
      return _notice(Icons.chat_bubble_outline, loc.t('No messages yet'));
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.extentAfter < 400) {
          ref.read(chatProvider.notifier).loadOlder();
        }
        return false;
      },
      // Reversed: the newest message sits at the bottom and stays there.
      child: ListView.builder(
        reverse: true,
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
        itemCount: shown.length,
        itemBuilder: (context, i) {
          final at = shown.length - 1 - i;
          final m = shown[at];
          final before = at > 0 ? shown[at - 1] : null;
          final newDay =
              before == null ||
              !DateUtils.isSameDay(before.createdAt, m.createdAt);
          return ChatMessageTile(
            key: ValueKey(m.id),
            message: m,
            newDay: newDay,
            startsBlock:
                newDay ||
                before.userId != m.userId ||
                m.createdAt.difference(before.createdAt).inMinutes >= 5,
          );
        },
      ),
    );
  }

  Widget _offline(ChatState chat) {
    final loc = AppLocalizations.of(context);
    return _notice(
      Icons.cloud_off_outlined,
      loc.t('The chat cannot be reached right now.'),
      action: OutlinedButton(
        onPressed: () {
          final notifier = ref.read(chatProvider.notifier);
          chat.group == null
              ? notifier.start(ref.read(currentUserProvider)?.id)
              : notifier.open(chat.group);
        },
        child: Text(loc.t('Try again')),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final chat = ref.watch(chatProvider);
    final wide = MediaQuery.sizeOf(context).width >= _wide;
    final inThread = chat.group != null && !wide;
    void leaveThread() => ref.read(chatProvider.notifier).open(null);

    final Widget body;
    if (chat.loading && chat.groups.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (chat.groups.isEmpty) {
      body = _offline(chat);
    } else if (wide) {
      body = Row(
        children: [
          SizedBox(width: 300, child: _groupList(chat)),
          const VerticalDivider(width: 1),
          Expanded(child: _thread(chat)),
        ],
      );
    } else {
      body = inThread ? _thread(chat) : _groupList(chat);
    }

    return PopScope(
      canPop: !inThread,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) leaveThread();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              inThread ? leaveThread() : Navigator.of(context).maybePop(),
        },
        child: Scaffold(
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: () {
                if (inThread) {
                  leaveThread();
                } else if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/');
                }
              },
            ),
            title: Text(
              inThread
                  ? '${chat.group!.icon}  ${chat.group!.name}'
                  : loc.t('Community chat'),
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              if (chat.me != null)
                IconButton(
                  icon: const Icon(Icons.manage_accounts_outlined),
                  tooltip: loc.t('Chat settings'),
                  onPressed: () => _settings(chat),
                ),
            ],
          ),
          body: body,
        ),
      ),
    );
  }
}
