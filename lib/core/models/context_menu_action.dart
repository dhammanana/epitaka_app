// lib/core/models/context_menu_action.dart
//
// A configurable entry in the reader's text-selection context menu.
//
// The reader used to hard-code a fixed set of buttons (Copy, Excerpt, Copy
// Link, Dictionary, Explain, Summarize Ch., Share). Users can now choose
// which of those appear, in what order, plus:
//   • external apps that handle ACTION_PROCESS_TEXT (dictionaries,
//     translators, …) — discovered via [ProcessTextService],
//   • custom AI prompts: run a saved prompt against the selected text.
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;

import '../utils/platform_info.dart';

/// What kind of action a context-menu entry performs.
enum ContextMenuActionKind {
  /// One of the app's built-in actions (copy, excerpt, …). See [builtinId].
  builtin,

  /// An external installed app launched with the selected text.
  externalApp,

  /// A user-defined AI prompt run against the selected text.
  aiPrompt,
}

/// Stable ids for the app's built-in context menu actions.
class ContextMenuBuiltins {
  ContextMenuBuiltins._();

  static const highlight = 'highlight'; // text highlight with color
  static const note = 'note'; // markdown note
  static const copy = 'copy';
  static const excerpt = 'excerpt'; // copy with citation
  static const copyLink = 'copyLink';
  static const dictionary = 'dictionary';
  static const lookUp =
      'lookUp'; // device dictionary (iOS/macOS native Look Up)
  static const speak =
      'speak'; // native iOS/macOS text to speech (Speak Selection)
  static const speakFromHere =
      'speakFromHere'; // start TTS from the selected line
  static const explain = 'explain'; // AI
  static const summarizeChapter = 'summarizeChapter'; // AI
  static const share = 'share';
  static const editLineInfo =
      'editLineInfo'; // edit the line's translation remark
  static const suggestCorrection =
      'suggestCorrection'; // send a better translation to the reviewers
  static const showBeside =
      'showBeside'; // the matching mūla / aṭṭhakathā / ṭīkā as a column

  /// The built-ins in their default display order.
  static const List<String> defaults = [
    highlight,
    note,
    copy,
    excerpt,
    copyLink,
    dictionary,
    lookUp,
    speak,
    speakFromHere,
    explain,
    summarizeChapter,
    share,
    suggestCorrection,
    editLineInfo,
    showBeside,
  ];

  /// Built-ins that only work on Apple platforms (native Look Up / Speak).
  /// Off by default everywhere else; the user can still enable them.
  static const Set<String> appleOnly = {lookUp, speak};

  /// Default enabled state for [id]. Pass [isApplePlatform] to override
  /// platform detection (useful in tests).
  static bool defaultEnabledFor(String id, {bool? isApplePlatform}) {
    if (!appleOnly.contains(id)) return true;
    return isApplePlatform ?? isAppleMenuPlatform;
  }
}

/// True on iOS/macOS (native Look Up / Speak available). False on web and
/// all other platforms. Never throws.
bool get isAppleMenuPlatform {
  if (kIsWeb) return false;
  try {
    return Platform.isIOS || Platform.isMacOS;
  } catch (_) {
    return false;
  }
}

/// One entry in the customizable reader context menu.
class ContextMenuAction {
  final String id;

  final ContextMenuActionKind kind;
  final bool enabled;

  /// For [ContextMenuActionKind.builtin] — one of [ContextMenuBuiltins].
  final String? builtinId;

  /// For [ContextMenuActionKind.externalApp].
  final String? appPackage;
  final String? appLabel;

  /// For [ContextMenuActionKind.aiPrompt].
  final String? promptName;
  final String? prompt;

  const ContextMenuAction({
    required this.id,
    required this.kind,
    this.enabled = true,
    this.builtinId,
    this.appPackage,
    this.appLabel,
    this.promptName,
    this.prompt,
  });

  /// A human-readable label for settings UIs (not necessarily the label
  /// shown in the context menu itself, which may be localized).
  String get label => appLabel ?? promptName ?? builtinId ?? id;

  /// False for an action this platform cannot run. Such an action stays in
  /// the saved list but is neither shown in the menu nor in its settings.
  bool get isAvailableHere =>
      (builtinId != ContextMenuBuiltins.speakFromHere &&
          builtinId != ContextMenuBuiltins.speak) ||
      PlatformInfo.isTtsSupported;

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'enabled': enabled,
    if (builtinId != null) 'builtinId': builtinId,
    if (appPackage != null) 'appPackage': appPackage,
    if (appLabel != null) 'appLabel': appLabel,
    if (promptName != null) 'promptName': promptName,
    if (prompt != null) 'prompt': prompt,
  };

  factory ContextMenuAction.fromJson(Map<String, dynamic> json) {
    return ContextMenuAction(
      id: json['id'] as String? ?? '',
      kind: ContextMenuActionKind.values.firstWhere(
        (k) => k.name == json['kind'],
        orElse: () => ContextMenuActionKind.builtin,
      ),
      enabled: json['enabled'] as bool? ?? true,
      builtinId: json['builtinId'] as String?,
      appPackage: json['appPackage'] as String?,
      appLabel: json['appLabel'] as String?,
      promptName: json['promptName'] as String?,
      prompt: json['prompt'] as String?,
    );
  }

  ContextMenuAction copyWith({
    bool? enabled,
    String? appLabel,
    String? promptName,
    String? prompt,
  }) {
    return ContextMenuAction(
      id: id,
      kind: kind,
      enabled: enabled ?? this.enabled,
      builtinId: builtinId,
      appPackage: appPackage,
      appLabel: appLabel ?? this.appLabel,
      promptName: promptName ?? this.promptName,
      prompt: prompt ?? this.prompt,
    );
  }
}

/// The default context menu configuration: built-ins in natural order;
/// Apple-only actions ([ContextMenuBuiltins.appleOnly]) start off on
/// non-Apple platforms.
List<ContextMenuAction> defaultContextMenuActions({bool? isApplePlatform}) {
  return [
    for (final builtinId in ContextMenuBuiltins.defaults)
      ContextMenuAction(
        id: 'builtin:$builtinId',
        kind: ContextMenuActionKind.builtin,
        builtinId: builtinId,
        enabled: ContextMenuBuiltins.defaultEnabledFor(
          builtinId,
          isApplePlatform: isApplePlatform,
        ),
      ),
  ];
}
