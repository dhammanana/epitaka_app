// lib/features/community/widgets/suggest_correction_dialog.dart
//
// "Suggest correction" for one translation line: change the text, see what
// changes, send it to the reviewers of epitaka.org.

import 'package:drift/drift.dart' show Variable;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/database_provider.dart';
import '../../../core/utils/app_localizations.dart';
import '../../annotations/providers/annotations_provider.dart';
import '../services/suggestion_service.dart';
import '../services/text_diff.dart';

final suggestionServiceProvider = Provider<SuggestionService>(
  (ref) => SuggestionService.instance,
);

/// One line as (Pāli, translation), or null when it has no translation.
typedef LineKey = ({String lang, String bookId, int paraId, int lineId});
final translationLineProvider = FutureProvider.autoDispose
    .family<({String pali, String text})?, LineKey>((ref, key) async {
      final db = await ref.watch(translationDbProvider(key.lang).future);
      if (db == null) return null;
      final where = [
        Variable<String>(key.bookId),
        Variable<int>(key.paraId),
        Variable<int>(key.lineId),
      ];
      const filter = 'WHERE book_id = ? AND para_id = ? AND line_id = ?';
      final rows = await db
          .customSelect(
            'SELECT translation FROM sentences $filter',
            variables: where,
          )
          .get();
      if (rows.isEmpty) return null;
      var pali = '';
      try {
        final main = await ref.watch(epitakaDbProvider.future);
        final found = await main
            .customSelect(
              'SELECT pali FROM sentences $filter',
              variables: where,
            )
            .get();
        if (found.isNotEmpty) {
          pali = (found.first.data['pali'] as String?) ?? '';
        }
      } catch (_) {
        // The Pāli line is only a help here.
      }
      return (
        pali: pali.replaceAll(RegExp(r'<[^>]*>|\*'), '').trim(),
        text: plainTranslation(
          (rows.first.data['translation'] as String?) ?? '',
        ),
      );
    });

Future<void> showSuggestCorrectionDialog(
  BuildContext context, {
  required List<String> langs,
  required String bookId,
  required int paraId,
  required int lineId,
}) => showDialog<void>(
  context: context,
  builder: (_) => SuggestCorrectionDialog(
    langs: langs,
    bookId: bookId,
    paraId: paraId,
    lineId: lineId,
  ),
);

class SuggestCorrectionDialog extends ConsumerStatefulWidget {
  /// The translations on screen; the first one is chosen at the start.
  final List<String> langs;
  final String bookId;
  final int paraId;
  final int lineId;

  const SuggestCorrectionDialog({
    super.key,
    required this.langs,
    required this.bookId,
    required this.paraId,
    required this.lineId,
  });

  @override
  ConsumerState<SuggestCorrectionDialog> createState() =>
      _SuggestCorrectionDialogState();
}

