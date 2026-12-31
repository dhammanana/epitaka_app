// lib/features/community/widgets/chat_message_tile.dart
//
// One chat message with its writer, the message it answers, the passage it is
// about, and its menu (reply, copy, edit, delete, report, block, ban).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/utils/app_localizations.dart';
import '../../../router/app_router.dart' show AppRoutes;
import '../../reader/providers/reader_tabs_provider.dart';
import '../../sutta_jump/services/open_sutta.dart' show suttaBookName;
import '../providers/chat_provider.dart';
import '../services/chat_service.dart';
import 'chat_composer.dart' show chatDraftProvider;

/// Runs [action]; a failure becomes a snack bar. True when it worked.
Future<bool> runChatAction(
  BuildContext context,
  Future<void> Function() action, {
  String? done,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = AppLocalizations.of(
    context,
  ).t('The chat cannot be reached right now.');
  try {
    await action();
    if (done != null) messenger.showSnackBar(SnackBar(content: Text(done)));
    return true;
  } on ChatRefused catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(failed)));
  }
  return false;
}

class ChatMessageTile extends ConsumerWidget {
  final ChatMessage message;
  final bool newDay;

  /// First of several messages of one person: shows the name and picture.
  final bool startsBlock;

  const ChatMessageTile({
    super.key,
    required this.message,
    required this.newDay,
    required this.startsBlock,
  });

  static final _url = RegExp(r'https?://[^\s<>"]+');

