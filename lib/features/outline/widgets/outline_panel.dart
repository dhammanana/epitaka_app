import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_localizations.dart';
import '../../../core/utils/pali_script_converter.dart';
import '../../../core/utils/pali_search_utils.dart';
import '../../../core/utils/velthuis.dart';
import '../../../shared/widgets/filter_list_nav.dart';
import '../../../shared/widgets/list_row_jump.dart';
import '../../../shared/widgets/pali_text.dart';
import '../../../shared/widgets/search_box_actions.dart';
import '../../../shared/widgets/search_box_decoration.dart';
import '../../reader/providers/reader_tabs_provider.dart';
import '../../search/services/regex_search.dart';
import '../models/outline_models.dart';
import '../models/outline_rows.dart';
import '../providers/outline_provider.dart';
import 'outline_section_sheet.dart';

class OutlinePanel extends ConsumerStatefulWidget {
  final bool autoFocus;

  const OutlinePanel({super.key, this.autoFocus = false});

  @override
  ConsumerState<OutlinePanel> createState() => _OutlinePanelState();
}

class _OutlinePanelState extends ConsumerState<OutlinePanel> {
  final _itemScrollController = ItemScrollController();
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  late final _nav = FilterListNav(
    boxNode: _searchFocusNode,
    onActivate: (i) {
      final tab = ref.read(readerTabsProvider).activeTab;
      if (tab != null && i < _found.length) {
        _openItem(tab.bookId, tab.bookName, _found[i]);
      }
    },
  );

  /// The sections the filter box found, in list order, for the Down-arrow
  /// path.
  List<OutlineItem> _found = const [];

  /// Jump to the current section when the list shows the tree: on open,
  /// after a tab change (new book) and when the filter box clears.
  bool _jumpDue = true;
  bool _wasTree = false;
  String? _jumpedForBook;

  String _searchQuery = '';
  final Set<int> _collapsedGroups = {};
  final Set<int> _collapsedSuttas = {};

