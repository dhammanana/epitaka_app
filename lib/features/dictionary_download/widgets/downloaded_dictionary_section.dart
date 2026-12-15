import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../dictionary/providers/dictionary_font_scale_provider.dart';
import '../../dictionary/widgets/dictionary_collapsible_card.dart';
import '../../dictionary/widgets/dictionary_search_shared.dart';
import '../providers/dictionary_definitions_provider.dart';

/// Shows the definitions of one downloaded dictionary for [searchWord].
/// Hidden when the dictionary has no entry for the word.
class DownloadedDictionarySection extends ConsumerWidget {
  const DownloadedDictionarySection({
    super.key,
    required this.itemId,
    required this.dictName,
    required this.searchWord,
    required this.colors,
  });

  /// Shared-list id (`dl_<languageCode>_<versionKey>`).
  final String itemId;
  final String dictName;
  final String searchWord;
  final ColorScheme colors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dictId = itemId.startsWith('dl_') ? itemId.substring(3) : itemId;
    final defsAsync = ref.watch(
      downloadedDictionaryDefinitionProvider(
        DownloadedDictionaryLookupKey(dictId, searchWord),
      ),
    );
    final pali = ref.watch(dictionaryPaliProvider);

    return defsAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (definitions) {
        final bodies = definitions
            .map((d) => d['definition'] as String? ?? '')
            .where((s) => s.trim().isNotEmpty)
            .toList();
        if (bodies.isEmpty) return const SizedBox.shrink();
        final style = TextStyle(
          fontSize: (pali.fontSize * 0.8).clamp(kDictionaryMinTextSize, 24.0),
          height: pali.lineHeight,
          color: colors.onSurface,
          fontFamily: pali.fontFamily.fontFamily,
        );
        return DictionaryCollapsibleCard(
          dictionaryKey: itemId,
          title: dictName,
          icon: Icons.book,
          colors: colors,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final body in bodies)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: DictHtmlContent(html: body, baseStyle: style),
                ),
            ],
          ),
        );
      },
    );
  }
}