  Future<void> _openPassage(BuildContext context, ChatPassage p) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final name = await suttaBookName(container, p.bookId);
    if (!context.mounted) return;
    container
        .read(readerTabsProvider.notifier)
        .openTab(
          ReaderTabInfo(
            bookId: p.bookId,
            bookName: name,
            initialParaId: p.paraId,
            initialLineId: p.lineId,
          ),
        );
    context.go(AppRoutes.reader);
  }

  Future<void> _menu(BuildContext context, WidgetRef ref, Offset at) async {
    final loc = AppLocalizations.of(context);
    final chat = ref.read(chatProvider);
    final notifier = ref.read(chatProvider.notifier);
    final me = chat.me;
    final writer = chat.people[message.userId];
    final mine = me?.id == message.userId;
    final staff = me?.isStaff ?? false;
    final screen = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(at & Size.zero, Offset.zero & screen.size),
      items: [
        if (me != null) PopupMenuItem(value: 'reply', child: Text(loc.t('Reply'))),
        PopupMenuItem(value: 'copy', child: Text(loc.copy)),
        if (mine) PopupMenuItem(value: 'edit', child: Text(loc.t('Edit message'))),
        if (mine || staff)
          PopupMenuItem(value: 'delete', child: Text(loc.delete)),
        if (me != null && !mine) ...[
          PopupMenuItem(value: 'report', child: Text(loc.t('Report'))),
          PopupMenuItem(value: 'block', child: Text(loc.t('Block this person'))),
          if (staff && !(writer?.isStaff ?? false)) ...[
            const PopupMenuItem(value: 'ban7', child: Text('Ban for 1 week')),
            const PopupMenuItem(value: 'ban', child: Text('Ban for good')),
          ],
        ],
      ],
    );
    if (choice == null || !context.mounted) return;
    switch (choice) {
      case 'reply' || 'edit':
        ref.read(chatDraftProvider.notifier).state = (
          message: message,
          edit: choice == 'edit',
        );
      case 'copy':
        await Clipboard.setData(ClipboardData(text: message.body));
      case 'delete':
        if (await _sure(context, loc.t('Delete this message?')) &&
            context.mounted) {
          await runChatAction(context, () => notifier.delete(message));
        }
      case 'report':
        final reason = await _askReason(context);
        if (reason != null && context.mounted) {
          await runChatAction(
            context,
            () => notifier.report(message, reason),
            done: loc.t('Thank you. A moderator will look at it.'),
          );
        }
      case 'block':
        await runChatAction(
          context,
          () => notifier.setBlocked(message.userId, true),
          done: loc.t('Blocked. You can undo this in the chat settings.'),
        );
      case 'ban7' || 'ban':
        if (await _sure(context, 'Ban ${writer?.name ?? ''}?') &&
            context.mounted) {
          await runChatAction(
            context,
            () => notifier.ban(message.userId, choice == 'ban' ? 36500 : 7),
            done: 'Banned',
          );
        }
    }
  }

  Future<bool> _sure(BuildContext context, String question) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(question),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(AppLocalizations.of(context).cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(MaterialLocalizations.of(context).okButtonLabel),
            ),
          ],
        ),
      ) ??
      false;

  Future<String?> _askReason(BuildContext context) {
    final loc = AppLocalizations.of(context);
    var reason = '';
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(loc.t('Report')),
        content: TextField(
          autofocus: true,
          maxLength: 300,
          onChanged: (v) => reason = v,
          decoration: InputDecoration(
            labelText: loc.t('What is wrong with this message?'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(loc.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(reason.trim()),
            child: Text(loc.t('Report')),
          ),
        ],
      ),
    );
  }

  /// The body with tappable web links.
  Widget _body(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final spans = <InlineSpan>[];
    var from = 0;
    for (final m in _url.allMatches(message.body)) {
      final url = m[0]!.replaceFirst(RegExp(r'[).,;:!?]+$'), '');
      spans
        ..add(TextSpan(text: message.body.substring(from, m.start)))
        ..add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: InkWell(
              onTap: () => launchUrl(
                Uri.parse(url),
                mode: LaunchMode.externalApplication,
              ),
              child: Text(
                url,
                style: TextStyle(
                  color: colors.primary,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ),
        );
      from = m.start + url.length;
    }
    spans.add(TextSpan(text: message.body.substring(from)));
    return Text.rich(TextSpan(children: spans));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final loc = AppLocalizations.of(context);
    final material = MaterialLocalizations.of(context);
    final person = ref.watch(
      chatProvider.select((c) => c.people[message.userId]),
    );
    final mine = ref.watch(
      chatProvider.select((c) => c.me?.id == message.userId),
    );
    final source = message.replyTo == null
        ? null
        : ref.watch(
            chatProvider.select(
              (c) => c.messages
                  ?.where((m) => m.id == message.replyTo && m.isVisible)
                  .firstOrNull,
            ),
          );
    final sourceName = source == null
        ? null
        : ref.watch(chatProvider.select((c) => c.people[source.userId]?.name));
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final passage = message.passage;

    final bubble = Container(
      constraints: const BoxConstraints(maxWidth: 560),
      padding: const EdgeInsets.fromLTRB(13, 8, 13, 7),
      decoration: BoxDecoration(
        color: mine
            ? colors.primaryContainer.withValues(alpha: 0.55)
            : colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (startsBlock && !mine)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                [
                  person?.name ?? '…',
                  if (person?.isStaff ?? false) person!.role,
                ].join(' · '),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: colors.primary,
                ),
              ),
            ),
          if (!message.isVisible)
            Text(
              message.status == 'hidden'
                  ? loc.t('Hidden until a moderator has looked at it')
                  : loc.t('Message removed'),
              style: quiet?.copyWith(fontStyle: FontStyle.italic),
            )
          else ...[
            if (source != null)
              Container(
                margin: const EdgeInsets.only(bottom: 5),
                padding: const EdgeInsets.only(left: 8),
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: colors.primary, width: 3),
                  ),
                ),
                child: Text(
                  '${sourceName ?? ''}: ${source.body}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: quiet,
                ),
              ),
            if (passage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6, top: 2),
                child: Material(
                  color: colors.surface.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _openPassage(context, passage),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (passage.quote.isNotEmpty)
                            Text(
                              passage.quote,
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                            ),
                          Text(
                            '${passage.bookId} ${passage.paraId}.${passage.lineId}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            _body(context),
          ],
          const SizedBox(height: 2),
          Text(
            [
              if (message.edited && message.isVisible) loc.t('edited'),
              material.formatTimeOfDay(TimeOfDay.fromDateTime(message.createdAt)),
            ].join(' · '),
            style: quiet?.copyWith(fontSize: 11),
          ),
        ],
      ),
    );

    return Column(
      children: [
        if (newDay)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(material.formatMediumDate(message.createdAt), style: quiet),
          ),
        Padding(
          padding: EdgeInsets.only(top: startsBlock ? 10 : 3),
          child: Row(
            mainAxisAlignment: mine
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!mine)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: startsBlock
                      ? _Face(person: person)
                      : const SizedBox(width: 34),
                ),
              if (mine) const SizedBox(width: 40),
              Flexible(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onLongPressStart: message.isVisible
                      ? (d) => _menu(context, ref, d.globalPosition)
                      : null,
                  onSecondaryTapUp: message.isVisible
                      ? (d) => _menu(context, ref, d.globalPosition)
                      : null,
                  child: bubble,
                ),
              ),
              if (message.isVisible)
                // Reports and blocking must be easy to find, not only by
                // long press.
                Builder(
                  builder: (context) => IconButton(
                    icon: const Icon(Icons.more_vert, size: 18),
                    color: colors.outline,
                    visualDensity: VisualDensity.compact,
                    tooltip: material.moreButtonTooltip,
                    onPressed: () {
                      final box = context.findRenderObject()! as RenderBox;
                      _menu(
                        context,
                        ref,
                        box.localToGlobal(box.size.center(Offset.zero)),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Face extends StatelessWidget {
  final ChatPerson? person;
  const _Face({this.person});

  @override
  Widget build(BuildContext context) {
    final name = person?.name ?? '?';
    final hue = (person?.id ?? name).codeUnits.fold(7, (n, c) => (n * 31 + c) % 360);
    final letter = Text(
      name.characters.first.toUpperCase(),
      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
    );
    final url = person?.avatarUrl ?? '';
    return Container(
      width: 34,
      height: 34,
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: HSLColor.fromAHSL(1, hue.toDouble(), 0.38, 0.42).toColor(),
      ),
      child: url.startsWith('https://')
          ? Image.network(
              url,
              width: 34,
              height: 34,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => letter,
            )
          : letter,
    );
  }
}
