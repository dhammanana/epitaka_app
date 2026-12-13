// lib/features/guide/widgets/feature_guide_section_card.dart
//
// Expandable card for one Feature Guide section: icon + title + description
// on the header, numbered instruction steps revealed on tap.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_localizations.dart';
import '../../../core/utils/responsive_breakpoint.dart';
import '../../../features/reader/providers/reader_tabs_provider.dart';
import '../../../features/reader/widgets/display_layout_popup.dart';
import '../../settings/widgets/settings_dialog.dart';
import '../../../features/sutta_jump/widgets/go_to_sutta_dialog.dart';
import '../../../router/app_router.dart' show AppRoutes;
import '../../../shared/providers/side_panel_provider.dart';
import '../../../shared/providers/vimamsa_panel_provider.dart';
import '../models/feature_guide_section.dart';

/// Desktop settings pages live in one dialog; a guide step that names one
/// switches the open window instead of pushing a second settings page.
const _settingsCategoryByRoute = <String, String>{
  AppRoutes.settings: 'general',
  AppRoutes.appearanceSettings: 'appearance',
  AppRoutes.readingOptions: 'reading',
  AppRoutes.translationSettings: 'translations',
  AppRoutes.ttsSettings: 'tts',
  AppRoutes.ttsReplacements: 'ttsReplacements',
  AppRoutes.contextMenuSettings: 'contextMenu',
  AppRoutes.toolbarSettings: 'toolbar',
  AppRoutes.dictionarySettings: 'dictionaries',
  AppRoutes.shortcutSettings: 'shortcuts',
  AppRoutes.help: 'help',
  AppRoutes.featureGuide: 'featureGuide',
};

/// An expandable [FeatureGuideSection] card.
class FeatureGuideSectionCard extends ConsumerStatefulWidget {
  final FeatureGuideSection section;
  final bool initiallyExpanded;

  const FeatureGuideSectionCard({
    super.key,
    required this.section,
    this.initiallyExpanded = false,
  });

  @override
  ConsumerState<FeatureGuideSectionCard> createState() =>
      _FeatureGuideSectionCardState();
}

