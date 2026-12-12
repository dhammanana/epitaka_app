// lib/features/guide/widgets/feature_guide_pane.dart
//
// The Feature Guide rendered as a scrollable pane, used by the desktop
// settings window so the guide is a top-level settings item there (the mobile
// settings screen opens the full-screen guide instead).

import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../feature_guide_content.dart';
import 'feature_guide_section_card.dart';

/// The guide's section cards in a scrollable pane. On desktop every section
/// is shown (including the desktop-only one); there is no intro header here.
class FeatureGuidePane extends StatelessWidget {
  const FeatureGuidePane({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.marginMobile,
        AppDimensions.md,
        AppDimensions.marginMobile,
        120,
      ),
      children: [
        for (var (i, section) in kFeatureGuideSections.indexed) ...[
          FeatureGuideSectionCard(section: section),
          if (i < kFeatureGuideSections.length - 1)
            const SizedBox(height: AppDimensions.md),
        ],
      ],
    );
  }
}
