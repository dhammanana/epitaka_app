import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/app_localizations.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/utils/reading_clipboard.dart' show CopyScope;
import '../../../features/reader/utils/reader_quote_utils.dart'
    show pageSystemLabel, templatePageSystem, templateWithPageSystem;
import '../widgets/settings_app_bar.dart';
import '../widgets/settings_section.dart';

class ReadingOptionsScreen extends StatelessWidget {
  const ReadingOptionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: SettingsAppBar(colors: colors),
      body: const ReadingOptionsBody(),
    );
  }
}

/// Scrollable body of the reading options — shared between the mobile screen
/// and the desktop settings window.
class ReadingOptionsBody extends ConsumerWidget {
  const ReadingOptionsBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.marginMobile,
        AppDimensions.md,
        AppDimensions.marginMobile,
        120,
      ),
      children: [
        Text(
          loc.readingOptions,
          style: AppTypography.headlineLarge.copyWith(color: colors.onSurface),
        ),
        const SizedBox(height: AppDimensions.lg),
        SettingsSection(
          title: loc.pageNumbering,
          colors: colors,
          children: [
            _DropdownTile(
              icon: Icons.numbers,
              title: loc.systemLabel,
              value: loc.pageSystemLabel(settings.pageNumberingSystem),
              options: [
                loc.pageSystemLabel('vri'),
                loc.pageSystemLabel('pts'),
                loc.pageSystemLabel('thai'),
                loc.pageSystemLabel('my'),
              ],
              selectedValue: loc.pageSystemLabel(settings.pageNumberingSystem),
              onSelected: (label) {
                final system = _pageSystemCode(label, loc);
                ref
                    .read(settingsProvider.notifier)
                    .setPageNumberingSystem(system);
              },
              colors: colors,
            ),
          ],
        ),
        const SizedBox(height: AppDimensions.md),
        SettingsSection(
          title: loc.layout,
          colors: colors,
          children: [
            _SwitchTile(
              icon: Icons.view_column,
              title: loc.sideBySideView,
              subtitle: loc.sideBySideSubtitle,
              value:
                  settings.translationDisplayMode ==
                  TranslationDisplayMode.sideBySide,
              onChanged: (v) =>
                  ref.read(settingsProvider.notifier).setSideBySide(v),
              colors: colors,
            ),
            _AlignTile(
              icon: Icons.format_align_left,
              title: loc.textAlign,
              current: settings.textAlign,
              onChanged: (align) =>
                  ref.read(settingsProvider.notifier).setTextAlign(align),
              colors: colors,
            ),
            _StepperTile(
              icon: Icons.text_fields,
              title: loc.letterSpacing,
              value: settings.letterSpacing,
              min: 0,
              max: 10,
              onChanged: (v) =>
                  ref.read(settingsProvider.notifier).setLetterSpacing(v),
              colors: colors,
            ),
            _StepperTile(
              icon: Icons.format_line_spacing,
              title: loc.lineSpacing,
              value: settings.lineHeight,
              min: 0,
              max: 100,
              onChanged: (v) =>
                  ref.read(settingsProvider.notifier).setLineHeight(v),
              colors: colors,
            ),
            _SliderTile(
              icon: Icons.format_line_spacing,
              title: loc.paragraphSpacing,
              value: settings.paragraphSpacing,
              max: 100,
              onChanged: (v) =>
                  ref.read(settingsProvider.notifier).setParagraphSpacing(v),
              colors: colors,
            ),
            _SliderTile(
              icon: Icons.format_indent_increase,
              title: loc.leftPadding,
              value: settings.readingPaddingLeft,
              max: 80,
              onChanged: (v) =>
                  ref.read(settingsProvider.notifier).setReadingPaddingLeft(v),
              colors: colors,
            ),
            _SliderTile(
              icon: Icons.format_indent_decrease,
              title: loc.rightPadding,
              value: settings.readingPaddingRight,
              max: 80,
              onChanged: (v) =>
                  ref.read(settingsProvider.notifier).setReadingPaddingRight(v),
              colors: colors,
            ),
          ],
        ),
        const SizedBox(height: AppDimensions.md),
        SettingsSection(
          title: loc.dictionaryLookup,
          colors: colors,
          children: [
            _DropdownTile<WordLookupGesture>(
              icon: Icons.touch_app,
              title: loc.wordLookupGesture,
              subtitle: loc.wordLookupGestureSubtitle,
              value: loc.wordLookupGestureLabel(settings.wordLookupGesture),
              options: [loc.disabled, loc.singleTap, loc.doubleTap],
              selectedValue: loc.wordLookupGestureLabel(
                settings.wordLookupGesture,
              ),
              onSelected: (label) {
                ref
                    .read(settingsProvider.notifier)
                    .setWordLookupGesture(_wordLookupGestureCode(label, loc));
              },
              colors: colors,
            ),
          ],
        ),
        const SizedBox(height: AppDimensions.md),
        SettingsSection(
          title: loc.copyClipboard,
          colors: colors,
          children: [
            _DropdownTile<CopyScope>(
              icon: Icons.content_copy,
              title: loc.defaultCopyScope,
              subtitle: _copyScopeLabel(settings.copyDefaultScope, loc),
              value: _copyScopeLabel(settings.copyDefaultScope, loc),
              options: [loc.paliOnly, loc.translationOnly, loc.both],
              selectedValue: _copyScopeLabel(settings.copyDefaultScope, loc),
              onSelected: (label) {
                ref
                    .read(settingsProvider.notifier)
                    .setCopyDefaultScope(_copyScopeCode(label, loc));
              },
              colors: colors,
            ),
            _SwitchTile(
              icon: Icons.link,
              title: loc.addLinkToCopiedText,
              subtitle: loc.addLinkToCopiedTextSubtitle,
              value: settings.copyIncludeLink,
              onChanged: (v) =>
                  ref.read(settingsProvider.notifier).setCopyIncludeLink(v),
              colors: colors,
            ),
          ],
        ),
        const SizedBox(height: AppDimensions.md),
        _QuoteFormatSection(colors: colors, settings: settings, loc: loc),
        const SizedBox(height: AppDimensions.md),
        SettingsSection(
          title: loc.display,
          colors: colors,
          children: [
            _SwitchTile(
              icon: Icons.brightness_medium,
              title: loc.keepScreenOn,
              subtitle: loc.keepScreenOnSubtitle,
              value: settings.keepScreenOn,
              onChanged: (v) =>
                  ref.read(settingsProvider.notifier).setKeepScreenOn(v),
              colors: colors,
            ),
            _SwitchTile(
              icon: Icons.remove_red_eye_outlined,
              title: loc.stripVariantAnnotations,
              subtitle: loc.stripVariantAnnotationsSubtitle,
              // The stored setting is "strip" (true = variants HIDDEN) but
              // the label says "Show variant readings", so the switch must
              // display and write the inverse of the stored value.
              value: !settings.stripVariantAnnotations,
              onChanged: (v) => ref
                  .read(settingsProvider.notifier)
                  .setStripVariantAnnotations(!v),
              colors: colors,
            ),
            _SwitchTile(
              icon: Icons.link,
              title: loc.showBookLinks,
              subtitle: loc.showBookLinksSubtitle,
              value: settings.showBookLinks,
              onChanged: (v) =>
                  ref.read(settingsProvider.notifier).setShowBookLinks(v),
              colors: colors,
            ),
            _SwitchTile(
              icon: Icons.title,
              title: loc.showSectionHeadings,
              subtitle: loc.showSectionHeadingsSubtitle,
              value: settings.showHeadings,
              onChanged: (v) =>
                  ref.read(settingsProvider.notifier).setShowHeadings(v),
              colors: colors,
            ),
            _SwitchTile(
              icon: Icons.numbers,
              title: loc.showPageNumbers,
              subtitle: loc.showPageNumbersSubtitle,
              value: settings.showPageNumbers,
              onChanged: (v) =>
                  ref.read(settingsProvider.notifier).setShowPageNumbers(v),
              colors: colors,
            ),
          ],
        ),
      ],
    );
  }

  String _pageSystemCode(String label, AppLocalizations loc) {
    if (label == loc.pageSystemLabel('vri')) return 'vri';
    if (label == loc.pageSystemLabel('pts')) return 'pts';
    if (label == loc.pageSystemLabel('thai')) return 'thai';
    if (label == loc.pageSystemLabel('my')) return 'my';
    return 'vri';
  }
}

