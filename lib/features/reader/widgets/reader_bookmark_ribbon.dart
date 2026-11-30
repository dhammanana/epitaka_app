import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../core/utils/app_localizations.dart';

/// A frosted-glass bookmark ribbon pinned to the top-right corner of the
/// reading area, just below the tab strip.
///
/// Tap it to bookmark the line currently being read; tap it again to remove
/// that bookmark. The ribbon fills with the accent colour while the current
/// line is bookmarked, so the reader always knows whether the spot they are
/// looking at is saved.
class ReaderBookmarkRibbon extends StatelessWidget {
  const ReaderBookmarkRibbon({
    super.key,
    required this.bookmarked,
    required this.onTap,
    required this.colors,
  });

  /// Whether the current reading position is already bookmarked.
  final bool bookmarked;

  final VoidCallback onTap;
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final label = bookmarked ? loc.removeBookmarkHere : loc.bookmarkThisLine;
    final foreground = bookmarked ? colors.onPrimary : colors.primary;

    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedScale(
            scale: bookmarked ? 1.0 : 0.96,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: bookmarked ? 0.18 : 0.08,
                    ),
                    blurRadius: bookmarked ? 14 : 9,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: ClipPath(
                clipper: const _RibbonClipper(),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOut,
                    width: 38,
                    height: 46,
                    decoration: BoxDecoration(
                      color: bookmarked
                          ? colors.primary
                          : colors.surface.withValues(alpha: 0.6),
                      border: Border.all(
                        color: bookmarked
                            ? colors.primary
                            : colors.outlineVariant.withValues(alpha: 0.8),
                        width: 0.8,
                      ),
                    ),
                    child: Padding(
                      // Lift the icon above the V-notch at the bottom.
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Icon(
                        bookmarked ? Icons.bookmark : Icons.bookmark_border,
                        size: 20,
                        color: foreground,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bookmark-flag shape: rounded top corners and a V-notch cut into the
/// bottom edge.
class _RibbonClipper extends CustomClipper<Path> {
  const _RibbonClipper();

  @override
  Path getClip(Size size) {
    const radius = Radius.circular(9);
    final path = Path()
      ..moveTo(0, radius.y)
      ..quadraticBezierTo(0, 0, radius.x, 0)
      ..lineTo(size.width - radius.x, 0)
      ..quadraticBezierTo(size.width, 0, size.width, radius.y)
      ..lineTo(size.width, size.height)
      ..lineTo(size.width / 2, size.height - 9)
      ..lineTo(0, size.height)
      ..close();
    return path;
  }

  @override
  bool shouldReclip(_RibbonClipper oldClipper) => false;
}
