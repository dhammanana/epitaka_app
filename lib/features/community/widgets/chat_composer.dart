// lib/features/community/widgets/chat_composer.dart
//
// The text field of the open group, with the message being answered or edited
// above it.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/app_localizations.dart';
import '../../../core/utils/platform_info.dart';
import '../providers/chat_provider.dart';
import '../services/chat_service.dart';
import 'chat_message_tile.dart';

/// What the next message belongs to.
typedef ChatDraft = ({ChatMessage message, bool edit});
final chatDraftProvider = StateProvider.autoDispose<ChatDraft?>((ref) => null);

class ChatComposer extends ConsumerStatefulWidget {
  const ChatComposer({super.key});

  @override
  ConsumerState<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends ConsumerState<ChatComposer> {
  final _text = TextEditingController();
  late final _focus = FocusNode(onKeyEvent: _onKey);
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// With a keyboard Enter sends and Shift+Enter starts a new line; on phones
  /// Enter is a new line.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!PlatformInfo.isDesktop ||
        event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.enter ||
        HardwareKeyboard.instance.isShiftPressed ||
        _text.value.composing.isValid) {
      return KeyEventResult.ignored;
    }
    _send();
    return KeyEventResult.handled;
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _busy) return;
    final draft = ref.read(chatDraftProvider);
    final notifier = ref.read(chatProvider.notifier);
    setState(() => _busy = true);
    final ok = await runChatAction(
      context,
      () => draft != null && draft.edit
          ? notifier.edit(draft.message, body)
          : notifier.send(body, replyTo: draft?.message.id),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    _text.clear();
    ref.read(chatDraftProvider.notifier).state = null;
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);
    final draft = ref.watch(chatDraftProvider);
    ref.listen(chatDraftProvider, (before, now) {
      if (now != null && now.edit) {
        _text.text = now.message.body;
      } else if (before != null && before.edit) {
        _text.clear();
      }
      if (now != null) _focus.requestFocus();
    });
    final person = draft == null
        ? null
        : ref.watch(chatProvider.select((c) => c.people[draft.message.userId]));
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (draft != null)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.only(left: 12),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest.withValues(alpha: 0.6),
                border: Border(left: BorderSide(color: colors.primary, width: 3)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      draft.edit
                          ? loc.t('Edit message')
                          : '${person?.name ?? ''}: ${draft.message.body}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    tooltip: loc.cancel,
                    onPressed: () =>
                        ref.read(chatDraftProvider.notifier).state = null,
                  ),
                ],
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  focusNode: _focus,
                  minLines: 1,
                  maxLines: 6,
                  maxLength: 2000,
                  textCapitalization: TextCapitalization.sentences,
                  buildCounter:
                      (
                        _, {
                        required currentLength,
                        required isFocused,
                        maxLength,
                      }) => currentLength > 1800
                      ? Text('$currentLength / $maxLength')
                      : null,
                  decoration: InputDecoration(
                    hintText: loc.t('Write a message'),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 13,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ValueListenableBuilder(
                valueListenable: _text,
                builder: (context, value, _) => IconButton.filled(
                  icon: const Icon(Icons.send_rounded, size: 20),
                  tooltip: loc.t('Send'),
                  onPressed: _busy || value.text.trim().isEmpty ? null : _send,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
