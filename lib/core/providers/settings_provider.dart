import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/utils/copy_types.dart';
import '../services/app_analytics.dart';
import '../services/google_font_service.dart';
import '../models/context_menu_action.dart';
import '../models/shortcut_override.dart';
import '../models/toolbar_item.dart';
import '../theme/app_colors.dart';
import '../theme/color_pair.dart';
import '../utils/pali_script_converter.dart';

/// UI language for the app interface.
enum AppLanguage {
  english('en', 'English'),
  thai('th', 'ไทย'),
  burmese('my', 'မြန်မာ'),
  sinhala('si', 'සිංහල'),
  vietnamese('vi', 'Tiếng Việt'),
  lao('lo', 'ລາວ'),
  chinese('zh', '简体中文'),
  hindi('hi', 'हिन्दी');

  final String code;
  final String nativeName;

  const AppLanguage(this.code, this.nativeName);
}

/// Theme mode preference.
///
/// Values are appended (never reordered/removed) so the integer stored in
/// SharedPreferences stays stable across app updates.
enum ThemePreference {
  system,
  light,
  dark,
  sepia,
  ocean,
  midnight,
  forest;

  /// The order themes are shown in the Settings UI (light modes grouped
  /// together, dark modes together).
  static const List<ThemePreference> displayOrder = [
    ThemePreference.system,
    ThemePreference.light,
    ThemePreference.sepia,
    ThemePreference.ocean,
    ThemePreference.dark,
    ThemePreference.midnight,
    ThemePreference.forest,
  ];

  /// Whether this theme uses a dark color scheme.
  bool get isDark => switch (this) {
    ThemePreference.dark ||
    ThemePreference.midnight ||
    ThemePreference.forest => true,
    _ => false,
  };
}

/// Library expand level for the book browser.
enum LibraryExpandLevel {
  /// All book groups and nikayas are collapsed by default.
  collapsed,

  /// Category tabs are expanded, but groups inside (sub-nikayas) are collapsed.
  category,

  /// All books and groups are fully expanded.
  expand,
}

/// Display mode for translations in the reader.
enum TranslationDisplayMode { hideJoinLines, lineByLine, sideBySide }

/// What the reader TTS should speak for each line.
///
/// - [translation]: only the (first enabled) translation — the default.
/// - [pali]: only the Pāli text, converted to Sinhala script so system TTS
///   pronounces it correctly (Roman Pāli with diacritics reads poorly).
/// - [both]: Pāli first, then its translation.
enum TtsSpeakMode { translation, pali, both }

/// Which engine synthesizes TTS audio.
///
/// - [system]: the device's installed TTS engine (flutter_tts / platform
///   synthesizer). Works offline on every platform and supports every voice
///   the user has installed.
/// - [genai]: Google's on-device GenAI voice through ML Kit (Android, a few
///   supported Pixel/Galaxy models, 21 locales). Falls back to [system] when
///   the device or the spoken language isn't supported.
/// - [translate]: Google Translate's online voice. Speaks every language
///   Translate supports (including Sinhala and Myanmar) but needs a network
///   connection and has no word highlighting.
///
/// Values are appended (never reordered/removed) and stored by name, so the
/// default stays [system] for existing installs.
enum TtsBackend {
  system,
  genai,
  translate;

  /// Whether this backend can report word progress (used to decide between
  /// paragraph batching and one-line units).
  bool get supportsWordProgress => this == TtsBackend.system;
}

/// How a tap on reader text opens the dictionary.
///
/// Values are appended (never reordered/removed) so the integer stored in
/// SharedPreferences stays stable across app updates.
enum WordLookupGesture {
  /// Two quick taps open the dictionary (the long-standing behavior).
  doubleTap,

  /// A single tap opens the dictionary immediately.
  singleTap,

  /// Tapping reader text does not open the dictionary.
  disabled,
}

/// Text alignment options for reading content.
///
/// Values are appended (never reordered/removed) so the integer stored in
/// SharedPreferences stays stable across app updates.
enum TextAlignOption {
  /// Align text to the start (left for LTR, right for RTL).
  start,

  /// Center the text.
  center,

  /// Align text to the end (right for LTR, left for RTL).
  end,

  /// Justify the text (default).
  justify,
}

/// UI font family choices for the app interface (labels, menus, buttons).
///
/// These fonts apply to the overall UI chrome, not the reading content
/// (Pāli/translations have their own separate font settings).
enum UiFontFamily {
  system('system', 'System Default'),
  inter('inter', 'Inter'),
  roboto('roboto', 'Roboto'),
  openSans('openSans', 'Open Sans'),
  notoSans('notoSans', 'Noto Sans'),
  notoSerif('notoSerif', 'Noto Serif'),
  georgia('georgia', 'Georgia'),
  serif('serif', 'Serif'),
  sansSerif('sans', 'Sans-Serif'),
  mono('mono', 'Monospace');

  final String code;
  final String label;

  const UiFontFamily(this.code, this.label);

  /// Returns the Flutter fontFamily string.
  String get fontFamily {
    switch (this) {
      case UiFontFamily.system:
        return 'Roboto'; // Flutter's default sans-serif
      case UiFontFamily.inter:
        return 'Inter'; // Uses system sans-serif if Inter not bundled
      case UiFontFamily.roboto:
        return 'Roboto';
      case UiFontFamily.openSans:
        return 'OpenSans';
      case UiFontFamily.notoSans:
        return 'NotoSans';
      case UiFontFamily.notoSerif:
        return 'NotoSerif';
      case UiFontFamily.georgia:
        return 'Georgia';
      case UiFontFamily.serif:
        return 'serif';
      case UiFontFamily.sansSerif:
        return 'sans-serif';
      case UiFontFamily.mono:
        return 'monospace';
    }
  }

  static UiFontFamily fromCode(String code) {
    return UiFontFamily.values.firstWhere(
      (f) => f.code == code,
      orElse: () => UiFontFamily.system,
    );
  }
}

/// A font family for reading content.
///
/// Three bundled families ship with the app and need no download. Any family
/// from Google Fonts can be chosen instead — the user searches the catalog in
/// the reading settings and the `google_fonts` package fetches and caches the
/// file the first time the family is drawn.
///
/// A Google font says nothing about the scripts it covers, so the bundled
/// family for the text keeps rendering whatever glyphs the choice lacks (see
/// [LanguageTypography.toTextStyle] and `paliFontFallback`).
class ReadingFontFamily {
  /// Stable id, also what [LanguageTypography] persists. Google fonts are
  /// stored as `gf:<family name>`.
  final String code;

  /// "Serif", "Sans-Serif", "Monospace", or the Google Fonts family name.
  final String label;

  /// Google Fonts family name when this choice came from the catalog, e.g.
  /// "Lora". Null for the bundled families.
  final String? googleFont;

  /// Content-addressed id of an imported custom font, or null for the
  /// bundled families and Google fonts.
  final String? customId;

  const ReadingFontFamily._(
    this.code,
    this.label, {
    this.googleFont,
    this.customId,
  });

  static const ReadingFontFamily serif = ReadingFontFamily._('serif', 'Serif');
  static const ReadingFontFamily sansSerif = ReadingFontFamily._(
    'sans',
    'Sans-Serif',
  );
  static const ReadingFontFamily mono = ReadingFontFamily._(
    'mono',
    'Monospace',
  );

  /// The bundled families, in the order the picker lists them.
  static const List<ReadingFontFamily> values = <ReadingFontFamily>[
    serif,
    sansSerif,
    mono,
  ];

  /// A family picked from Google Fonts, e.g. `ReadingFontFamily.google('Lora')`.
  factory ReadingFontFamily.google(String family) =>
      ReadingFontFamily._('gf:$family', family, googleFont: family);

  /// An imported font from the user's device, registered under
  /// `ufont_<id>` at runtime and persisted as `cf:<id>`.
  factory ReadingFontFamily.custom(String id, String name) =>
      ReadingFontFamily._('cf:$id', name, customId: id);

  /// Whether this is a Google Fonts choice rather than a bundled one.
  bool get isGoogleFont => googleFont != null;

  /// Whether this is a font the user imported from a file.
  bool get isCustomFont => customId != null;

  /// Flutter fontFamily string.
  ///
  /// Bundled fonts only resolve predictably by name: a system font name
  /// resolves differently on every platform. OpenSans is not used because it
  /// lacks ṃ ṅ ṭ ḍ ṇ ḷ. A Google font resolves to the name the package
  /// registers the file under, which also starts its download.
  String get fontFamily {
    final custom = customId;
    if (custom != null) return 'ufont_$custom';
    final google = googleFont;
    if (google != null) return GoogleFontService.instance.familyFor(google);
    return bundledFamily;
  }

  /// The app's own family: this choice for a bundled font, or the serif
  /// default behind a Google font.
  String get bundledFamily {
    switch (code) {
      case 'sans':
        return 'DejaVuSans';
      case 'mono':
        return 'DejaVuSansMono';
      default:
        return 'NotoSerif';
    }
  }

  /// Flutter fontFamily for translation text in [langCode].
  ///
  /// Devanagari-script translations (Hindi, Nepali) cannot use the Roman
  /// serif/sans fonts: NotoSerif and DejaVu carry no Devanagari glyphs, so
  /// the text falls back to a system font whose shaping distorts conjuncts
  /// and vowel signs. Substitute the bundled Devanagari fonts instead —
  /// serif → NotoSerifDevanagari; there is no bundled Devanagari
  /// monospace, so Sans-Serif and Monospace both → NotoSansDevanagari.
  String fontFamilyForLanguage(String? langCode) {
    final google = googleFont;
    if (google != null) return GoogleFontService.instance.familyFor(google);
    return bundledFamilyForLanguage(langCode);
  }

  /// [bundledFamily] adjusted for [langCode]'s script.
  String bundledFamilyForLanguage(String? langCode) {
    const devanagariLangs = {'hi', 'ne'};
    if (langCode == null || !devanagariLangs.contains(langCode)) {
      return bundledFamily;
    }
    switch (code) {
      case 'serif':
        return 'NotoSerifDevanagari';
      default:
        return 'NotoSansDevanagari';
    }
  }

  // WebViews cannot load Flutter's bundled fonts, so they get the matching
  // CSS generic family instead. A Google font is not reachable there either,
  // so it asks for the serif it falls back to.
  String get cssGenericFamily {
    if (googleFont != null) return 'serif';
    switch (code) {
      case 'sans':
        return 'sans-serif';
      case 'mono':
        return 'monospace';
      default:
        return 'serif';
    }
  }