class _SuggestCorrectionDialogState
    extends ConsumerState<SuggestCorrectionDialog> {
  final _text = TextEditingController();
  final _note = TextEditingController();
  late String _lang = widget.langs.first;

  /// The language whose line is in the text field.
  String? _filledFor;
  String _reason = '';
  bool _busy = false;
  String? _error;

  LineKey get _key => (
    lang: _lang,
    bookId: widget.bookId,
    paraId: widget.paraId,
    lineId: widget.lineId,
  );

  @override
  void dispose() {
    _text.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    setState(() => _busy = true);
    final ok = await ref.read(authServiceProvider).signInWithGoogle();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = ok ? null : AppLocalizations.of(context).signInFailed;
    });
  }

  Future<void> _send(String seen) async {
    final loc = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(suggestionServiceProvider)
        .send(
          Suggestion(
            lang: _lang,
            bookId: widget.bookId,
            paraId: widget.paraId,
            lineId: widget.lineId,
            seen: seen,
            text: _text.text.trim(),
            reason: _reason,
            note: _note.text.trim(),
          ),
        );
    if (!mounted) return;
    final done = switch (result.outcome) {
      SendOutcome.sent => loc.t('Thank you! Your suggestion was sent.'),
      SendOutcome.queued => loc.t(
        'No connection. Your suggestion will be sent later.',
      ),
      _ => null,
    };
    if (done != null) {
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text(done)));
      return;
    }
    setState(() {
      _busy = false;
      _error = result.outcome == SendOutcome.signInNeeded
          ? loc.t('Please sign in again.')
          : result.message ?? loc.t('The suggestion could not be sent.');
    });
  }

  Widget _body(
    BuildContext context,
    ({String pali, String text}) line,
    bool signedIn,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final loc = AppLocalizations.of(context);
    if (_filledFor != _lang) {
      _filledFor = _lang;
      _text.text = line.text;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (line.pali.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
              line.pali,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        TextField(
          controller: _text,
          minLines: 2,
          maxLines: 8,
          maxLength: 20000,
          buildCounter:
              (_, {required currentLength, required isFocused, maxLength}) =>
                  null,
          decoration: InputDecoration(
            labelText: loc.t('Your translation'),
            border: const OutlineInputBorder(),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: _text,
          builder: (context, value, _) {
            final changed = value.text.trim();
            if (changed.isEmpty || changed == line.text.trim()) {
              return const SizedBox.shrink();
            }
            return Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: DiffText(before: line.text, after: changed),
            );
          },
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final MapEntry(:key, :value) in kSuggestionReasons.entries)
              ChoiceChip(
                label: Text(loc.t(value)),
                selected: _reason == key,
                visualDensity: VisualDensity.compact,
                onSelected: (on) => setState(() => _reason = on ? key : ''),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          minLines: 1,
          maxLines: 4,
          maxLength: 1000,
          buildCounter:
              (_, {required currentLength, required isFocused, maxLength}) =>
                  null,
          decoration: InputDecoration(
            labelText: loc.t('Note for the reviewer (optional)'),
            border: const OutlineInputBorder(),
          ),
        ),
        if (!signedIn)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              loc.t('Sign in to send it. Your name is shown to the reviewers.'),
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_error!, style: TextStyle(color: colors.error)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final line = ref.watch(translationLineProvider(_key));
    final signedIn = ref.watch(authProvider).valueOrNull?.isSignedIn ?? false;
    final text = line.valueOrNull?.text;
    return AlertDialog(
      title: Text(loc.t('Suggest correction')),
      scrollable: true,
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.langs.length > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: SegmentedButton<String>(
                  segments: [
                    for (final code in widget.langs)
                      ButtonSegment(value: code, label: Text(code.toUpperCase())),
                  ],
                  selected: {_lang},
                  onSelectionChanged: (s) => setState(() => _lang = s.first),
                ),
              ),
            line.when(
              data: (data) => data == null
                  ? Text(loc.t('This line has no translation.'))
                  : _body(context, data, signedIn),
              loading: () => const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, _) => Text(loc.t('This line has no translation.')),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(loc.cancel),
        ),
        if (!signedIn)
          FilledButton(
            onPressed: _busy ? null : _signIn,
            child: Text(loc.signIn),
          )
        else
          ValueListenableBuilder(
            valueListenable: _text,
            builder: (context, value, _) {
              final changed = value.text.trim();
              final ready =
                  text != null &&
                  !_busy &&
                  changed.isNotEmpty &&
                  changed != text.trim();
              return FilledButton(
                onPressed: ready ? () => _send(text) : null,
                child: Text(loc.t('Send')),
              );
            },
          ),
      ],
    );
  }
}

/// [after] with the words it adds and removes marked.
class DiffText extends StatelessWidget {
  final String before;
  final String after;

  const DiffText({super.key, required this.before, required this.after});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final add = dark ? const Color(0xFF8ED3A6) : const Color(0xFF2C7A4B);
    final remove = dark ? const Color(0xFFF2A097) : const Color(0xFFB3372C);
    return Text.rich(
      TextSpan(
        children: [
          for (final part in diffText(before, after))
            TextSpan(
              text: part.text,
              style: switch (part.kind) {
                DiffKind.same => null,
                DiffKind.added => TextStyle(
                  color: add,
                  backgroundColor: add.withValues(alpha: 0.12),
                  fontWeight: FontWeight.w600,
                ),
                DiffKind.removed => TextStyle(
                  color: remove,
                  backgroundColor: remove.withValues(alpha: 0.1),
                  decoration: TextDecoration.lineThrough,
                ),
              },
            ),
        ],
      ),
    );
  }
}