String _copyScopeLabel(CopyScope scope, AppLocalizations loc) {
  switch (scope) {
    case CopyScope.pali:
      return loc.paliOnly;
    case CopyScope.translation:
      return loc.translationOnly;
    case CopyScope.both:
      return loc.both;
  }
}

CopyScope _copyScopeCode(String label, AppLocalizations loc) {
  if (label == loc.paliOnly) return CopyScope.pali;
  if (label == loc.translationOnly) return CopyScope.translation;
  return CopyScope.both;
}

WordLookupGesture _wordLookupGestureCode(String label, AppLocalizations loc) {
  if (label == loc.disabled) return WordLookupGesture.disabled;
  if (label == loc.singleTap) return WordLookupGesture.singleTap;
  return WordLookupGesture.doubleTap;
}

/// Settings section for customizing the quote/citation format.
class _QuoteFormatSection extends ConsumerStatefulWidget {
  final ColorScheme colors;
  final AppSettings settings;
  final AppLocalizations loc;

  const _QuoteFormatSection({
    required this.colors,
    required this.settings,
    required this.loc,
  });

  @override
  _QuoteFormatSectionState createState() => _QuoteFormatSectionState();
}

class _QuoteFormatSectionState extends ConsumerState<_QuoteFormatSection> {
  late TextEditingController _controller;