  static ReadingFontFamily fromCode(String code) {
    for (final family in values) {
      if (family.code == code) return family;
    }
    if (code.startsWith('gf:') && code.length > 3) {
      return ReadingFontFamily.google(code.substring(3));
    }
    if (code.startsWith('cf:') && code.length > 3) {
      final id = code.substring(3);
      // The stored record holds the display name; a restored typography only
      // has the id, so the id stands in until the font is picked again.
      return ReadingFontFamily.custom(id, id);
    }
    return serif;
  }

  @override
  bool operator ==(Object other) =>
      other is ReadingFontFamily && other.code == code;

  @override
  int get hashCode => code.hashCode;

  @override
  String toString() => 'ReadingFontFamily($code)';
}

/// Per-language typography settings (applies to both Pali and translations).
class LanguageTypography {
  final double fontSize;
  final double lineHeight;
  final ReadingFontFamily fontFamily;
  final bool bold;
  final bool italic;
  final bool underline;
  final Color? color;

  const LanguageTypography({
    this.fontSize = 17,
    this.lineHeight = 28 / 17,
    this.fontFamily = ReadingFontFamily.serif,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.color,
  });

  LanguageTypography copyWith({
    double? fontSize,
    double? lineHeight,
    ReadingFontFamily? fontFamily,
    bool? bold,
    bool? italic,
    bool? underline,
    Color? color,
    bool clearColor = false,
  }) {
    return LanguageTypography(
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
      fontFamily: fontFamily ?? this.fontFamily,
      bold: bold ?? this.bold,
      italic: italic ?? this.italic,
      underline: underline ?? this.underline,
      color: clearColor ? null : (color ?? this.color),
    );
  }

  Map<String, dynamic> toJson() => {
    'fontSize': fontSize,
    'lineHeight': lineHeight,
    'fontFamily': fontFamily.code,
    // The code alone names an imported font; its display name is persisted
    // beside it so a restored row shows "My Font", not the content id.
    if (fontFamily.isCustomFont) 'fontFamilyLabel': fontFamily.label,
    'bold': bold,
    'italic': italic,
    'underline': underline,
    if (color != null) 'color': color!.toARGB32().toRadixString(16),
  };

  factory LanguageTypography.fromJson(Map<String, dynamic> json) {
    Color? color;
    final colorHex = json['color'] as String?;
    if (colorHex != null && colorHex.isNotEmpty) {
      final val = int.tryParse(colorHex, radix: 16);
      if (val != null) color = Color(val);
    }
    final family = ReadingFontFamily.fromCode(
      (json['fontFamily'] as String?) ?? 'serif',
    );
    final label = json['fontFamilyLabel'] as String?;
    final resolved = family.isCustomFont && label != null && label.isNotEmpty
        ? ReadingFontFamily.custom(family.customId!, label)
        : family;
    return LanguageTypography(
      fontSize: (json['fontSize'] as num?)?.toDouble() ?? 17,
      lineHeight: (json['lineHeight'] as num?)?.toDouble() ?? 28 / 17,
      fontFamily: resolved,
      bold: (json['bold'] as bool?) ?? false,
      italic: (json['italic'] as bool?) ?? false,
      underline: (json['underline'] as bool?) ?? false,
      color: color,
    );
  }

  /// Resolve the effective text color given a fallback.
  Color effectiveColor(Color fallback) => color ?? fallback;

  /// Build the [TextStyle] for this typography.
  ///
  /// Pass [langCode] for translation text so the family is resolved per
  /// language (Devanagari-script translations get their bundled fonts —
  /// see [ReadingFontFamily.fontFamilyForLanguage]).
  TextStyle toTextStyle({required Color fallbackColor, String? langCode}) {
    final custom = fontFamily.customId;
    // A custom value never consults the bundled family: it draws in its own
    // face, with the default serif resolved behind it below.
    final bundled = custom == null
        ? fontFamily.bundledFamilyForLanguage(langCode)
        : null;
    final style = TextStyle(
      fontFamily: bundled,
      fontSize: fontSize,
      height: lineHeight,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
      decoration: underline ? TextDecoration.underline : TextDecoration.none,
      color: effectiveColor(fallbackColor),
    );
    if (custom != null) {
      // The imported face draws the text; the app's default serif for the
      // language stays behind it for glyphs it lacks (Devanagari included).
      return style.copyWith(
        fontFamily: 'ufont_$custom',
        fontFamilyFallback: [
          ReadingFontFamily.serif.bundledFamilyForLanguage(langCode),
        ],
      );
    }
    final google = fontFamily.googleFont;
    if (google == null) return style;
    // Real 400/700/italic cuts from the chosen family, with the bundled font
    // behind it for glyphs the Google font does not carry.
    return GoogleFontService.instance.apply(google, style, fallback: bundled);
  }

  /// Value equality: two typographies that render identically compare
  /// equal. Needed by the reader's per-paragraph rebuild memoization,
  /// where typography instances are compared across rebuilds.
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LanguageTypography &&
        other.fontSize == fontSize &&
        other.lineHeight == lineHeight &&
        other.fontFamily == fontFamily &&
        other.bold == bold &&
        other.italic == italic &&
        other.underline == underline &&
        other.color == color;
  }

  @override
  int get hashCode => Object.hash(
    fontSize,
    lineHeight,
    fontFamily,
    bold,
    italic,
    underline,
    color,
  );
}

/// Default Pali typography.
const _defaultPaliTypography = LanguageTypography(
  fontSize: 19,
  lineHeight: 32 / 19,
  fontFamily: ReadingFontFamily.serif,
  bold: false,
  italic: false,
  underline: false,
);

/// Default translation typography.
const _defaultTranslationTypography = LanguageTypography(
  fontSize: 17,
  lineHeight: 28 / 17,
  fontFamily: ReadingFontFamily.serif,
  bold: false,
  italic: false,
  underline: false,
);

/// Granular typography settings per language type.
class TypographySettings {
  /// Typography for Pali text (key: 'pali').
  final LanguageTypography pali;

  /// Per-language translation typography overrides (key: language code).
  final Map<String, LanguageTypography> languageOverrides;

  const TypographySettings({
    this.pali = _defaultPaliTypography,
    this.languageOverrides = const {},
  });

  /// Get the font size for a specific translation language.
  /// Falls back to the default translation font size if no override exists.
  double fontSizeFor(String langCode) {
    return languageOverrides[langCode]?.fontSize ??
        _defaultTranslationTypography.fontSize;
  }

  /// Supports: `<b>`, `<i>`, `<u>`, `<h1-6>`, `<br>` for a specific translation language.
  double lineHeightFor(String langCode) {
    return languageOverrides[langCode]?.lineHeight ??
        _defaultTranslationTypography.lineHeight;
  }

  /// Get the full typography for a specific translation language.
  LanguageTypography typographyFor(String langCode) {
    return languageOverrides[langCode] ?? _defaultTranslationTypography;
  }

  TypographySettings copyWith({
    LanguageTypography? pali,
    Map<String, LanguageTypography>? languageOverrides,
  }) {
    return TypographySettings(
      pali: pali ?? this.pali,
      languageOverrides: languageOverrides ?? this.languageOverrides,
    );
  }
}

/// Safely resolve a stored word-lookup gesture, falling back to single-tap
/// when the value is missing or out of range.
WordLookupGesture _safeWordLookupGesture(int? index) {
  if (index == null || index < 0 || index >= WordLookupGesture.values.length) {
    return WordLookupGesture.singleTap;
  }
  return WordLookupGesture.values[index];
}

/// Safely resolve a stored theme index, falling back to the system theme
/// when the value is missing or out of range.
ThemePreference _safeThemePreference(int? index) {
  if (index == null || index < 0 || index >= ThemePreference.values.length) {
    return ThemePreference.system;
  }
  return ThemePreference.values[index];
}

/// Parse a display mode string to enum.
TranslationDisplayMode _parseDisplayMode(String s) {
  switch (s) {
    case 'lineByLine':
      return TranslationDisplayMode.lineByLine;
    case 'sideBySide':
      return TranslationDisplayMode.sideBySide;
    case 'hideJoinLines':
      return TranslationDisplayMode.hideJoinLines;
    default:
      return TranslationDisplayMode.lineByLine;
  }
}

CopyQuoteFormat _parseCopyQuoteFormat(String s) {
  switch (s) {
    case 'bookId':
      return CopyQuoteFormat.bookId;
    case 'bookName':
      return CopyQuoteFormat.bookName;
    case 'full':
      return CopyQuoteFormat.full;
    default:
      return CopyQuoteFormat.none;
  }
}

CopyScope _parseCopyScope(String s) {
  switch (s) {
    case 'pali':
      return CopyScope.pali;
    case 'translation':
      return CopyScope.translation;
    default:
      return CopyScope.both;
  }
}

/// Application settings persisted via SharedPreferences.
class AppSettings {
  final AppLanguage appLanguage;
  final ThemePreference themePreference;
  final String primaryTranslationLang;
  final String secondaryTranslationLang;
  final bool showPali;
  final bool showTranslation;

  /// Ordered list of language codes whose translations are enabled for display.
  /// The order determines which translation is spoken by TTS (first one wins)
  /// and the display priority in the reader.
  final List<String> enabledTranslations;

  final TranslationDisplayMode translationDisplayMode;
  final TypographySettings typography;
  final UiFontFamily uiFontFamily;
  final Color accentColor;

  /// Pāli text color pair (light + dark mode).
  final ColorPair paliColorPair;

  /// Legacy single translation colour pair (light + dark mode). Kept so old
  /// saves can be read once and moved into [translationColorOverrides];
  /// editing one when several translations are shown no longer applies to
  /// all of them.
  final ColorPair translationColorPair;

  /// Translation colours the user picked, keyed by language code. Any code
  /// works — there is no fixed language list. A language without an entry
  /// draws in its preset palette colour.
  final Map<String, ColorPair> translationColorOverrides;

  /// Languages whose translations are currently shown to the user: the
  /// explicitly enabled ones, or the primary translation when none are
  /// enabled (and translations are shown). Shared by the font-size controls
  /// and the reader so every surface resolves the same set.
  List<String> get visibleTranslationLangs {
    if (enabledTranslations.isNotEmpty) {
      return List<String>.of(enabledTranslations);
    }
    if (showTranslation) return [primaryTranslationLang];
    return const [];
  }