class _FeatureGuideSectionCardState
    extends ConsumerState<FeatureGuideSectionCard> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);
    final section = widget.section;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusXl),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Header ────────────────────────────────────────────
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(AppDimensions.radiusXl),
            child: Padding(
              padding: const EdgeInsets.all(AppDimensions.md),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusLg,
                      ),
                    ),
                    child: Icon(
                      section.icon,
                      size: 22,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(width: AppDimensions.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          loc.t(section.titleKey),
                          style: AppTypography.labelMedium.copyWith(
                            color: colors.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          loc.t(section.descKey),
                          style: AppTypography.labelSmall.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppDimensions.sm),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.expand_more,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // ── Steps ─────────────────────────────────────────────
          AnimatedCrossFade(
            firstChild: const SizedBox(width: double.infinity),
            secondChild: _buildSteps(colors, loc, section),
            crossFadeState: _expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 200),
          ),
        ],
      ),
    );
  }

  Widget _buildSteps(
    ColorScheme colors,
    AppLocalizations loc,
    FeatureGuideSection section,
  ) {
    final steps = section.visibleSteps;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        0,
        AppDimensions.md,
        AppDimensions.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Divider(
            height: 1,
            thickness: 1,
            color: colors.outlineVariant,
            endIndent: 4,
          ),
          const SizedBox(height: AppDimensions.sm),
          for (var i = 0; i < steps.length; i++) ...[
            _StepRow(
              step: steps[i],
              colors: colors,
              loc: loc,
              onOpen: _onOpenFor(steps[i]),
            ),
            if (i < steps.length - 1)
              const SizedBox(height: AppDimensions.sm),
          ],
        ],
      ),
    );
  }

  /// The tap action for a step, or null when the step cannot be opened from
  /// the guide. Routes push a screen (back returns to the guide); side panels
  /// and the Vīmaṃsā tab open in the reader shell, which only exists on a
  /// desktop layout, and leave the guide so the reader is visible.
  VoidCallback? _onOpenFor(FeatureGuideStep step) {
    final desktop = ResponsiveBreakpoint.supportsSidePanels(context);

    // Vīmaṃsā: the desktop center tab, or the standalone chat screen on
    // phones and tablets.
    if (step.opensVimamsa) {
      if (desktop) {
        return () {
          ref.read(vimamsaOpenProvider.notifier).open();
          if (mounted) Navigator.of(context).maybePop();
        };
      }
      return () => context.push(AppRoutes.aiQa);
    }

    // A dockable side panel (desktop layout) takes precedence over a route.
    if (step.sidePanel != null && desktop) {
      final panel = step.sidePanel!;
      return () {
        ref.read(sidePanelProvider.notifier).open(panel, autoFocus: true);
        if (mounted) Navigator.of(context).maybePop();
      };
    }

    // Book-scoped screens need the active book id, so they are handled here
    // rather than as a static route.
    if (step.opensContents) return _openBookScreen(AppRoutes.contents);
    if (step.opensOutline) return _openBookScreen(AppRoutes.outline);

    // Dialogs open over the guide and close back to it.
    if (step.opensGoToSutta) return () => showGoToSuttaDialog(context);
    if (step.opensDisplayLayout) {
      return () => showDialog<void>(
        context: context,
        barrierColor: Colors.transparent,
        barrierDismissible: true,
        builder: (_) => const Align(
          alignment: Alignment(0, 0.88),
          child: DisplayLayoutPopup(),
        ),
      );
    }

    final route = step.route;
    if (route != null) {
      final settingsCategory = _settingsCategoryByRoute[route];
      if (desktop && settingsCategory != null) {
        return () =>
            showSettingsDialog(context, categoryId: settingsCategory);
      }
      return () => context.push(route);
    }

    return null;
  }

  /// Opens a book-scoped screen (contents / outline) for the active tab, or
  /// the Library when no book is open so the user can pick one first. The
  /// book name and reading place go in the link, as the reader's own buttons
  /// do: without them the screen is titled with the book id and highlights no
  /// section.
  VoidCallback _openBookScreen(String path) {
    return () {
      final tab = ref.read(readerTabsProvider).activeTab;
      if (!mounted) return;
      if (tab == null) {
        context.push(AppRoutes.library);
        return;
      }
      var url =
          '${path.replaceFirst(':bookId', tab.bookId)}'
          '?bookName=${Uri.encodeComponent(tab.bookName)}';
      final paraId = tab.currentParaId;
      if (paraId != null) url += '&currentParaId=$paraId';
      context.push(url);
    };
  }
}

/// One instruction row, showing the icon of the real toolbar button / screen
/// element (so users can recognise the feature at a glance). A row that can
/// be opened shows a trailing chevron and is tappable.
class _StepRow extends StatelessWidget {
  final FeatureGuideStep step;
  final ColorScheme colors;
  final AppLocalizations loc;
  final VoidCallback? onOpen;

  const _StepRow({
    required this.step,
    required this.colors,
    required this.loc,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          margin: const EdgeInsets.only(top: 1),
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
          ),
          alignment: Alignment.center,
          child: Icon(
            step.icon,
            size: 15,
            color: colors.primary,
          ),
        ),
        const SizedBox(width: AppDimensions.sm + 2),
        Expanded(
          child: Text(
            loc.t(step.textKey),
            style: AppTypography.labelMedium.copyWith(
              color: colors.onSurface,
              height: 1.35,
            ),
          ),
        ),
        if (onOpen != null) ...[
          const SizedBox(width: AppDimensions.sm),
          Icon(
            Icons.chevron_right,
            size: 20,
            color: colors.primary,
          ),
        ],
      ],
    );

    final open = onOpen;
    if (open == null) return row;

    return InkWell(
      onTap: open,
      borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
      child: row,
    );
  }
}