  /// One-tap preset templates, in the order shown under [quickFormats].
  /// Labels come from l10n via [_presetLabels]; the templates themselves are
  /// language-neutral. All presets start with "- " (the dash prefix used in
  /// excerpt citations).
  static const List<String> _presetTemplates = [
    '- {book_name} > {heading} VRI p.{vri_page}',
    '- {book_id} VRI p.{vri_page}',
    '- {book_id} PTS p.{pts_page}',
    '- {book_id} Myanmar p.{myanmar_page}',
    '- {book_id} Thai p.{thai_page}',
  ];

  List<String> get _presetLabels => [
    widget.loc.quotePresetLong,
    widget.loc.quotePresetVriShort,
    widget.loc.quotePresetPtsShort,
    widget.loc.quotePresetMyanmarShort,
    widget.loc.quotePresetThaiShort,
  ];

  void _applyPreset(String template) {
    _controller.text = template;
    ref.read(settingsProvider.notifier).setQuoteTemplate(template);
  }

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.settings.quoteTemplate);
  }

  @override
  void didUpdateWidget(_QuoteFormatSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Sync the controller with external changes (e.g. tapping a preset) but
    // skip the update while the user is typing: onChanged already wrote the
    // same value to settings, and resetting _controller.text here would move
    // the cursor to the end on every keystroke.
    if (oldWidget.settings.quoteTemplate != widget.settings.quoteTemplate &&
        _controller.text != widget.settings.quoteTemplate) {
      _controller.text = widget.settings.quoteTemplate;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final loc = widget.loc;
    final settings = ref.watch(settingsProvider);

    // What the template cites wins over the saved choice (a preset, typing).
    final pageSystem =
        templatePageSystem(settings.quoteTemplate) ??
        settings.quotePageNumberSystem;

    return SettingsSection(
      title: loc.quoteFormat,
      colors: colors,
      children: [
        // ── Quick format presets ──
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.md,
            AppDimensions.md,
            AppDimensions.md,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                loc.quickFormats,
                style: AppTypography.labelSmall.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < _presetTemplates.length; i++)
                    _PresetChip(
                      label: _presetLabels[i],
                      selected: settings.quoteTemplate == _presetTemplates[i],
                      colors: colors,
                      onTap: () => _applyPreset(_presetTemplates[i]),
                    ),
                ],
              ),
            ],
          ),
        ),
        // ── Template text field ──
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.md,
            AppDimensions.md,
            AppDimensions.md,
            0,
          ),
          child: TextField(
            controller: _controller,
            decoration: InputDecoration(
              hintText: '- {book_name} > {heading} VRI p.{vri_page}',
              labelText: loc.template,
              helperText: loc.quoteFormatHelper,
              helperMaxLines: 5,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              contentPadding: const EdgeInsets.all(12),
            ),
            maxLines: 2,
            minLines: 1,
            textInputAction: TextInputAction.done,
            style: AppTypography.bodyPali.copyWith(
              fontFamily: 'monospace',
              fontSize: 14,
              color: colors.onSurface,
            ),
            onChanged: (v) {
              ref.read(settingsProvider.notifier).setQuoteTemplate(v);
            },
          ),
        ),
        const SizedBox(height: 4),
        // ── Available variables help ──
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
          child: Text(
            loc.availableVariables,
            style: AppTypography.labelSmall.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ),
        const SizedBox(height: AppDimensions.md),
        // ── Page numbering system ──
        _DropdownTile(
          icon: Icons.numbers,
          title: loc.pageSystem,
          subtitle: templatePageSystem(settings.quoteTemplate) == null
              ? loc.pageSystemUnused
              : pageSystemLabel(pageSystem),
          value: pageSystemLabel(pageSystem),
          options: [
            pageSystemLabel('vri'),
            pageSystemLabel('pts'),
            pageSystemLabel('thai'),
            pageSystemLabel('my'),
          ],
          selectedValue: pageSystemLabel(pageSystem),
          onSelected: (label) {
            final code = _pageSystemCode(label);
            final notifier = ref.read(settingsProvider.notifier);
            notifier.setQuotePageNumberSystem(code);
            // Copy reads only the template, so the choice has to land there.
            notifier.setQuoteTemplate(
              templateWithPageSystem(settings.quoteTemplate, code),
            );
          },
          colors: colors,
        ),
        // ── Preview ──
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.md,
            0,
            AppDimensions.md,
            AppDimensions.md,
          ),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  loc.preview,
                  style: AppTypography.labelSmall.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _previewCitation(settings),
                  style: AppTypography.labelSmall.copyWith(
                    color: colors.onSurface,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _previewCitation(AppSettings settings) {
    String result = settings.quoteTemplate;
    result = result.replaceAll('{book_id}', 'dn1');
    result = result.replaceAll('{book_name}', 'Brahmajāla Sutta');
    result = result.replaceAll('{heading}', '1. The Net of Views');
    result = result.replaceAll('{vri_page}', '12');
    result = result.replaceAll('{pts_page}', '8');
    result = result.replaceAll('{thai_page}', '15');
    result = result.replaceAll('{myanmar_page}', '10');
    return result.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  String _pageSystemCode(String label) {
    if (label == pageSystemLabel('vri')) return 'vri';
    if (label == pageSystemLabel('pts')) return 'pts';
    if (label == pageSystemLabel('thai')) return 'thai';
    if (label == pageSystemLabel('my')) return 'my';
    return 'vri';
  }
}

/// Slider row for a pixel-valued reading layout setting.
class _SliderTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final int value;
  final int max;
  final ValueChanged<int> onChanged;
  final ColorScheme colors;

  const _SliderTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.max,
    required this.onChanged,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        AppDimensions.sm,
        AppDimensions.md,
        0,
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(icon, color: colors.primary),
              const SizedBox(width: AppDimensions.md),
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.labelMedium.copyWith(
                    color: colors.onSurface,
                  ),
                ),
              ),
              Text(
                '$value px',
                style: AppTypography.labelSmall.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          Slider(
            value: value.clamp(0, max).toDouble(),
            min: 0,
            max: max.toDouble(),
            divisions: max,
            label: '$value px',
            onChanged: (v) => onChanged(v.round()),
          ),
        ],
      ),
    );
  }
}

