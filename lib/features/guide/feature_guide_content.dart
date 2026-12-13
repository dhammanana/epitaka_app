// lib/features/guide/feature_guide_content.dart
//
// The Feature Guide content — new-user instructions grouped by feature area.
//
// Text lives in the l10n tables: every string below is a key whose value is
// the localized text (keys are the English source strings). Add/translate
// them in `core/utils/l10n/*.dart`; anything missing falls back to English.
//
// Every step also carries the icon of the real toolbar button / screen
// element it describes, so users can recognise the feature at a glance.
// Steps with a [FeatureGuideStep.route] open that screen when tapped, so
// the user can try the feature while reading the guide.

import 'package:flutter/material.dart';

import '../../router/app_router.dart' show AppRoutes;
import '../../shared/providers/side_panel_provider.dart';
import 'models/feature_guide_section.dart';

/// The feature guide sections, in display order.
/// Focus areas first: toolbar, context menu, finding things, notes, AI.
const List<FeatureGuideSection> kFeatureGuideSections = [
  // ── Reader Toolbar ──────────────────────────────────────────────────
  FeatureGuideSection(
    id: 'toolbar',
    icon: Icons.bolt_outlined,
    titleKey: 'Reader Toolbar',
    descKey:
        'The floating toolbar at the bottom of the reader puts every action one tap away.',
    steps: [
      FeatureGuideStep(
        icon: Icons.format_list_bulleted,
        textKey: 'Contents — jump between sections from the table of contents.',
        sidePanel: SidePanelType.contents,
        opensContents: true,
      ),
      FeatureGuideStep(
        icon: Icons.account_tree_outlined,
        textKey:
            'Outline — see every section of the book listed out, with its study guide.',
        sidePanel: SidePanelType.outline,
        opensOutline: true,
      ),
      FeatureGuideStep(
        icon: Icons.search,
        textKey: 'Search — find a word or phrase inside the current book.',
        sidePanel: SidePanelType.search,
        route: AppRoutes.search,
      ),
      FeatureGuideStep(
        icon: Icons.menu_book,
        textKey: 'Dictionary — look up any Pāli word instantly.',
        sidePanel: SidePanelType.dictionary,
        route: AppRoutes.dictionary,
      ),
      FeatureGuideStep(
        icon: Icons.open_in_new,
        textKey: 'Jump — go to a page number or a connected book.',
      ),
      FeatureGuideStep(
        icon: Icons.view_headline,
        textKey:
            'Display layout — choose how the Pāli and the translation appear: only Pāli, line by line, side by side, or only the translation.',
        opensDisplayLayout: true,
      ),
      FeatureGuideStep(
        icon: Icons.view_week_outlined,
        textKey:
            'Commentaries — show the matching commentary or sub-commentary beside the book, or in a new tab.',
      ),
      FeatureGuideStep(
        icon: Icons.volume_up,
        textKey:
            'Listen — read the passage aloud with text-to-speech; tap again to stop.',
        needsTts: true,
      ),
      FeatureGuideStep(
        icon: Icons.auto_awesome,
        textKey:
            'Ask AI — chat about the section you are reading; one tap can summarize it, explain it, analyse the grammar or draw a mindmap.',
        opensVimamsa: true,
      ),
      FeatureGuideStep(
        icon: Icons.bookmark,
        textKey:
            'Bookmark — save your place and return to it later from the Library.',
        sidePanel: SidePanelType.annotations,
        route: AppRoutes.annotations,
      ),
      FeatureGuideStep(
        icon: Icons.tab_outlined,
        textKey:
            'Tabs — open more than one book at the same time; each tab remembers where you were.',
      ),
    ],
  ),

  // ── Context Menu (selection toolbar) ────────────────────────────────
  FeatureGuideSection(
    id: 'contextMenu',
    icon: Icons.text_fields,
    titleKey: 'Context Menu',
    descKey:
        'Select any text in the reader and a toolbar of smart actions appears above it.',
    steps: [
      FeatureGuideStep(
        icon: Icons.mouse,
        textKey: 'Select text — tap and drag, or double-tap a word.',
      ),
      FeatureGuideStep(
        icon: Icons.border_color,
        textKey: 'Highlight — mark the passage in a colour you choose.',
      ),
      FeatureGuideStep(
        icon: Icons.sticky_note_2_outlined,
        textKey: 'Note — attach your own note to the passage.',
      ),
      FeatureGuideStep(
        icon: Icons.copy,
        textKey: 'Copy — copy the selection as plain text.',
      ),
      FeatureGuideStep(
        icon: Icons.format_quote,
        textKey: 'Excerpt — copy with a formatted citation.',
      ),
      FeatureGuideStep(
        icon: Icons.link,
        textKey: 'Copy Link — copy a shareable link to this exact passage.',
      ),
      FeatureGuideStep(
        icon: Icons.menu_book,
        textKey: 'Dictionary — look up the selected word.',
      ),
      FeatureGuideStep(
        icon: Icons.auto_awesome,
        textKey: 'Explain — ask Vīmaṃsā AI to explain the selection.',
      ),
      FeatureGuideStep(
        icon: Icons.notes,
        textKey: 'Summarize Ch. — summarize the current chapter with AI.',
      ),
      FeatureGuideStep(
        icon: Icons.record_voice_over,
        textKey:
            'Speak — hear the selected text, or start reading aloud from there.',
        needsTts: true,
      ),
      FeatureGuideStep(
        icon: Icons.share,
        textKey: 'Share — share the selection via the system share sheet.',
      ),
      FeatureGuideStep(
        icon: Icons.tune,
        textKey:
            'Customize — Settings → Context Menu lets you reorder, hide, or add apps and AI prompts.',
      ),
    ],
  ),

  // ── Finding things ──────────────────────────────────────────────────
  FeatureGuideSection(
    id: 'find',
    icon: Icons.search,
    titleKey: 'Find Anything',
    descKey:
        'Search the whole Tipiṭaka, jump straight to a sutta, or bring text in from other apps.',
    steps: [
      FeatureGuideStep(
        icon: Icons.search,
        textKey:
            'Search — look for any word or phrase in the whole Tipiṭaka; your recent searches are kept, and you can narrow the search to parts of the Canon.',
        route: AppRoutes.search,
      ),
      FeatureGuideStep(
        icon: Icons.near_me_outlined,
        textKey:
            'Go to sutta — type a sutta code like mn10 and land right on it.',
        opensGoToSutta: true,
      ),
      FeatureGuideStep(
        icon: Icons.reply,
        textKey:
            'Share into ePitaka — select text in any app, share it, and ePitaka searches for it.',
        androidOnly: true,
      ),
      FeatureGuideStep(
        icon: Icons.link,
        textKey:
            'Open links — a passage link copied from ePitaka opens here at the exact spot.',
      ),
    ],
  ),

  // ── Highlights & notes ──────────────────────────────────────────────
  FeatureGuideSection(
    id: 'notes',
    icon: Icons.edit_note,
    titleKey: 'Highlights & Notes',
    descKey: 'Mark up the texts and find your marks again anytime.',
    steps: [
      FeatureGuideStep(
        icon: Icons.edit_note,
        textKey:
            'All in one place — every highlight, note and bookmark listed together, searchable and grouped by book.',
        route: AppRoutes.annotations,
      ),
      FeatureGuideStep(
        icon: Icons.palette,
        textKey: 'Colours — change the colour of a highlight whenever you like.',
      ),
      FeatureGuideStep(
        icon: Icons.cloud_sync_outlined,
        textKey:
            'Sync — sign in with your Google account and your marks follow you to your other devices.',
      ),
    ],
  ),

  // ── AI (Vīmaṃsā) ────────────────────────────────────────────────────
  FeatureGuideSection(
    id: 'ai',
    icon: Icons.auto_awesome_outlined,
    titleKey: 'AI — Vīmaṃsā',
    descKey:
        'Ask the AI about the Tipiṭaka. It searches the Canon and answers with citations.',
    steps: [
      FeatureGuideStep(
        icon: Icons.question_answer,
        textKey:
            'Ask a question — open Vīmaṃsā from the menu and ask anything.',
        route: AppRoutes.aiQa,
      ),
      FeatureGuideStep(
        icon: Icons.auto_awesome,
        textKey:
            'Explain — select text in the reader and tap Explain for a commentary-grounded explanation.',
      ),
      FeatureGuideStep(
        icon: Icons.notes,
        textKey:
            'Summarize — tap Summarize Ch. to get an overview of the current chapter.',
      ),
      FeatureGuideStep(
        icon: Icons.alternate_email,
        textKey:
            'Attach a passage — type @ to attach a sutta or heading to your question.',
      ),
      FeatureGuideStep(
        icon: Icons.history,
        textKey:
            'Chat history — your conversations are saved; continue them anytime.',
      ),
      FeatureGuideStep(
        icon: Icons.smart_toy_outlined,
        textKey:
            'Custom prompts — add your own AI prompts in Settings → Context Menu; use {selectedText} as a placeholder.',
        route: AppRoutes.contextMenuSettings,
      ),
    ],
  ),

  // ── Gavesanā (AI search) ────────────────────────────────────────────
  FeatureGuideSection(
    id: 'gavesana',
    icon: Icons.travel_explore,
    titleKey: 'Gavesanā — AI Search',
    descKey:
        'Describe what you are looking for and the AI hunts down the passages.',
    steps: [
      FeatureGuideStep(
        icon: Icons.travel_explore,
        textKey:
            'Describe it — type what you want to find in your own words; Gavesanā searches the Canon and shows the passages.',
        route: AppRoutes.gavesana,
      ),
      FeatureGuideStep(
        icon: Icons.history,
        textKey:
            'Saved searches — runs you did before are kept; tap one to see its results again.',
      ),
    ],
  ),

  // ── More tools ──────────────────────────────────────────────────────
  FeatureGuideSection(
    id: 'tools',
    icon: Icons.build_outlined,
    titleKey: 'More Tools',
    descKey: 'A few extras you may find handy.',
    steps: [
      FeatureGuideStep(
        icon: Icons.menu_book,
        textKey:
            'Dictionary — a full dictionary screen with suggestions, your lookup history, and extra dictionaries you can add.',
        route: AppRoutes.dictionary,
      ),
      FeatureGuideStep(
        icon: Icons.swap_horiz,
        textKey:
            'Script converter — turn Pāli text into any of 19 scripts; paste, convert, copy.',
        route: AppRoutes.scriptConverter,
      ),
      FeatureGuideStep(
        icon: Icons.map_outlined,
        textKey:
            'Map — the places of the texts on a map; search for a place, person, deity or animal and zoom to it.',
        route: AppRoutes.map,
      ),
      FeatureGuideStep(
        icon: Icons.people_outline,
        textKey:
            'Names — every name in the texts — places, people, deities, animals — with how often each appears.',
        route: AppRoutes.mapNames,
      ),
      FeatureGuideStep(
        icon: Icons.translate,
        textKey:
            'Translation Builder — translate whole books into your language on your device, using your AI key.',
        route: AppRoutes.translatorSettings,
      ),
    ],
  ),

  // ── Settings ────────────────────────────────────────────────────────
  FeatureGuideSection(
    id: 'settings',
    icon: Icons.settings_outlined,
    titleKey: 'Settings',
    descKey: 'Everything you need to personalize ePitaka.',
    steps: [
      FeatureGuideStep(
        icon: Icons.language,
        textKey:
            'Language & script — choose the UI language and the Pāli script (Roman, Devanagari, Sinhala, Myanmar, Thai…).',
        route: AppRoutes.settings,
      ),
      FeatureGuideStep(
        icon: Icons.palette,
        textKey: 'Appearance — themes, accent color and reading colors.',
        route: AppRoutes.appearanceSettings,
      ),
      FeatureGuideStep(
        icon: Icons.download,
        textKey:
            'Translations & Downloads — download, update and reorder translation databases.',
        route: AppRoutes.translationSettings,
      ),
      FeatureGuideStep(
        icon: Icons.menu_book,
        textKey: 'Dictionaries — enable, disable and reorder dictionaries.',
        route: AppRoutes.dictionarySettings,
      ),
      FeatureGuideStep(
        icon: Icons.view_agenda,
        textKey:
            'Reading Options — layout, page numbering, quote format and auto-scroll.',
        route: AppRoutes.readingOptions,
      ),
      FeatureGuideStep(
        icon: Icons.record_voice_over,
        textKey: 'Text-to-Speech — voice, speed, pitch and word replacements.',
        needsTts: true,
        route: AppRoutes.ttsSettings,
      ),
      FeatureGuideStep(
        icon: Icons.view_agenda_outlined,
        textKey:
            'Toolbar — choose which buttons appear in the reader toolbar and drag them into the order you like.',
        route: AppRoutes.toolbarSettings,
      ),
      FeatureGuideStep(
        icon: Icons.auto_awesome,
        textKey: 'AI Q&A — enter your API key and pick models for Vīmaṃsā.',
        route: AppRoutes.settings,
      ),
    ],
  ),

  // ── On a computer (desktop only) ────────────────────────────────────
  FeatureGuideSection(
    id: 'desktop',
    icon: Icons.desktop_windows_outlined,
    titleKey: 'On a Computer',
    descKey: 'ePitaka works like a study desk on a big screen.',
    desktopOnly: true,
    steps: [
      FeatureGuideStep(
        icon: Icons.view_sidebar_outlined,
        textKey:
            'Side panels — the icon rail on the left opens the library, contents, outline, your notes, search, dictionary and more; drag the divider to resize.',
      ),
      FeatureGuideStep(
        icon: Icons.keyboard_outlined,
        textKey:
            'Keyboard shortcuts — every action has one; see and change them in Settings → Keyboard Shortcuts.',
        route: AppRoutes.shortcutSettings,
      ),
      FeatureGuideStep(
        icon: Icons.new_releases_outlined,
        textKey:
            'Updates — ePitaka checks for new versions and offers to download them.',
      ),
    ],
  ),
];
