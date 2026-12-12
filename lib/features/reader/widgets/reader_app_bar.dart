import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_localizations.dart';
import '../../../router/app_router.dart';

/// Reader app bar that smoothly animates its height and opacity when
/// [showCollapsed] changes.
///
/// Safe area is handled by the parent [Padding] in [ReaderScreen] so
/// this widget only renders the toolbar content (back button, title,
/// actions) and a bottom divider.  When collapsed it shrinks to zero
/// height and the persistent top-safe-area padding keeps the [TabStrip]
/// below the status bar.
class ReaderAppBar extends ConsumerWidget {
  final String bookId;
  final String bookName;
  final ColorScheme colors;
  final bool showCollapsed;
  final VoidCallback onSettingsTap;
  final VoidCallback? onSearchTap;
  final VoidCallback? onGoToSuttaTap;
  final List<Widget>? actions;

  const ReaderAppBar({
    super.key,
    required this.bookId,
    required this.bookName,
    required this.colors,
    required this.showCollapsed,
    required this.onSettingsTap,
    this.onSearchTap,
    this.onGoToSuttaTap,
    this.actions,
  });

  static const _toolbarHeight = AppDimensions.appBarHeight;
  static const _animDuration = Duration(milliseconds: 250);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The app bar collapses its LAYOUT height (AnimatedSize, 64+1 → 0) so
    // the tab strip below it moves up into the app bar's space. The reader
    // list compensates in lockstep — its scrollable content grows an equal
    // animated top padding (see ReaderContentList.appBarCollapsePadding) —
    // so the book text never moves while the bar hides/shows. The two
    // animations use the same duration and curve, and since the bar shrinks
    // exactly as much as the content grows, the visible text stays put
    // throughout the transition.
    return AnimatedSize(
      duration: _animDuration,
      curve: Curves.easeInOut,
      alignment: Alignment.topCenter,
      child: AnimatedOpacity(
        duration: _animDuration,
        opacity: showCollapsed ? 0.0 : 1.0,
        child: showCollapsed
            // Full-width, zero height (only the height animates).
            ? const SizedBox(width: double.infinity)
            : Container(
                height: _toolbarHeight + 1, // +1 for the bottom divider
                color: colors.surface,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // ── Toolbar row ──────────────────────────────
                    SizedBox(
                      height: _toolbarHeight,
                      child: Row(
                        children: [
                          // Back button. Pop when there is a route to go
                          // back to (the normal mobile stack); otherwise the
                          // reader is the ROOT route — e.g. a desktop window
                          // narrowed below the desktop breakpoint that fell
                          // back to the phone UI, or a deep link that
                          // `go`-ed straight to /reader. Popping the root
                          // route used to leave an empty/black screen, so
                          // fall back to opening the library instead.
                          IconButton(
                            icon: const Icon(Icons.arrow_back),
                            color: colors.onSurfaceVariant,
                            onPressed: () {
                              if (!context.mounted) return;
                              if (Navigator.of(context).canPop()) {
                                Navigator.of(context).pop();
                              } else {
                                context.go(AppRoutes.library);
                              }
                            },
                          ),
                          const SizedBox(width: AppDimensions.sm),
                          // Title
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  bookName,
                                  style: AppTypography.headlineSmall.copyWith(
                                    color: colors.primary,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                                Text(
                                  'Reading',
                                  style: AppTypography.labelSmall.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Actions
                          ...?actions,
                          if (actions == null && onSearchTap != null)
                            IconButton(
                              icon: const Icon(Icons.search),
                              color: colors.onSurfaceVariant,
                              tooltip: AppLocalizations.of(context).search,
                              onPressed: onSearchTap,
                            ),
                          if (actions == null && onGoToSuttaTap != null)
                            IconButton(
                              icon: const Icon(Icons.near_me_outlined),
                              color: colors.onSurfaceVariant,
                              tooltip: AppLocalizations.of(context).goToSutta,
                              onPressed: onGoToSuttaTap,
                            ),
                          // Settings button (default action)
                          if (actions == null)
                            IconButton(
                              icon: const Icon(Icons.settings),
                              color: colors.onSurfaceVariant,
                              onPressed: onSettingsTap,
                            ),
                        ],
                      ),
                    ),
                    // ── Bottom divider ───────────────────────────
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: colors.outlineVariant,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