/// Alignment row: label plus a segmented set of four alignment icons.
class _AlignTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final TextAlignOption current;
  final ValueChanged<TextAlignOption> onChanged;
  final ColorScheme colors;

  const _AlignTile({
    required this.icon,
    required this.title,
    required this.current,
    required this.onChanged,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final options = [
      (TextAlignOption.start, loc.textAlignStart, Icons.format_align_left),
      (TextAlignOption.center, loc.textAlignCenter, Icons.format_align_center),
      (TextAlignOption.end, loc.textAlignEnd, Icons.format_align_right),
      (TextAlignOption.justify, loc.textAlignJustify, Icons.format_align_justify),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        AppDimensions.md,
        AppDimensions.md,
        0,
      ),
      child: Row(
        children: [
          Icon(icon, color: colors.primary),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Text(
              title,
              style: AppTypography.labelMedium.copyWith(
                color: colors.onSurface,
              ),
            ),
          ),
          for (final (value, tooltip, optionIcon) in options)
            IconButton(
              icon: Icon(optionIcon, size: 20),
              tooltip: tooltip,
              onPressed: () => onChanged(value),
              color: current == value
                  ? colors.primary
                  : colors.onSurfaceVariant,
              style: IconButton.styleFrom(
                minimumSize: const Size(32, 32),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
        ],
      ),
    );
  }
}