  /// Translation languages TTS reads, in display order: every visible
  /// translation, or just the first when [ttsFirstTranslationOnly] is on.
  List<String> get ttsTranslationLangs {
    final langs = visibleTranslationLangs;
    return ttsFirstTranslationOnly && langs.isNotEmpty ? [langs.first] : langs;
  }

  /// Convenience: resolve Pāli color for the current brightness.
  Color paliColorFor(Brightness brightness) =>
      paliColorPair.resolve(brightness);

  /// Convenience: the colour used where one translation colour is needed
  /// (copying, the onboarding picker): the first visible language's.
  Color translationColorFor(Brightness brightness) => translationColorPairFor(
    visibleTranslationLangs.isEmpty
        ? primaryTranslationLang
        : visibleTranslationLangs.first,
  ).resolve(brightness);

  /// Whether the user picked a translation colour for any language.
  bool get hasCustomTranslationColor =>
      translationColorOverrides.isNotEmpty ||
      translationColorPair != ColorPair.translation;

  /// Every visible language's colour pair, in display order.
  Map<String, ColorPair> get translationColorPairs => {
    for (final code in visibleTranslationLangs)
      code: translationColorPairFor(code),
  };

  /// The colour pair used for [langCode]'s translation: that language's own
  /// pick when the user made one, otherwise the preset colour for its
  /// position among the visible translations. Picking a colour for one
  /// language never changes another's.
  ColorPair translationColorPairFor(String langCode) {
    final picked = translationColorOverrides[langCode];
    if (picked != null) return picked;
    final langs = visibleTranslationLangs;
    final index = langs.indexOf(langCode);
    return ColorPair.translationAt(index < 0 ? langs.length : index);
  }

  /// Resolve [langCode]'s translation colour for [brightness].
  Color translationColorForLang(Brightness brightness, String langCode) =>
      translationColorPairFor(langCode).resolve(brightness);

  /// The Pāli color for light mode (legacy access).
  Color get paliColor => paliColorPair.light;

  /// The translation color for light mode (legacy access).
  Color get translationColor => translationColorFor(Brightness.light);

  final String pageNumberingSystem;
  final bool keepScreenOn;

  /// Voice for translation lines.
  final String ttsVoice;

  /// Voice for Pāli lines.
  /// Separated from [ttsVoice] so users can pick a different Hindi voice
  /// for Pāli pronunciation vs. the translation language voice.
  final String ttsPaliVoice;
  final double ttsSpeed;

  /// Speech rate for Pāli lines, separate from [ttsSpeed] so Pāli can be
  /// read slower/faster than the translation. Pāli lines are spoken in
  /// Devanagari (Hindi) — a slower rate often reads Pāli more clearly.
  final double ttsPaliSpeed;
  final double ttsPitch;

  /// What the reader TTS reads for each line: the translation, the Pāli
  /// (converted to Devanagari/Hindi — the best voice for Pāli), or both.
  /// Defaults to [TtsSpeakMode.translation].
  final TtsSpeakMode ttsSpeakMode;

  /// Whether TTS reads only the first visible translation instead of all
  /// of them. Off by default: every visible translation is read in the
  /// order the reader shows them.
  final bool ttsFirstTranslationOnly;

  /// Quote/citation format when copying text.
  final CopyQuoteFormat copyQuoteFormat;

  /// Custom quote format template with placeholders.
  /// Placeholders: {book_id}, {book_name}, {heading}, {vri_page}, {pts_page}, {thai_page}, {myanmar_page}
  /// Default: "- {book_name} > {heading} VRI p.{vri_page}"
  final String quoteTemplate;

  /// Whether to use full book name (true) or book ID (false) in quotes.
  final bool useBookName;

  /// Whether to include section heading in quotes.
  final bool includeHeading;

  /// Page numbering system to use in quotes: vri, pts, thai, myanmar.
  final String quotePageNumberSystem;

  /// Default copy scope (Pāli, translation, or both).
  final CopyScope copyDefaultScope;

  /// Whether copied (and shared) text ends with a link that opens the
  /// passage in the app — and on the website when the app is not installed.
  final bool copyIncludeLink;

  /// Pāli script conversion target (e.g. Roman, Sinhala, Thai, Myanmar).
  final Script paliScript;

  /// Whether Pāli variant annotations wrapped in square brackets
  /// (e.g. "[variant reading]") are stripped from displayed Pāli text.
  /// Defaults to true (hidden) for a cleaner reading/search display.
  final bool stripVariantAnnotations;

  /// Whether inlined book-link chips (links to commentaries and other
  /// connected books shown under the relevant Pāli lines) are rendered in
  /// the reader. Defaults to true.
  final bool showBookLinks;

  /// Whether section headings (e.g. "5. Vijjasuttaṁ") are rendered in the
  /// reader. Defaults to true; hiding them keeps only the running text.
  final bool showHeadings;

  /// Whether page-break markers (the numbered page badges, e.g. "105") are
  /// rendered in the reader. Defaults to true.
  final bool showPageNumbers;

  /// Whether the reader app bar + bottom toolbar auto-hide on scroll down
  /// (and reappear on scroll up). Defaults to true (ticked).
  final bool autoHideToolbar;

  /// How a tap on a word opens the dictionary from the reader: single-tap
  /// (default) or double-tap.
  final WordLookupGesture wordLookupGesture;

  /// Text alignment for reading content (start, center, end, justify).
  /// Defaults to justify for a book-like reading experience.
  final TextAlignOption textAlign;

  /// Line height for reading content in pixels.
  /// Additional pixels added to the font's default line height.
  /// Defaults to 0 (use font default).
  final int lineHeight;

  /// Paragraph spacing for reading content in pixels.
  /// Extra space added between paragraphs.
  /// Defaults to 8 pixels.
  final int paragraphSpacing;

  /// Left page margin of the reading column in logical pixels.
  /// Defaults to 12, matching the reader's original fixed inset.
  final int readingPaddingLeft;

  /// Right page margin of the reading column in logical pixels.
  /// Defaults to 20, matching the reader's original margin.
  final int readingPaddingRight;

  /// Letter spacing (tracking) for reading content in pixels.
  /// Added between characters of the reader body text.
  /// Defaults to 0 (use the font's natural spacing).
  final int letterSpacing;

  /// How deeply the library browser tree expands by default.
  final LibraryExpandLevel libraryExpandLevel;

  /// Whether MDX dictionary entries are collapsed by default (true) or
  /// expanded (false) in the dictionary panel. Defaults to true (collapsed)
  /// to prevent rendering heavy entries until the user expands them.
  final bool mdxCollapseByDefault;

  /// Per-language selected translation version suffix (null/empty = default).
  final Map<String, String> translationVersionMap;

  /// Persisted width of the left desktop side panel (search, contents,
  /// library). 0 means the user never resized it, so the screen-size-aware
  /// default is used instead.
  final double leftPanelWidth;

  /// Persisted width of the right desktop side panel (dictionary).
  /// 0 means the user never resized it, so the screen-size-aware default
  /// is used instead.
  final double rightPanelWidth;

  /// Serialized desktop docking layout (the `docking` package's stringify
  /// format). Empty string = never customized, use the default layout.
  final String desktopLayout;

  /// Whether the user last placed the dictionary as the independent right
  /// column (true) vs. docked inside the sidebar (false). Persisted so word
  /// lookups reopen the dictionary where the user left it.
  final bool dictOnRight;

  /// Whether the user moved the desktop sidebar to the right side of the
  /// window (true) or kept it on the left (false).
  final bool sidebarOnRight;

  /// Fraction (0..1) of the sidebar height taken by the docked dictionary.
  /// 0 means the user never resized it, so the default is used instead.
  final double dictionaryDockFraction;

  /// The reader text-selection context menu: which actions appear, in what
  /// order, plus any added external apps / custom AI prompts.
  final List<ContextMenuAction> contextMenuActions;

  /// Whether the user has already been shown the one-time Feature Guide
  /// welcome (during first-run indexing or on the Library screen).
  final bool featureGuideSeen;

  /// Anonymous usage statistics (Firebase Analytics). Default on.
  final bool analyticsEnabled;

  /// Automatic crash/error reports (Firebase Crashlytics). Default on.
  final bool crashReportsEnabled;

  /// The reader bottom toolbar: which built-in actions appear and in what
  /// order (drag-to-reorder in Settings → Toolbar).
  final List<ToolbarItem> toolbarItems;

  /// The user's own keyboard shortcuts by catalog id (Settings → Keyboard
  /// Shortcuts). Only changed shortcuts are here.
  /// A null value means the user left that shortcut with no keys.
  final Map<String, SingleActivator?> shortcutOverrides;

  /// Script/language for Pāli TTS: 'kn' (Kannada), 'te' (Telugu), 'si' (Sinhala),
  /// 'hi' (Hindi/Sanskrit). Kannada is the default because its voice reads
  /// Pāli phonemes faithfully (Google Translate's Hindi voice does not).
  /// Hindi enables Devanagari conversion + replacement.
  final String ttsScript;

  /// Engine that synthesizes speech (see [TtsBackend]). Defaults to the
  /// device's system TTS engine.
  final TtsBackend ttsBackend;

  static const Color defaultPaliColor = Color(0xFF000000);
  static const Color defaultTranslationColor = Color(0xFF33312E);