  @override
  void initState() {
    super.initState();
    _nav.addListener(_onNavChanged);
    if (widget.autoFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocusNode.requestFocus();
      });
    }
  }

  void _onNavChanged() {
    if (mounted) setState(() {});
  }

  /// The Rx filter over the section titles: a regex job, so a runaway
  /// pattern ends as "too slow" instead of freezing (spec K).
  late final _rxFilter = RegexListFilter(() {
    if (mounted) setState(() {});
  });

  @override
  void dispose() {
    _rxFilter.dispose();
    _searchController.dispose();
    _nav.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _openItem(String bookId, String bookName, OutlineItem item) {
    showOutlineSectionSheet(
      context,
      ref,
      bookId: bookId,
      bookName: bookName,
      item: item,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);
    final script = ref.watch(settingsProvider.select((s) => s.paliScript));
    final activeTab = ref.watch(readerTabsProvider.select((s) => s.activeTab));

    if (activeTab == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppDimensions.lg),
          child: Text(
            loc.noBooksOpenShort,
            style: AppTypography.labelSmall.copyWith(
              color: colors.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final outlineAsync = ref.watch(outlineProvider(activeTab.bookId));
    // rx: the raw text stays the pattern; it matches titles with exact
    // diacritics (spec H). An invalid one filters to nothing.
    final rxOn = ref.watch(outlineRegexProvider);
    final patternError = rxOn && _searchQuery.trim().isNotEmpty
        ? regexError(_searchQuery)
        : null;

    return Column(
      children: [
        Padding(
          padding: searchBoxPadding(SearchBoxSize.panel),
          // The box is always there, like Library and Search: the sidebar
          // already names the panel (spec I).
          child: TextField(
            controller: _searchController,
            focusNode: _searchFocusNode,
            // `.m`, `.t`, `.n` are regex: rx keeps them as typed.
            inputFormatters: rxOn ? const [] : const [VelthuisInputFormatter()],
            style: searchBoxTextStyle(context),
            decoration: searchBoxDecoration(
              context,
              hintText: loc.searchContents,
              suffixIcon: SearchBoxSuffixActions(
                showClear: _searchQuery.isNotEmpty,
                onClear: () => setState(() {
                  _searchQuery = '';
                  _searchController.clear();
                }),
                regexOn: rxOn,
                onToggleRegex: () =>
                    ref.read(outlineRegexProvider.notifier).state = !rxOn,
              ),
              errorText: patternError != null
                  ? loc.invalidPattern(patternError)
                  : rxOn && _rxFilter.isTooSlow(_searchQuery)
                  ? loc.patternTooSlow
                  : null,
            ),
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
        ),
        Divider(color: colors.outlineVariant, height: 1),
        Expanded(
          child: outlineAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text(loc.errorMessage('$e'))),
            data: (groups) {
              if (groups.isEmpty) {
                return Center(
                  child: Text(
                    loc.noSectionsFound,
                    style: AppTypography.labelSmall.copyWith(
                      color: colors.onSurfaceVariant,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                );
              }
              final query = _searchQuery.trim().isEmpty
                  ? ''
                  : rxOn
                  ? _searchQuery
                  : normalizePaliFuzzy(_searchQuery.trim()).toLowerCase();
              // rx runs in a regex job (spec K); until it answers, and for
              // an invalid pattern, nothing matches.
              final rxText = rxOn ? query : '';
              final flat = [
                for (final g in groups)
                  for (final s in g.suttas) ...s.items,
              ];
              final hits = _rxFilter.hitsFor(
                rxText.isNotEmpty && patternError == null ? rxText : '',
                groups,
                () => [
                  for (final item in flat) [item.title.toLowerCase()],
                ],
              );
              final rxItems = Set<OutlineItem>.identity()
                ..addAll([
                  if (patternError == null && hits != null)
                    for (final i in hits) flat[i],
                ]);
              bool matches(OutlineItem item) => rxText.isNotEmpty
                  ? rxItems.contains(item)
                  : normalizePaliFuzzy(
                      item.title,
                    ).toLowerCase().contains(query);
              final rows = buildOutlineRows(
                groups,
                collapsedGroups: _collapsedGroups,
                collapsedSuttas: _collapsedSuttas,
                matches: matches,
                searching: query.isNotEmpty,
              );
              // With a query every row is a found section, in this order.
              _found = query.isEmpty
                  ? const []
                  : [
                      for (final row in rows)
                        if (row is OutlineItemRow) row.item,
                    ];
              _nav.count = _found.length;
              if (_nav.selected >= _found.length) _nav.selected = 0;

              final bookId = activeTab.bookId;
              final current = currentOutlineItem(
                groups,
                activeTab.currentParaId,
              );
              // Jump to the current row when the list shows the tree (spec
              // 2.3): on open, after a tab change, and when the box
              // clears. Never while the box has text, never after a
              // collapse; a hidden current row leaves the jump due for a
              // later build that has a row for it.
              // A tab change sets the jump due even when the new book has
              // no current row yet (no position, or hidden by a collapse):
              // the flag waits for a build that has one, also when the user
              // comes back.
              final tree = query.isEmpty;
              if (tree && (!_wasTree || _jumpedForBook != bookId)) {
                _jumpDue = true;
              }
              _wasTree = tree;
              _jumpedForBook = bookId;
              final rowIndex = tree
                  ? rows.indexWhere(
                      (r) => r is OutlineItemRow && identical(r.item, current),
                    )
                  : -1;
              if (tree && rowIndex >= 0 && _jumpDue) {
                _jumpDue = false;
                jumpListToRow(_itemScrollController, rowIndex);
              }

              return Focus(
                focusNode: _nav.listFocus,
                child: ScrollablePositionedList.builder(
                  itemScrollController: _itemScrollController,
                  padding: const EdgeInsets.fromLTRB(
                    AppDimensions.xs,
                    AppDimensions.sm,
                    AppDimensions.sm,
                    AppDimensions.sm,
                  ),
                  itemCount: rows.length,
                  itemBuilder: (context, i) => FilterNavRow(
                    selected: _nav.isSelected(i),
                    child: _buildRow(
                      rows[i],
                      current,
                      colors,
                      script,
                      bookId,
                      activeTab.bookName,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRow(
    OutlineRow row,
    OutlineItem? current,
    ColorScheme colors,
    Script script,
    String bookId,
    String bookName,
  ) {
    return switch (row) {
      OutlineGroupRow(:final group, :final index) => _PanelGroupHeader(
        title: group.title.isEmpty ? bookName : group.title,
        count: group.itemCount,
        collapsed: _collapsedGroups.contains(index),
        colors: colors,
        onTap: () {
          setState(() {
            if (!_collapsedGroups.remove(index)) {
              _collapsedGroups.add(index);
            }
          });
        },
      ),
      OutlineSuttaRow(:final sutta) =>
        _PanelSuttaLabel(title: sutta.title, colors: colors),
      OutlineItemRow(:final item) => _PanelItemTile(
        item: item,
        isCurrent: identical(item, current),
        colors: colors,
        script: script,
        onTap: () => _openItem(bookId, bookName, item),
      ),
    };
  }
}

class _PanelGroupHeader extends StatelessWidget {
  final String title;
  final int count;
  final bool collapsed;
  final ColorScheme colors;
  final VoidCallback onTap;

  const _PanelGroupHeader({
    required this.title,
    required this.count,
    required this.collapsed,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Material(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: [
                Icon(
                  collapsed ? Icons.chevron_right : Icons.expand_more,
                  size: 16,
                  color: colors.primary,
                ),
                const SizedBox(width: 2),
                Expanded(
                  child: Text(
                    title,
                    style: AppTypography.labelSmall.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '$count',
                  style: AppTypography.labelSmall.copyWith(
                    color: colors.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PanelSuttaLabel extends StatelessWidget {
  final String title;
  final ColorScheme colors;

  const _PanelSuttaLabel({required this.title, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 2, left: 4),
      child: Text(
        title.toUpperCase(),
        style: AppTypography.labelSmall.copyWith(
          color: colors.primary.withValues(alpha: 0.8),
          fontWeight: FontWeight.w700,
          fontSize: 10,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class _PanelItemTile extends StatelessWidget {
  final OutlineItem item;

  /// The section the reader is inside: title in the primary color, bold.
  final bool isCurrent;
  final ColorScheme colors;
  final Script script;
  final VoidCallback onTap;

  const _PanelItemTile({
    required this.item,
    required this.isCurrent,
    required this.colors,
    required this.script,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final title = item.title.isEmpty ? '—' : item.title;
    final titleStyle = AppTypography.labelSmall.copyWith(
      color: isCurrent ? colors.primary : colors.onSurface,
      fontWeight: isCurrent ? FontWeight.w700 : null,
      height: 1.4,
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 1),
              constraints: const BoxConstraints(minWidth: 28),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
              ),
              child: Text(
                '${item.paraId}',
                textAlign: TextAlign.center,
                style: AppTypography.labelSmall.copyWith(
                  color: colors.onSurfaceVariant,
                  fontSize: 10,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: item.translated
                  ? Text(title, style: titleStyle)
                  : PaliTextStatic(title, script, style: titleStyle),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.play_circle_outline,
              size: 16,
              color: colors.outlineVariant,
            ),
          ],
        ),
      ),
    );
  }
}