/// Integer stepper row for a typography value (letter/line spacing).
class _StepperTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;
  final ColorScheme colors;

  const _StepperTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        AppDimensions.md,
        AppDimensions.md,
        0,
      ),
      child: Row(
        children: [
          Icon(icon, color: colors.primary),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Text(
              title,
              style: AppTypography.labelMedium.copyWith(
                color: colors.onSurface,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.remove, size: 20),
            onPressed: value > min ? () => onChanged(value - 1) : null,
            style: IconButton.styleFrom(
              minimumSize: const Size(32, 32),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
          SizedBox(
            width: 32,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: AppTypography.labelMedium.copyWith(
                color: colors.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add, size: 20),
            onPressed: value < max ? () => onChanged(value + 1) : null,
            style: IconButton.styleFrom(
              minimumSize: const Size(32, 32),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ],
      ),
    );
  }
}

class _DropdownTile<T> extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final String value;
  final List<String> options;
  final String selectedValue;
  final ValueChanged<String> onSelected;
  final ColorScheme colors;
  const _DropdownTile({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.options,
    required this.selectedValue,
    required this.onSelected,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: AppDimensions.md,
      ),
      child: Row(
        children: [
          Icon(icon, color: colors.primary),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: subtitle != null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppTypography.labelMedium.copyWith(
                          color: colors.onSurface,
                        ),
                      ),
                      Text(
                        subtitle!,
                        style: AppTypography.labelSmall.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  )
                : Text(
                    title,
                    style: AppTypography.labelMedium.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
          ),
          PopupMenuButton<String>(
            initialValue: selectedValue,
            onSelected: onSelected,
            itemBuilder: (context) => [
              for (final opt in options)
                PopupMenuItem(value: opt, child: Text(opt)),
            ],
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value,
                  style: AppTypography.labelSmall.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SwitchTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final ColorScheme colors;
  const _SwitchTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: AppDimensions.md,
      ),
      child: Row(
        children: [
          Icon(icon, color: colors.primary),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.labelMedium.copyWith(
                    color: colors.onSurface,
                  ),
                ),
                Text(
                  subtitle,
                  style: AppTypography.labelSmall.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

/// Small selectable chip for the quick quote-format presets.
class _PresetChip extends StatelessWidget {
  final String label;
  final bool selected;
  final ColorScheme colors;
  final VoidCallback onTap;

  const _PresetChip({
    required this.label,
    required this.selected,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? colors.primaryContainer
              : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? colors.primary.withValues(alpha: 0.5)
                : colors.outlineVariant.withValues(alpha: 0.4),
            width: 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected
                ? colors.onPrimaryContainer
                : colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