  const AppSettings({
    this.appLanguage = AppLanguage.english,
    this.themePreference = ThemePreference.system,
    this.primaryTranslationLang = 'en',
    this.secondaryTranslationLang = 'th',
    this.showPali = true,
    this.showTranslation = true,
    this.enabledTranslations = const [],
    this.translationDisplayMode = TranslationDisplayMode.lineByLine,
    this.typography = const TypographySettings(),
    this.uiFontFamily = UiFontFamily.system,
    this.accentColor = AppColors.accentSaffron,
    this.paliColorPair = ColorPair.pali,
    this.translationColorPair = ColorPair.translation,
    this.translationColorOverrides = const {},
    this.pageNumberingSystem = 'vri',
    this.keepScreenOn = false,
    this.ttsVoice = 'default',
    this.ttsPaliVoice = 'default',
    this.ttsSpeed = 1.0,
    this.ttsPaliSpeed = 1.0,
    this.ttsPitch = 1.0,
    this.ttsSpeakMode = TtsSpeakMode.translation,
    this.ttsFirstTranslationOnly = false,
    this.ttsScript = 'kn',
    this.ttsBackend = TtsBackend.system,
    this.copyQuoteFormat = CopyQuoteFormat.none,
    this.copyDefaultScope = CopyScope.both,
    this.copyIncludeLink = true,
    this.paliScript = Script.roman,
    this.stripVariantAnnotations = true,
    this.showBookLinks = true,
    this.showHeadings = true,
    this.showPageNumbers = true,
    this.autoHideToolbar = true,
    this.wordLookupGesture = WordLookupGesture.singleTap,
    this.textAlign = TextAlignOption.justify,
    this.lineHeight = 0,
    this.paragraphSpacing = 8,
    this.readingPaddingLeft = 12,
    this.readingPaddingRight = 20,
    this.letterSpacing = 0,
    this.libraryExpandLevel = LibraryExpandLevel.category,
    this.mdxCollapseByDefault = true,
    this.translationVersionMap = const {},
    this.leftPanelWidth = 0,
    this.rightPanelWidth = 0,
    this.desktopLayout = '',
    this.dictOnRight = false,
    this.sidebarOnRight = false,
    this.dictionaryDockFraction = 0,
    this.contextMenuActions = const [],
    this.featureGuideSeen = false,
    this.analyticsEnabled = true,
    this.crashReportsEnabled = true,
    this.toolbarItems = const [],
    this.shortcutOverrides = const {},
    this.quoteTemplate = '- {book_name} > {heading} VRI p.{vri_page}',
    this.useBookName = true,
    this.includeHeading = true,
    this.quotePageNumberSystem = 'vri',
  });

  AppSettings copyWith({
    AppLanguage? appLanguage,
    ThemePreference? themePreference,
    String? primaryTranslationLang,
    String? secondaryTranslationLang,
    bool? showPali,
    bool? showTranslation,
    List<String>? enabledTranslations,
    TranslationDisplayMode? translationDisplayMode,
    TypographySettings? typography,
    UiFontFamily? uiFontFamily,
    Color? accentColor,
    ColorPair? paliColorPair,
    ColorPair? translationColorPair,
    Map<String, ColorPair>? translationColorOverrides,
    String? pageNumberingSystem,
    bool? keepScreenOn,
    String? ttsVoice,
    String? ttsPaliVoice,
    double? ttsSpeed,
    double? ttsPaliSpeed,
    double? ttsPitch,
    TtsSpeakMode? ttsSpeakMode,
    bool? ttsFirstTranslationOnly,
    String? ttsScript,
    TtsBackend? ttsBackend,
    CopyQuoteFormat? copyQuoteFormat,
    CopyScope? copyDefaultScope,
    bool? copyIncludeLink,
    Script? paliScript,
    LibraryExpandLevel? libraryExpandLevel,
    TextAlignOption? textAlign,
    int? lineHeight,
    int? paragraphSpacing,
    int? readingPaddingLeft,
    int? readingPaddingRight,
    int? letterSpacing,
    bool? mdxCollapseByDefault,
    bool? stripVariantAnnotations,
    bool? showBookLinks,
    bool? showHeadings,
    bool? showPageNumbers,
    bool? autoHideToolbar,
    WordLookupGesture? wordLookupGesture,
    Map<String, String>? translationVersionMap,
    double? leftPanelWidth,
    double? rightPanelWidth,
    String? desktopLayout,
    bool? dictOnRight,
    bool? sidebarOnRight,
    double? dictionaryDockFraction,
    List<ContextMenuAction>? contextMenuActions,
    bool? featureGuideSeen,
    bool? analyticsEnabled,
    bool? crashReportsEnabled,
    List<ToolbarItem>? toolbarItems,
    Map<String, SingleActivator?>? shortcutOverrides,
    String? quoteTemplate,
    bool? useBookName,
    bool? includeHeading,
    String? quotePageNumberSystem,
  }) {
    return AppSettings(
      appLanguage: appLanguage ?? this.appLanguage,
      themePreference: themePreference ?? this.themePreference,
      primaryTranslationLang:
          primaryTranslationLang ?? this.primaryTranslationLang,
      secondaryTranslationLang:
          secondaryTranslationLang ?? this.secondaryTranslationLang,
      showPali: showPali ?? this.showPali,
      showTranslation: showTranslation ?? this.showTranslation,
      enabledTranslations: enabledTranslations ?? this.enabledTranslations,
      translationDisplayMode:
          translationDisplayMode ?? this.translationDisplayMode,
      typography: typography ?? this.typography,
      uiFontFamily: uiFontFamily ?? this.uiFontFamily,
      accentColor: accentColor ?? this.accentColor,
      paliColorPair: paliColorPair ?? this.paliColorPair,
      translationColorPair: translationColorPair ?? this.translationColorPair,
      translationColorOverrides:
          translationColorOverrides ?? this.translationColorOverrides,
      pageNumberingSystem: pageNumberingSystem ?? this.pageNumberingSystem,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
      ttsVoice: ttsVoice ?? this.ttsVoice,
      ttsPaliVoice: ttsPaliVoice ?? this.ttsPaliVoice,
      ttsSpeed: ttsSpeed ?? this.ttsSpeed,
      ttsPaliSpeed: ttsPaliSpeed ?? this.ttsPaliSpeed,
      ttsPitch: ttsPitch ?? this.ttsPitch,
      ttsSpeakMode: ttsSpeakMode ?? this.ttsSpeakMode,
      ttsFirstTranslationOnly:
          ttsFirstTranslationOnly ?? this.ttsFirstTranslationOnly,
      ttsScript: ttsScript ?? this.ttsScript,
      ttsBackend: ttsBackend ?? this.ttsBackend,
      copyQuoteFormat: copyQuoteFormat ?? this.copyQuoteFormat,
      copyDefaultScope: copyDefaultScope ?? this.copyDefaultScope,
      copyIncludeLink: copyIncludeLink ?? this.copyIncludeLink,
      paliScript: paliScript ?? this.paliScript,
      libraryExpandLevel: libraryExpandLevel ?? this.libraryExpandLevel,
      textAlign: textAlign ?? this.textAlign,
      lineHeight: lineHeight ?? this.lineHeight,
      paragraphSpacing: paragraphSpacing ?? this.paragraphSpacing,
      readingPaddingLeft: readingPaddingLeft ?? this.readingPaddingLeft,
      readingPaddingRight: readingPaddingRight ?? this.readingPaddingRight,
      letterSpacing: letterSpacing ?? this.letterSpacing,
      mdxCollapseByDefault: mdxCollapseByDefault ?? this.mdxCollapseByDefault,
      stripVariantAnnotations:
          stripVariantAnnotations ?? this.stripVariantAnnotations,
      showBookLinks: showBookLinks ?? this.showBookLinks,
      showHeadings: showHeadings ?? this.showHeadings,
      showPageNumbers: showPageNumbers ?? this.showPageNumbers,
      autoHideToolbar: autoHideToolbar ?? this.autoHideToolbar,
      wordLookupGesture: wordLookupGesture ?? this.wordLookupGesture,
      translationVersionMap:
          translationVersionMap ?? this.translationVersionMap,
      leftPanelWidth: leftPanelWidth ?? this.leftPanelWidth,
      rightPanelWidth: rightPanelWidth ?? this.rightPanelWidth,
      desktopLayout: desktopLayout ?? this.desktopLayout,
      dictOnRight: dictOnRight ?? this.dictOnRight,
      sidebarOnRight: sidebarOnRight ?? this.sidebarOnRight,
      dictionaryDockFraction:
          dictionaryDockFraction ?? this.dictionaryDockFraction,
      contextMenuActions: contextMenuActions ?? this.contextMenuActions,
      featureGuideSeen: featureGuideSeen ?? this.featureGuideSeen,
      analyticsEnabled: analyticsEnabled ?? this.analyticsEnabled,
      crashReportsEnabled: crashReportsEnabled ?? this.crashReportsEnabled,
      toolbarItems: toolbarItems ?? this.toolbarItems,
      shortcutOverrides: shortcutOverrides ?? this.shortcutOverrides,
      quoteTemplate: quoteTemplate ?? this.quoteTemplate,
      useBookName: useBookName ?? this.useBookName,
      includeHeading: includeHeading ?? this.includeHeading,
      quotePageNumberSystem:
          quotePageNumberSystem ?? this.quotePageNumberSystem,
    );
  }
}

/// Provider for [AppSettings] backed by SharedPreferences.
class SettingsNotifier extends StateNotifier<AppSettings> {
  SettingsNotifier(this._prefs) : super(const AppSettings());

  SharedPreferences? _prefs;

  void init(SharedPreferences prefs) {
    _prefs = prefs;
    _load();
    _moveLegacyTranslationColourIntoLanguages();
    _moveCardColoursIntoReadingColours();
  }

  // Every translation used to share one colour. That single colour moves to
  // each language shown at the time, so changing one language later leaves
  // the others alone.
  void _moveLegacyTranslationColourIntoLanguages() {
    final legacy = state.translationColorPair;
    if (legacy == ColorPair.translation) return;
    if (state.translationColorOverrides.isNotEmpty) return;
    final langs = state.visibleTranslationLangs;
    if (langs.isEmpty) return;
    final overrides = {for (final code in langs) code: legacy};
    state = state.copyWith(
      translationColorOverrides: overrides,
      translationColorPair: ColorPair.translation,
    );
    _prefs?.setString(
      'translation_color_pair',
      jsonEncode(ColorPair.translation.toJson()),
    );
    _prefs?.setString(
      'translation_color_overrides',
      _saveTranslationColours(overrides),
    );
  }

  // Typography cards used to store their own colour, which silently won
  // over the reading colour. Colours now live only in the reading colour
  // pairs, so a colour saved the old way moves there once and is cleared.
  void _moveCardColoursIntoReadingColours() {
    final pali = state.typography.pali;
    final paliColor = pali.color;
    // A card colour was used as-is in both light and dark mode.
    if (paliColor != null) {
      setPaliColorPair(
        ColorPair(light: paliColor, dark: paliColor, darkPicked: true),
      );
      setPaliTypography(pali.copyWith(clearColor: true));
    }
    final coloured = {
      for (final e in state.typography.languageOverrides.entries)
        if (e.value.color != null) e.key: e.value,
    };
    if (coloured.isEmpty) return;
    // One translation colour serves every language: keep the one the reader
    // showed first.
    final keep = state.visibleTranslationLangs.firstWhere(
      coloured.containsKey,
      orElse: () => coloured.keys.first,
    );
    final keptColor = coloured[keep]!.color!;
    setTranslationColorPairForLang(
      keep,
      ColorPair(light: keptColor, dark: keptColor, darkPicked: true),
    );
    for (final e in coloured.entries) {
      setLanguageTypography(e.key, e.value.copyWith(clearColor: true));
    }
  }

