// lib/features/guide/models/feature_guide_section.dart
//
// Data model for the Feature Guide — the new-user instructions that explain
// what ePitaka can do (reader toolbar, context menu, settings, AI, …).
//
// Text is stored as l10n keys (the English source strings) so the guide is
// localized for free through the existing AppStrings tables.

import 'dart:io' show Platform;

import 'package:flutter/material.dart';

import '../../../core/utils/platform_info.dart';
import '../../../shared/providers/side_panel_provider.dart';

/// One instruction step inside a [FeatureGuideSection].
///
/// [icon] mirrors the icon of the real toolbar button / screen element so
/// users can recognise the feature at a glance — no need to read numbers.
class FeatureGuideStep {
  final IconData icon;

  /// l10n key for the instruction text.
  final String textKey;

  /// True for a step about speech; it is left out where speech is unsupported.
  final bool needsTts;

  /// True for a step about a feature that only exists on Android (the share
  /// sheet and the text-selection menu); it is left out on other platforms.
  final bool androidOnly;

  /// Route to push when the user taps the step's Open button, so they can
  /// try the feature right away. Null for steps that describe something
  /// inside the reader (a toolbar button or the selection menu) — those
  /// need an open book, so there is nothing useful to open from the guide.
  final String? route;

  /// Desktop-only: the sidebar panel this step opens, so the reader can try
  /// the feature right away. Null for steps without a panel.
  final SidePanelType? sidePanel;

  /// Desktop-only: opens the Vīmaṃsā (AI chat) center tab instead of a side
  /// panel.
  final bool opensVimamsa;

  /// Phone/tablet: opens the current book's contents screen. The route needs
  /// the active book id, so a static [route] cannot express it.
  final bool opensContents;

  /// Phone/tablet: opens the current book's outline screen.
  final bool opensOutline;

  /// Opens the "Go to sutta" box (a dialog) on every platform.
  final bool opensGoToSutta;

  /// Opens the display-layout chooser popup on every platform.
  final bool opensDisplayLayout;

  const FeatureGuideStep({
    required this.icon,
    required this.textKey,
    this.needsTts = false,
    this.androidOnly = false,
    this.route,
    this.sidePanel,
    this.opensVimamsa = false,
    this.opensContents = false,
    this.opensOutline = false,
    this.opensGoToSutta = false,
    this.opensDisplayLayout = false,
  });
}

/// A group of related features shown in the Feature Guide.
class FeatureGuideSection {
  final String id;
  final IconData icon;

  /// l10n key for the section title (e.g. 'Reader Toolbar').
  final String titleKey;

  /// l10n key for the one-line section description.
  final String descKey;

  /// The instruction steps, in order.
  final List<FeatureGuideStep> steps;

  /// True for a section about desktop-only surfaces (panels, shortcuts);
  /// it is left out on phones and tablets.
  final bool desktopOnly;

  /// [steps] without the ones this platform cannot use.
  List<FeatureGuideStep> get visibleSteps => [
    for (final s in steps)
      if ((!s.needsTts || PlatformInfo.isTtsSupported) &&
          (!s.androidOnly || Platform.isAndroid))
        s,
  ];

  const FeatureGuideSection({
    required this.id,
    required this.icon,
    required this.titleKey,
    required this.descKey,
    required this.steps,
    this.desktopOnly = false,
  });
}