  /// Load a [ColorPair] from [key].  Falls back to reading the legacy
  /// single-color keys (`pali_color` / `translation_color`) for migration:
  /// if the new JSON key doesn't exist but the old hex key does, we
  /// construct a [ColorPair] and immediately persist the new format so
  /// the old key is never read again.
  ColorPair _loadColorPair(
    String key,
    ColorPair fallback, {
    String? legacyHexKey,
  }) {
    final prefs = _prefs;
    if (prefs == null) return fallback;

    // Try new JSON format first
    final raw = prefs.getString(key);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        return ColorPair.fromJson(decoded);
      } catch (_) {
        // Fall through to legacy
      }
    }

    // Migrate from legacy single hex-color key
    if (legacyHexKey != null) {
      final hex = prefs.getString(legacyHexKey);
      if (hex != null && hex.isNotEmpty) {
        final val = int.tryParse(hex, radix: 16);
        if (val != null) {
          final pair = ColorPair.fromLight(Color(val));
          // Persist new format and remove old key
          prefs.setString(key, jsonEncode(pair.toJson()));
          prefs.remove(legacyHexKey);
          return pair;
        }
      }
    }

    return fallback;
  }

  Map<String, ColorPair> _loadTranslationColours() {
    final prefs = _prefs;
    if (prefs == null) return const {};
    final raw = prefs.getString('translation_color_overrides');
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map(
        (code, value) =>
            MapEntry(code, ColorPair.fromJson(value as Map<String, dynamic>)),
      );
    } catch (_) {
      return const {};
    }
  }

  String _saveTranslationColours(Map<String, ColorPair> colours) =>
      jsonEncode(colours.map((code, pair) => MapEntry(code, pair.toJson())));

  Map<String, LanguageTypography> _loadLanguageOverrides() {
    final prefs = _prefs;
    if (prefs == null) return const {};

    final raw = prefs.getString('lang_typography_overrides');
    if (raw == null || raw.isEmpty) return const {};

    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map(
        (key, value) => MapEntry(
          key,
          LanguageTypography.fromJson(value as Map<String, dynamic>),
        ),
      );
    } catch (_) {
      return const {};
    }
  }

  String _saveLanguageOverrides(Map<String, LanguageTypography> overrides) {
    return jsonEncode(
      overrides.map((key, value) => MapEntry(key, value.toJson())),
    );
  }

  LanguageTypography _loadPaliTypography() {
    final prefs = _prefs;
    if (prefs == null) return _defaultPaliTypography;

    final raw = prefs.getString('pali_typography');
    if (raw == null || raw.isEmpty) return _defaultPaliTypography;

    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return LanguageTypography.fromJson(decoded);
    } catch (_) {
      return _defaultPaliTypography;
    }
  }

  List<String> _loadEnabledTranslations() {
    final prefs = _prefs;
    if (prefs == null) return const [];
    final raw = prefs.getStringList('enabled_translations');
    if (raw == null) return const [];
    return raw;
  }

  List<ContextMenuAction> _loadContextMenuActions() {
    final prefs = _prefs;
    if (prefs == null) return defaultContextMenuActions();
    final raw = prefs.getString('context_menu_actions');
    if (raw == null || raw.isEmpty) return defaultContextMenuActions();
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final actions = decoded
          .whereType<Map<String, dynamic>>()
          .map(ContextMenuAction.fromJson)
          .where((a) => a.id.isNotEmpty)
          .toList();
      if (actions.isEmpty) return defaultContextMenuActions();
      // A saved list from an older app version won't contain built-ins that
      // were added later (e.g. highlight, note). Append the missing ones
      // (enabled, in default order) so they show up in the reader toolbar
      // and in Settings without wiping the user's custom order/toggles.
      return _mergeMissingBuiltins(actions);
    } catch (_) {
      return defaultContextMenuActions();
    }
  }

  /// Append any built-in actions from [ContextMenuBuiltins.defaults] that
  /// are missing from [actions], preserving the user's existing order and
  /// only touching the tail of the list. Missing items use their default
  /// enabled state (Apple-only Look Up / Speak start off elsewhere).
  List<ContextMenuAction> _mergeMissingBuiltins(
    List<ContextMenuAction> actions,
  ) {
    final present = actions
        .where((a) => a.builtinId != null)
        .map((a) => a.builtinId)
        .toSet();
    final missing = [
      for (final id in ContextMenuBuiltins.defaults)
        if (!present.contains(id)) id,
    ];
    if (missing.isEmpty) return actions;
    return [
      ...actions,
      for (final id in missing)
        ContextMenuAction(
          id: 'builtin:$id',
          kind: ContextMenuActionKind.builtin,
          builtinId: id,
          enabled: ContextMenuBuiltins.defaultEnabledFor(id),
        ),
    ];
  }

  List<ToolbarItem> _loadToolbarItems() {
    final prefs = _prefs;
    if (prefs == null) return defaultToolbarItems();
    final raw = prefs.getString('toolbar_items');
    if (raw == null || raw.isEmpty) return defaultToolbarItems();
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final items = decoded
          .whereType<Map<String, dynamic>>()
          .map(ToolbarItem.fromJson)
          .where((i) => i.id.isNotEmpty)
          .toList();
      if (items.isEmpty) return defaultToolbarItems();
      // A saved list from an older app version won't contain built-ins that
      // were added later. Append the missing ones (enabled, in default
      // order) so they show up in the toolbar and in Settings without
      // wiping the user's custom order/toggles. Legacy ids (e.g. the old
      // one-shot "summarize") are migrated to their replacement first.
      return _mergeMissingToolbarItems(_migrateToolbarItems(items));
    } catch (_) {
      return defaultToolbarItems();
    }
  }

  /// Add any built-in toolbar actions from [ToolbarBuiltins.defaults]
  /// that are missing from [items], preserving the user's existing order.
  /// A missing item goes at the end, or after the item named in
  /// [ToolbarBuiltins.mergeAfter] when that one is present. Missing items
  /// use their default enabled state (bookmark starts off).
  ///
  /// Legacy ids are migrated via [ToolbarBuiltins.migrateId] first so an
  /// old "summarize" entry becomes "aiAsk" in place (keeping the user's
  /// position/toggle), and unknown ids are dropped.
  List<ToolbarItem> _migrateToolbarItems(List<ToolbarItem> items) {
    final seen = <String>{};
    final migrated = <ToolbarItem>[];
    for (final item in items) {
      final id = ToolbarBuiltins.migrateId(item.id);
      if (id == null || !seen.add(id)) continue;
      migrated.add(
        id == item.id ? item : ToolbarItem(id: id, enabled: item.enabled),
      );
    }
    return migrated;
  }

  List<ToolbarItem> _mergeMissingToolbarItems(List<ToolbarItem> items) {
    final present = items.map((i) => i.id).toSet();
    final missing = [
      for (final id in ToolbarBuiltins.defaults)
        if (!present.contains(id)) id,
    ];
    if (missing.isEmpty) return items;
    final merged = [...items];
    for (final id in missing) {
      final item = ToolbarItem(
        id: id,
        enabled: ToolbarBuiltins.defaultEnabledFor(id),
      );
      final anchor = ToolbarBuiltins.mergeAfter[id];
      final at = anchor == null ? -1 : merged.indexWhere((i) => i.id == anchor);
      if (at < 0) {
        merged.add(item);
      } else {
        merged.insert(at + 1, item);
      }
    }
    return merged;
  }

  /// Quote templates saved by older versions didn't start with "- ", but the
  /// excerpt/citation is now always rendered as a dash-prefixed line. Prepend
  /// the dash prefix once so existing templates keep working unchanged.
  String _migrateQuoteTemplate(String template) {
    final t = template.trim();
    if (t.isEmpty || t.startsWith('-') || t.startsWith('—')) {
      return template;
    }
    return '- $template';
  }

  Map<String, String> _loadTranslationVersionMap() {
    final prefs = _prefs;
    if (prefs == null) return const {};
    final raw = prefs.getString('translation_version_map');
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final map = decoded.map((k, v) => MapEntry(k, v as String));
      if (map['my'] == 'nissaya') {
        map.remove('my');
        prefs.setString('translation_version_map', jsonEncode(map));
      }
      return map;
    } catch (_) {
      return const {};
    }
  }

  void _load() {
    final prefs = _prefs;
    if (prefs == null) return;

    Color readColor(String key, Color fallback) {
      final hex = prefs.getString(key);
      if (hex == null || hex.isEmpty) return fallback;
      final val = int.tryParse(hex, radix: 16);
      return val != null ? Color(val) : fallback;
    }

    final displayModeStr =
        prefs.getString('translation_display_mode') ?? 'lineByLine';

    final appLangCode = prefs.getString('app_language') ?? 'en';

    state = AppSettings(
      appLanguage: AppLanguage.values.firstWhere(
        (l) => l.code == appLangCode,
        orElse: () => AppLanguage.english,
      ),
      // Clamp so a corrupt/out-of-range stored value can't crash startup.
      themePreference: _safeThemePreference(prefs.getInt('theme_preference')),
      primaryTranslationLang: prefs.getString('primary_lang') ?? 'en',
      secondaryTranslationLang: prefs.getString('secondary_lang') ?? 'th',
      showPali: prefs.getBool('show_pali') ?? true,
      showTranslation: prefs.getBool('show_translation') ?? true,
      enabledTranslations: _loadEnabledTranslations(),
      translationDisplayMode: _parseDisplayMode(displayModeStr),
      typography: TypographySettings(
        pali: _loadPaliTypography(),
        languageOverrides: _loadLanguageOverrides(),
      ),
      uiFontFamily: UiFontFamily.fromCode(
        prefs.getString('ui_font_family') ?? 'system',
      ),
      accentColor: readColor('accent_color', AppColors.accentSaffron),
      paliColorPair: _loadColorPair(
        'pali_color_pair',
        ColorPair.pali,
        legacyHexKey: 'pali_color',
      ),
      translationColorPair: _loadColorPair(
        'translation_color_pair',
        ColorPair.translation,
        legacyHexKey: 'translation_color',
      ),
      translationColorOverrides: _loadTranslationColours(),
      pageNumberingSystem: prefs.getString('page_numbering') ?? 'vri',
      keepScreenOn: prefs.getBool('keep_screen_on') ?? false,
      ttsVoice: prefs.getString('tts_voice') ?? 'default',
      ttsPaliVoice: prefs.getString('tts_pali_voice') ?? 'default',
      ttsSpeed: prefs.getDouble('tts_speed') ?? 1.0,
      ttsPaliSpeed: prefs.getDouble('tts_pali_speed') ?? 1.0,
      ttsPitch: prefs.getDouble('tts_pitch') ?? 1.0,
      ttsSpeakMode: _parseTtsSpeakMode(prefs.getString('tts_speak_mode')),
      ttsFirstTranslationOnly:
          prefs.getBool('tts_first_translation_only') ?? false,
      ttsScript: prefs.getString('tts_script') ?? 'kn',
      ttsBackend: _parseTtsBackend(prefs.getString('tts_backend')),
      copyQuoteFormat: _parseCopyQuoteFormat(
        prefs.getString('copy_quote_format') ?? 'none',
      ),
      copyDefaultScope: _parseCopyScope(
        prefs.getString('copy_default_scope') ?? 'both',
      ),
      copyIncludeLink: prefs.getBool('copy_include_link') ?? true,
      paliScript: _parseScript(prefs.getString('pali_script')),
      libraryExpandLevel:
          LibraryExpandLevel.values[prefs.getInt('library_expand_level') ??
              LibraryExpandLevel.category.index],
      mdxCollapseByDefault: prefs.getBool('mdx_collapse_by_default') ?? true,
      stripVariantAnnotations:
          prefs.getBool('strip_variant_annotations') ?? true,
      showBookLinks: prefs.getBool('show_book_links') ?? true,
      showHeadings: prefs.getBool('show_headings') ?? true,
      showPageNumbers: prefs.getBool('show_page_numbers') ?? true,
      autoHideToolbar: prefs.getBool('auto_hide_toolbar') ?? true,
      wordLookupGesture: _safeWordLookupGesture(
        prefs.getInt('word_lookup_gesture'),
      ),
      textAlign:
          TextAlignOption.values[(prefs.getInt('text_align') ??
                  TextAlignOption.justify.index)
              .clamp(0, TextAlignOption.values.length - 1)],
      lineHeight: (prefs.getInt('line_height') ?? 0).clamp(0, 100),
      paragraphSpacing: (prefs.getInt('paragraph_spacing') ?? 8).clamp(0, 100),
      readingPaddingLeft: (prefs.getInt('reading_padding_left') ?? 12).clamp(
        0,
        80,
      ),
      readingPaddingRight: (prefs.getInt('reading_padding_right') ?? 20).clamp(
        0,
        80,
      ),
      letterSpacing: (prefs.getInt('letter_spacing') ?? 0).clamp(0, 10),
      translationVersionMap: _loadTranslationVersionMap(),
      leftPanelWidth: prefs.getDouble('left_panel_width') ?? 0,
      rightPanelWidth: prefs.getDouble('right_panel_width') ?? 0,
      desktopLayout: prefs.getString('desktop_layout') ?? '',
      dictOnRight: prefs.getBool('dict_on_right') ?? false,
      sidebarOnRight: prefs.getBool('sidebar_on_right') ?? false,
      dictionaryDockFraction: prefs.getDouble('dict_dock_fraction') ?? 0,
      contextMenuActions: _loadContextMenuActions(),
      featureGuideSeen: prefs.getBool('feature_guide_seen') ?? false,
      analyticsEnabled: prefs.getBool('analytics_enabled') ?? true,
      crashReportsEnabled: prefs.getBool('crash_reports_enabled') ?? true,
      toolbarItems: _loadToolbarItems(),
      shortcutOverrides: decodeOverrides(prefs.getString('shortcut_overrides')),
      quoteTemplate: _migrateQuoteTemplate(
        prefs.getString('quote_template') ??
            '- {book_name} > {heading} VRI p.{vri_page}',
      ),
      useBookName: prefs.getBool('use_book_name') ?? true,
      includeHeading: prefs.getBool('include_heading') ?? true,
      quotePageNumberSystem: prefs.getString('quote_page_system') ?? 'vri',
    );
  }

  Future<void> setAppLanguage(AppLanguage lang) async {
    // The Pāli script follows the UI language: English → roman, Hindi →
    // devanagari, Thai → thai, … (see [scriptForLanguageCode]).
    final script = scriptForLanguageCode(lang.code);
    state = state.copyWith(appLanguage: lang, paliScript: script);
    await _prefs?.setString('app_language', lang.code);
    await _prefs?.setString('pali_script', script.name);
  }

  Future<void> setThemePreference(ThemePreference pref) async {
    state = state.copyWith(themePreference: pref);
    await _prefs?.setInt('theme_preference', pref.index);
  }

  Future<void> setUiFontFamily(UiFontFamily font) async {
    state = state.copyWith(uiFontFamily: font);
    await _prefs?.setString('ui_font_family', font.code);
  }

  Future<void> setPrimaryTranslationLang(String lang) async {
    state = state.copyWith(primaryTranslationLang: lang);
    await _prefs?.setString('primary_lang', lang);
  }

  Future<void> setSecondaryTranslationLang(String lang) async {
    state = state.copyWith(secondaryTranslationLang: lang);
    await _prefs?.setString('secondary_lang', lang);
  }

  Future<void> setShowPali(bool value) async {
    state = state.copyWith(showPali: value);
    await _prefs?.setBool('show_pali', value);
  }

  Future<void> setShowTranslation(bool value) async {
    state = state.copyWith(showTranslation: value);
    await _prefs?.setBool('show_translation', value);
  }

  Future<void> setSideBySide(bool value) async {
    state = state.copyWith(
      translationDisplayMode: value
          ? TranslationDisplayMode.sideBySide
          : TranslationDisplayMode.lineByLine,
    );
    await _prefs?.setString(
      'translation_display_mode',
      state.translationDisplayMode.name,
    );
  }

  Future<void> setTranslationDisplayMode(TranslationDisplayMode mode) async {
    state = state.copyWith(translationDisplayMode: mode);
    await _prefs?.setString('translation_display_mode', mode.name);
  }

  /// Set the display mode for the current session WITHOUT persisting it.
  ///
  /// Used for transient, programmatic overrides — e.g. TTS temporarily
  /// forcing line-by-line (the only mode with per-line anchors for the
  /// fine-scroll) — so the user's saved preference is never clobbered,
  /// even if the override is never explicitly undone (app killed, screen
  /// disposed, etc.).
  void setTranslationDisplayModeTemporary(TranslationDisplayMode mode) {
    state = state.copyWith(translationDisplayMode: mode);
  }

  /// Toggle a translation language on/off in the enabled ordered list.
  Future<void> setTranslationEnabled(String langCode, bool enabled) async {
    final current = List<String>.from(state.enabledTranslations);
    if (enabled) {
      if (!current.contains(langCode)) {
        current.add(langCode);
      }
    } else {
      current.remove(langCode);
    }
    state = state.copyWith(enabledTranslations: current);
    await _prefs?.setStringList('enabled_translations', current);
  }

  /// Set the full ordered list of enabled translations (for drag-to-reorder).
  Future<void> setTranslationsOrder(List<String> orderedCodes) async {
    state = state.copyWith(enabledTranslations: orderedCodes);
    await _prefs?.setStringList('enabled_translations', orderedCodes);
  }

  Future<void> setLanguageTypography(
    String langCode,
    LanguageTypography typography,
  ) async {
    final overrides = Map<String, LanguageTypography>.from(
      state.typography.languageOverrides,
    );
    overrides[langCode] = typography;
    final newTypo = state.typography.copyWith(languageOverrides: overrides);
    state = state.copyWith(typography: newTypo);
    await _prefs?.setString(
      'lang_typography_overrides',
      _saveLanguageOverrides(overrides),
    );
  }

  Future<void> setPaliTypography(LanguageTypography typography) async {
    final newTypo = state.typography.copyWith(pali: typography);
    state = state.copyWith(typography: newTypo);
    await _prefs?.setString('pali_typography', jsonEncode(typography.toJson()));
  }

  /// Puts every card whose imported font has no stored record any more back
  /// on Serif. A font file deleted outside the app drops its record at
  /// start-up, and the card would otherwise keep that font's name.
  Future<void> clearMissingCustomFonts(Set<String> storedIds) async {
    final typography = state.typography;
    final missing = <String>{
      for (final typo in [typography.pali, ...typography.languageOverrides.values])
        if (typo.fontFamily.customId case final id?)
          if (!storedIds.contains(id)) id,
    };
    for (final id in missing) {
      await clearCustomFontFamily(id);
    }
  }

  /// Puts every card that uses the imported font [customId] (Pāli and each
  /// translation language) back on Serif, after that font was removed. A card
  /// left on it would keep showing the font's name over fallback text.
  Future<void> clearCustomFontFamily(String customId) async {
    final typography = state.typography;
    if (typography.pali.fontFamily.customId == customId) {
      await setPaliTypography(
        typography.pali.copyWith(fontFamily: ReadingFontFamily.serif),
      );
    }
    for (final entry in typography.languageOverrides.entries) {
      if (entry.value.fontFamily.customId != customId) continue;
      await setLanguageTypography(
        entry.key,
        entry.value.copyWith(fontFamily: ReadingFontFamily.serif),
      );
    }
  }

  /// Increase the font size for Pāli and every enabled translation by
  /// [delta] (clamped to the 12–40px range). Used by the keyboard
  /// shortcuts (Ctrl/Cmd + / -).
  Future<void> increaseFontSize([double delta = 1]) async {
    await _adjustFontSize(delta);
  }

  /// Decrease the font size for Pāli and every enabled translation by
  /// [delta] (clamped to the 12–40px range).
  Future<void> decreaseFontSize([double delta = 1]) async {
    await _adjustFontSize(-delta);
  }

  /// Increase only the Pāli font size by [delta] (clamped to 12–40px).
  Future<void> increasePaliFontSize([double delta = 1]) async {
    await _adjustPaliFontSize(delta);
  }

  /// Decrease only the Pāli font size by [delta] (clamped to 12–40px).
  Future<void> decreasePaliFontSize([double delta = 1]) async {
    await _adjustPaliFontSize(-delta);
  }

  Future<void> _adjustPaliFontSize(double delta) async {
    final typography = state.typography;
    final newPali = typography.pali.copyWith(
      fontSize: (typography.pali.fontSize + delta).clamp(12.0, 40.0),
    );
    final newTypo = typography.copyWith(pali: newPali);
    state = state.copyWith(typography: newTypo);
    await _prefs?.setString('pali_typography', jsonEncode(newPali.toJson()));
  }

  /// Increase only the translation font sizes by [delta] (clamped to
  /// 12–40px). Scales every visible translation — and any previously
  /// customized language — in lockstep, mirroring [_adjustFontSize] but
  /// leaving the Pāli size untouched.
  Future<void> increaseTranslationFontSize([double delta = 1]) async {
    await _adjustTranslationFontSize(delta);
  }

  /// Decrease only the translation font sizes by [delta] (clamped to
  /// 12–40px).
  Future<void> decreaseTranslationFontSize([double delta = 1]) async {
    await _adjustTranslationFontSize(-delta);
  }

  Future<void> _adjustTranslationFontSize(double delta) async {
    final typography = state.typography;
    final visibleLangs = state.visibleTranslationLangs;

    // Scale EVERY visible translation, plus any previously customized
    // language. Translations without an override get one created here
    // (seeded from their current effective size) so they keep scaling on
    // subsequent adjustments.
    final langsToScale = <String>{
      ...typography.languageOverrides.keys,
      ...visibleLangs,
    };
    if (langsToScale.isEmpty) return;
    final newOverrides = <String, LanguageTypography>{};
    for (final lang in langsToScale) {
      final effective = typography.typographyFor(lang);
      newOverrides[lang] = effective.copyWith(
        fontSize: (effective.fontSize + delta).clamp(12.0, 40.0),
      );
    }

    final newTypo = typography.copyWith(languageOverrides: newOverrides);
    state = state.copyWith(typography: newTypo);
    await _prefs?.setString(
      'lang_typography_overrides',
      _saveLanguageOverrides(newOverrides),
    );
  }

  Future<void> _adjustFontSize(double delta) async {
    final typography = state.typography;
    final newPali = typography.pali.copyWith(
      fontSize: (typography.pali.fontSize + delta).clamp(12.0, 40.0),
    );

    final visibleLangs = state.visibleTranslationLangs;

    // Scale EVERY visible translation in lockstep with the Pāli size, plus
    // any previously customized language. Translations without an override
    // get one created here (seeded from their current effective size, i.e.
    // the 17px default) so they keep scaling on subsequent adjustments.
    // Without this, `typographyFor` fell back to the fixed default and the
    // translation font size never changed.
    final langsToScale = <String>{
      ...typography.languageOverrides.keys,
      ...visibleLangs,
    };
    final newOverrides = <String, LanguageTypography>{};
    for (final lang in langsToScale) {
      final effective = typography.typographyFor(lang);
      newOverrides[lang] = effective.copyWith(
        fontSize: (effective.fontSize + delta).clamp(12.0, 40.0),
      );
    }

    final newTypo = typography.copyWith(
      pali: newPali,
      languageOverrides: newOverrides,
    );
    state = state.copyWith(typography: newTypo);
    await _prefs?.setString('pali_typography', jsonEncode(newPali.toJson()));
    await _prefs?.setString(
      'lang_typography_overrides',
      _saveLanguageOverrides(newOverrides),
    );
  }

  Future<void> setTypography(TypographySettings settings) async {
    state = state.copyWith(typography: settings);
  }

  Future<void> setAccentColor(Color color) async {
    state = state.copyWith(accentColor: color);
    await _prefs?.setString('accent_color', color.toARGB32().toRadixString(16));
  }

  Future<void> setPaliColor(Color lightColor) async {
    final pair = state.paliColorPair.withLight(lightColor);
    state = state.copyWith(paliColorPair: pair);
    await _prefs?.setString('pali_color_pair', jsonEncode(pair.toJson()));
  }

  Future<void> setPaliColorPair(ColorPair pair) async {
    state = state.copyWith(paliColorPair: pair);
    await _prefs?.setString('pali_color_pair', jsonEncode(pair.toJson()));
  }

  /// Pick a light-mode colour for one translation language. Other languages
  /// keep theirs.
  Future<void> setTranslationColorForLang(
    String langCode,
    Color lightColor,
  ) async {
    await setTranslationColorPairForLang(
      langCode,
      state.translationColorPairFor(langCode).withLight(lightColor),
    );
  }

  /// Pick a full pair (e.g. a dark-mode colour) for one language.
  Future<void> setTranslationColorPairForLang(
    String langCode,
    ColorPair pair,
  ) async {
    final overrides = {...state.translationColorOverrides, langCode: pair};
    state = state.copyWith(translationColorOverrides: overrides);
    await _prefs?.setString(
      'translation_color_overrides',
      _saveTranslationColours(overrides),
    );
  }

  /// Set one colour for every translation currently shown. Used where only a
  /// single translation colour can be offered (onboarding).
  Future<void> setTranslationColor(Color lightColor) async {
    await setTranslationColorPair(
      state
          .translationColorPairFor(
            state.visibleTranslationLangs.isEmpty
                ? state.primaryTranslationLang
                : state.visibleTranslationLangs.first,
          )
          .withLight(lightColor),
    );
  }

  /// Apply [pair] to every translation currently shown.
  Future<void> setTranslationColorPair(ColorPair pair) async {
    final langs = state.visibleTranslationLangs.isEmpty
        ? [state.primaryTranslationLang]
        : state.visibleTranslationLangs;
    final overrides = {
      ...state.translationColorOverrides,
      for (final code in langs) code: pair,
    };
    state = state.copyWith(translationColorOverrides: overrides);
    await _prefs?.setString(
      'translation_color_overrides',
      _saveTranslationColours(overrides),
    );
  }

  Future<void> setPageNumberingSystem(String system) async {
    state = state.copyWith(pageNumberingSystem: system);
    await _prefs?.setString('page_numbering', system);
  }

  Future<void> setKeepScreenOn(bool value) async {
    state = state.copyWith(keepScreenOn: value);
    await _prefs?.setBool('keep_screen_on', value);
  }

  Future<void> setTtsVoice(String voice) async {
    state = state.copyWith(ttsVoice: voice);
    await _prefs?.setString('tts_voice', voice);
  }

  Future<void> setTtsPaliVoice(String voice) async {
    state = state.copyWith(ttsPaliVoice: voice);
    await _prefs?.setString('tts_pali_voice', voice);
  }

  Future<void> setTtsSpeed(double speed) async {
    state = state.copyWith(ttsSpeed: speed);
    await _prefs?.setDouble('tts_speed', speed);
  }

  Future<void> setTtsPaliSpeed(double speed) async {
    state = state.copyWith(ttsPaliSpeed: speed);
    await _prefs?.setDouble('tts_pali_speed', speed);
  }

  Future<void> setTtsPitch(double pitch) async {
    state = state.copyWith(ttsPitch: pitch);
    await _prefs?.setDouble('tts_pitch', pitch);
  }

  /// Set what the reader TTS speaks for each line (translation / Pāli / both).
  Future<void> setTtsSpeakMode(TtsSpeakMode mode) async {
    state = state.copyWith(ttsSpeakMode: mode);
    await _prefs?.setString('tts_speak_mode', mode.name);
  }

  /// Set whether TTS reads only the first visible translation (true) or
  /// all of them in display order (false).
  Future<void> setTtsFirstTranslationOnly(bool value) async {
    state = state.copyWith(ttsFirstTranslationOnly: value);
    await _prefs?.setBool('tts_first_translation_only', value);
  }

  /// Set the script/language for Pāli TTS (Kannada, Telugu, Sinhala, Hindi).
  Future<void> setTtsScript(String script) async {
    state = state.copyWith(ttsScript: script);
    await _prefs?.setString('tts_script', script);
  }

  /// Select which engine synthesizes speech.
  Future<void> setTtsBackend(TtsBackend backend) async {
    state = state.copyWith(ttsBackend: backend);
    await _prefs?.setString('tts_backend', backend.name);
  }

  Future<void> setCopyQuoteFormat(CopyQuoteFormat format) async {
    state = state.copyWith(copyQuoteFormat: format);
    await _prefs?.setString('copy_quote_format', format.name);
  }

  Future<void> setCopyDefaultScope(CopyScope scope) async {
    state = state.copyWith(copyDefaultScope: scope);
    await _prefs?.setString('copy_default_scope', scope.name);
  }

  Future<void> setCopyIncludeLink(bool value) async {
    state = state.copyWith(copyIncludeLink: value);
    await _prefs?.setBool('copy_include_link', value);
  }

  Future<void> setPaliScript(Script script) async {
    state = state.copyWith(paliScript: script);
    await _prefs?.setString('pali_script', script.name);
  }

  Future<void> setStripVariantAnnotations(bool value) async {
    state = state.copyWith(stripVariantAnnotations: value);
    await _prefs?.setBool('strip_variant_annotations', value);
  }

  /// Set how a tap on reader text opens the dictionary (double-tap or
  /// single-tap).
  Future<void> setWordLookupGesture(WordLookupGesture gesture) async {
    state = state.copyWith(wordLookupGesture: gesture);
    await _prefs?.setInt('word_lookup_gesture', gesture.index);
  }

  /// Set the text alignment for reading content.
  Future<void> setTextAlign(TextAlignOption align) async {
    state = state.copyWith(textAlign: align);
    await _prefs?.setInt('text_align', align.index);
  }

  /// Set the line height for reading content in pixels.
  Future<void> setLineHeight(int height) async {
    final clamped = height.clamp(0, 100);
    state = state.copyWith(lineHeight: clamped);
    await _prefs?.setInt('line_height', clamped);
  }

  /// Set the paragraph spacing for reading content in pixels.
  Future<void> setParagraphSpacing(int spacing) async {
    final clamped = spacing.clamp(0, 100);
    state = state.copyWith(paragraphSpacing: clamped);
    await _prefs?.setInt('paragraph_spacing', clamped);
  }

  /// Set the left page margin of the reading column in pixels.
  Future<void> setReadingPaddingLeft(int padding) async {
    final clamped = padding.clamp(0, 80);
    state = state.copyWith(readingPaddingLeft: clamped);
    await _prefs?.setInt('reading_padding_left', clamped);
  }

  /// Set the right page margin of the reading column in pixels.
  Future<void> setReadingPaddingRight(int padding) async {
    final clamped = padding.clamp(0, 80);
    state = state.copyWith(readingPaddingRight: clamped);
    await _prefs?.setInt('reading_padding_right', clamped);
  }

  /// Set the letter spacing for reading content in pixels.
  Future<void> setLetterSpacing(int spacing) async {
    final clamped = spacing.clamp(0, 10);
    state = state.copyWith(letterSpacing: clamped);
    await _prefs?.setInt('letter_spacing', clamped);
  }

  /// Toggle the inlined book-link chips (commentary links) in the reader.
  Future<void> setShowBookLinks(bool value) async {
    state = state.copyWith(showBookLinks: value);
    await _prefs?.setBool('show_book_links', value);
  }

  /// Temporarily toggle book links for the current session WITHOUT
  /// persisting. Used by the reader toolbar's quick "Show Inline Commentaries"
  /// checkbox so a temporary hide never changes the user's saved
  /// preference — the persisted value returns on the next app start.
  void setShowBookLinksTemporary(bool value) {
    state = state.copyWith(showBookLinks: value);
  }

  /// Toggle section headings in the reader.
  Future<void> setShowHeadings(bool value) async {
    state = state.copyWith(showHeadings: value);
    await _prefs?.setBool('show_headings', value);
  }

  /// Toggle page-break markers (page numbers) in the reader.
  Future<void> setShowPageNumbers(bool value) async {
    state = state.copyWith(showPageNumbers: value);
    await _prefs?.setBool('show_page_numbers', value);
  }

  /// Toggle whether the reader app bar + bottom toolbar auto-hide on
  /// scroll. Persisted; defaults to true.
  Future<void> setAutoHideToolbar(bool value) async {
    state = state.copyWith(autoHideToolbar: value);
    await _prefs?.setBool('auto_hide_toolbar', value);
  }

  Future<void> setLibraryExpandLevel(LibraryExpandLevel level) async {
    state = state.copyWith(libraryExpandLevel: level);
    await _prefs?.setInt('library_expand_level', level.index);
  }

  Future<void> setMdxCollapseByDefault(bool value) async {
    state = state.copyWith(mdxCollapseByDefault: value);
    await _prefs?.setBool('mdx_collapse_by_default', value);
  }

  Future<void> setQuoteTemplate(String template) async {
    state = state.copyWith(quoteTemplate: template);
    await _prefs?.setString('quote_template', template);
  }

  Future<void> setUseBookName(bool value) async {
    state = state.copyWith(useBookName: value);
    await _prefs?.setBool('use_book_name', value);
  }

  Future<void> setIncludeHeading(bool value) async {
    state = state.copyWith(includeHeading: value);
    await _prefs?.setBool('include_heading', value);
  }

  Future<void> setQuotePageNumberSystem(String system) async {
    state = state.copyWith(quotePageNumberSystem: system);
    await _prefs?.setString('quote_page_system', system);
  }

  /// Persist the width of the left desktop side panel.
  Future<void> setLeftPanelWidth(double width) async {
    state = state.copyWith(leftPanelWidth: width);
    await _prefs?.setDouble('left_panel_width', width);
  }

  /// Persist the width of the right desktop side panel.
  Future<void> setRightPanelWidth(double width) async {
    state = state.copyWith(rightPanelWidth: width);
    await _prefs?.setDouble('right_panel_width', width);
  }

  /// Persist the serialized desktop docking layout (or clear it by passing
  /// an empty string, which resets the layout to the default).
  Future<void> setDesktopLayout(String layout) async {
    state = state.copyWith(desktopLayout: layout);
    await _prefs?.setString('desktop_layout', layout);
  }

  /// Persist whether the dictionary lives as the independent right column
  /// (true) vs. docked inside the sidebar (false).
  Future<void> setDictOnRight(bool value) async {
    state = state.copyWith(dictOnRight: value);
    await _prefs?.setBool('dict_on_right', value);
  }

  /// Persist whether the desktop sidebar sits on the right side of the
  /// window (true) vs. the left (false).
  Future<void> setSidebarOnRight(bool value) async {
    state = state.copyWith(sidebarOnRight: value);
    await _prefs?.setBool('sidebar_on_right', value);
  }

  /// Persist the fraction (0..1) of the sidebar height taken by the docked
  /// dictionary.
  Future<void> setDictionaryDockFraction(double fraction) async {
    state = state.copyWith(dictionaryDockFraction: fraction);
    await _prefs?.setDouble('dict_dock_fraction', fraction);
  }

  /// Replace the full ordered context-menu action list.
  Future<void> setContextMenuActions(List<ContextMenuAction> actions) async {
    state = state.copyWith(contextMenuActions: actions);
    await _prefs?.setString(
      'context_menu_actions',
      jsonEncode(actions.map((a) => a.toJson()).toList()),
    );
  }

  /// Toggle whether a context-menu action is enabled.
  Future<void> setContextMenuActionEnabled(String id, bool enabled) async {
    final actions = state.contextMenuActions
        .map((a) => a.id == id ? a.copyWith(enabled: enabled) : a)
        .toList();
    await setContextMenuActions(actions);
  }

  /// Update a custom AI prompt action's name/text.
  Future<void> updateContextMenuPrompt(
    String id, {
    required String promptName,
    required String prompt,
  }) async {
    final actions = state.contextMenuActions
        .map(
          (a) => a.id == id
              ? a.copyWith(promptName: promptName, prompt: prompt)
              : a,
        )
        .toList();
    await setContextMenuActions(actions);
  }

  /// Remove a context-menu action (external app or custom prompt).
  Future<void> removeContextMenuAction(String id) async {
    final actions = state.contextMenuActions.where((a) => a.id != id).toList();
    await setContextMenuActions(actions);
  }

  /// Reset context-menu actions and their display order to defaults.
  Future<void> resetContextMenuActions() async {
    await setContextMenuActions(defaultContextMenuActions());
  }

  /// Replace the full ordered reader-toolbar item list.
  Future<void> setToolbarItems(List<ToolbarItem> items) async {
    state = state.copyWith(toolbarItems: items);
    await _prefs?.setString(
      'toolbar_items',
      jsonEncode(items.map((i) => i.toJson()).toList()),
    );
  }

  /// Toggle whether a reader-toolbar action is shown.
  Future<void> setToolbarItemEnabled(String id, bool enabled) async {
    final items = state.toolbarItems
        .map((i) => i.id == id ? i.copyWith(enabled: enabled) : i)
        .toList();
    await setToolbarItems(items);
  }

  /// Reset reader-toolbar items and their display order to defaults.
  Future<void> resetToolbarItems() async {
    await setToolbarItems(defaultToolbarItems());
  }

  /// Use [activator] for the keyboard shortcut [id] instead of its defaults;
  /// null leaves [id] with no keys at all.
  Future<void> setShortcutOverride(String id, SingleActivator? activator) =>
      _saveShortcutOverrides({...state.shortcutOverrides, id: activator});

  /// Give the keyboard shortcut [id] its default combinations back.
  Future<void> clearShortcutOverride(String id) =>
      _saveShortcutOverrides({...state.shortcutOverrides}..remove(id));

  /// Give every keyboard shortcut its default combinations back.
  Future<void> resetShortcutOverrides() => _saveShortcutOverrides(const {});

  Future<void> _saveShortcutOverrides(
    Map<String, SingleActivator?> overrides,
  ) async {
    state = state.copyWith(shortcutOverrides: overrides);
    if (overrides.isEmpty) {
      await _prefs?.remove('shortcut_overrides');
    } else {
      await _prefs?.setString('shortcut_overrides', encodeOverrides(overrides));
    }
  }

  /// Mark the one-time Feature Guide welcome as shown (or reset it).
  Future<void> setFeatureGuideSeen(bool seen) async {
    state = state.copyWith(featureGuideSeen: seen);
    await _prefs?.setBool('feature_guide_seen', seen);
  }

  Future<void> setAnalyticsEnabled(bool enabled) async {
    state = state.copyWith(analyticsEnabled: enabled);
    await _prefs?.setBool('analytics_enabled', enabled);
    await AppAnalytics.instance.setCollectionEnabled(analyticsEnabled: enabled);
  }

  Future<void> setCrashReportsEnabled(bool enabled) async {
    state = state.copyWith(crashReportsEnabled: enabled);
    await _prefs?.setBool('crash_reports_enabled', enabled);
    await AppAnalytics.instance.setCollectionEnabled(crashEnabled: enabled);
  }

  /// Set the translation version (suffix) to use for a language code.
  /// Pass `null` or empty string to use the default version.
  Future<void> setTranslationVersion(String langCode, String? suffix) async {
    final current = Map<String, String>.from(state.translationVersionMap);
    if (suffix == null || suffix.isEmpty) {
      current.remove(langCode);
    } else {
      current[langCode] = suffix;
    }
    state = state.copyWith(translationVersionMap: current);
    await _prefs?.setString('translation_version_map', jsonEncode(current));
  }

  /// Re-emit the current settings so widgets rebuild after a change that
  /// lives outside [AppSettings] — currently the downloaded Pāli font, which
  /// [paliReadingFontFamily] resolves from a global (see
  /// `setDownloadedPaliFonts`).
  void refresh() {
    state = state.copyWith();
  }

  /// Returns the display name for a script in the current app language.
  String scriptDisplayName(Script script) {
    for (final info in listOfScripts) {
      if (info.script == script) return info.nameInLocale;
    }
    return script.englishName;
  }
}

Script _parseScript(String? value) {
  if (value == null || value.isEmpty) return Script.roman;
  return Script.values.firstWhere(
    (s) => s.name == value,
    orElse: () => Script.roman,
  );
}

TtsBackend _parseTtsBackend(String? value) {
  if (value == null || value.isEmpty) return TtsBackend.system;
  return TtsBackend.values.firstWhere(
    (b) => b.name == value,
    orElse: () => TtsBackend.system,
  );
}

TtsSpeakMode _parseTtsSpeakMode(String? value) {
  if (value == null || value.isEmpty) return TtsSpeakMode.translation;
  return TtsSpeakMode.values.firstWhere(
    (m) => m.name == value,
    orElse: () => TtsSpeakMode.translation,
  );
}

final settingsProvider = StateNotifierProvider<SettingsNotifier, AppSettings>((
  ref,
) {
  return SettingsNotifier(null);
});
