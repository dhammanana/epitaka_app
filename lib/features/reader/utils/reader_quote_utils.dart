import '../providers/reader_provider.dart';

/// Builds a citation string from the template by replacing placeholders.
///
/// The [template] can contain any of the following placeholders:
/// - `{book_id}` — the book's ID (e.g. "dn1")
/// - `{book_name}` — the full book name (e.g. "Brahmajāla Sutta")
/// - `{heading}` — the nearest section heading (e.g. "1. The Net of Views")
/// - `{para_id}` — the paragraph ID of the first selected paragraph
/// - `{vri_page}` — VRI edition page number
/// - `{pts_page}` — PTS edition page number
/// - `{thai_page}` — Thai edition page number
/// - `{myanmar_page}` — Myanmar edition page number
///
/// Both `{book_id}` and `{book_name}` are replaced regardless — the user
/// controls which one to use by typing the placeholder they want.
/// `{heading}` is replaced with the heading title if available, or removed.
/// `{para_id}` is replaced with the paraId string representation.
/// Each page placeholder is replaced with the correct value from
/// [pageNumbers] (keyed by system code: 'vri', 'pts', 'thai', 'my').
/// If a page number is missing for a system, the placeholder becomes empty.
String buildCitationFromTemplate(
  String template,
  String bookId,
  String? bookName,
  ParagraphHeading? heading,
  Map<String, String> pageNumbers, {
  int? paraId,
}) {
  String result = template;

  // Always replace both book_id and book_name — user picks which to use
  result = result.replaceAll('{book_id}', bookId);
  result = result.replaceAll('{book_name}', bookName ?? bookId);

  // Replace heading or remove the placeholder
  if (heading != null && heading.title.isNotEmpty) {
    result = result.replaceAll('{heading}', heading.title);
  } else {
    result = result.replaceAll('{heading}', '');
  }

  // Replace para_id placeholder with the paragraph ID
  if (paraId != null) {
    result = result.replaceAll('{para_id}', paraId.toString());
  } else {
    result = result.replaceAll('{para_id}', '');
  }

  // Drop the page label (e.g. "VRI p.{vri_page}") when that system has
  // no page number, otherwise the citation ends with a dangling "VRI p."
  // with no number.
  result = _stripEmptyPageLabel(result, 'vri_page', pageNumbers['vri']);
  result = _stripEmptyPageLabel(result, 'pts_page', pageNumbers['pts']);
  result = _stripEmptyPageLabel(result, 'thai_page', pageNumbers['thai']);
  result = _stripEmptyPageLabel(result, 'myanmar_page', pageNumbers['my']);

  // Replace each page placeholder with the correct value from the map
  result = result.replaceAll('{vri_page}', pageNumbers['vri'] ?? '');
  result = result.replaceAll('{pts_page}', pageNumbers['pts'] ?? '');
  result = result.replaceAll('{thai_page}', pageNumbers['thai'] ?? '');
  result = result.replaceAll('{myanmar_page}', pageNumbers['my'] ?? '');

  // Clean up: remove double spaces, leading/trailing punctuation when
  // a placeholder was empty, and trim.
  result = result.replaceAll(RegExp(r'\s+'), ' ').trim();
  // Remove dangling leading punctuation like "> " or "— " that was left
  // when {heading} was empty. A leading "- " (the excerpt dash prefix,
  // e.g. "- {book_id} VRI p.12") is intentional, so plain hyphens are
  // deliberately not stripped here.
  result = result.replaceAll(RegExp(r'^[\s>\—:|,;.]+\s*'), '').trim();
  result = result.replaceAll(RegExp(r'\s*[\s>\-—:|,;.]+$'), '').trim();
  // Leftover page marker with no number (e.g. template used a custom
  // label the pre-strip above did not recognise): "… VRI p" → "…".
  result = result
      .replaceAll(
        RegExp(r'\s*\b(VRI|PTS|Thai|Myanmar)\s*p\.?\s*$', caseSensitive: false),
        '',
      )
      .trim();
  result = result.replaceAll(RegExp(r'\s*\bp\.?\s*$'), '').trim();

  return result;
}

/// Remove `"<label> p. {placeholder}"` (or any subset of it) from
/// [template] when [pageValue] is empty, so no dangling "VRI p." remains.
String _stripEmptyPageLabel(
  String template,
  String placeholder,
  String? pageValue,
) {
  if (pageValue != null && pageValue.trim().isNotEmpty) return template;
  var result = template;
  // "VRI p. {vri_page}" / "PTS p {pts_page}" / … (case-insensitive)
  result = result.replaceAll(
    RegExp(
      r'\b(VRI|PTS|Thai|Myanmar)\s*p\.?\s*\{' + placeholder + r'\}',
      caseSensitive: false,
    ),
    '',
  );
  // "p. {vri_page}" without a system label
  result = result.replaceAll(
    RegExp(r'\bp\.?\s*\{' + placeholder + r'\}', caseSensitive: false),
    '',
  );
  // Bare "{vri_page}"
  result = result.replaceAll('{$placeholder}', '');
  return result;
}

/// First paragraph in [paragraphs] carrying any page number, falling back
/// to the first paragraph's (possibly empty) map.
///
/// The first paragraph of a section/selection often starts before the first
/// page marker, so citing only `paragraphs.first.pageNumbers` yields a
/// citation with no page ("… VRI p.") even though the section does have
/// pages. Scanning forward fixes most of those.
Map<String, String> firstAvailablePageNumbers(List<ParagraphData> paragraphs) {
  if (paragraphs.isEmpty) return const {};
  final first = paragraphs.first.pageNumbers;
  if (first.values.any((v) => v.trim().isNotEmpty)) return first;
  for (final p in paragraphs) {
    if (p.pageNumbers.values.any((v) => v.trim().isNotEmpty)) {
      return p.pageNumbers;
    }
  }
  return first;
}

/// What a title and its sentence can differ in: markup, notes in brackets,
/// page marks ("O0.1") and numbering.
final _titleNoise = RegExp(
  r'<[^>]*>|\[[^\]]*\]|\([^)]*\)|[OMPTV]\d+\.\d+|[\d.,\-–\s]',
);

/// Whether the sentence [pali] is only the heading [title].
bool isTitleLine(String pali, String title) {
  final words = pali.replaceAll(_titleNoise, '');
  return words.isNotEmpty && words == title.replaceAll(_titleNoise, '');
}

/// Page placeholder of a citation template, with its label if it has one
/// ("PTS p.{pts_page}").
final _pageReference = RegExp(
  r'(?:\b(?:VRI|PTS|Thai|Myanmar)(\s*p\.?\s*|\s+))?\{(vri|pts|thai|myanmar)_page\}',
  caseSensitive: false,
);

/// The page system [template] cites, or null when it names none or several.
String? templatePageSystem(String template) {
  final found = _pageReference.allMatches(template).toList();
  if (found.length != 1) return null;
  final name = found.single[2]!;
  // The label can have any case, but Copy fills in lower-case fields only.
  if (!found.single[0]!.contains('{${name}_page}') ||
      name != name.toLowerCase()) {
    return null;
  }
  return name == 'myanmar' ? 'my' : name;
}

/// [template] citing [system] ('vri', 'pts', 'thai', 'my') in place of the one
/// it cites now. A template with no page or several pages is left as it is.
String templateWithPageSystem(String template, String system) {
  if (templatePageSystem(template) == null) return template;
  final name = system == 'my' ? 'myanmar' : system;
  return template.replaceFirstMapped(_pageReference, (m) {
    final label = m[1] == null ? '' : '${pageSystemLabel(system)}${m[1]}';
    return '$label{${name}_page}';
  });
}

/// Returns a human-readable label for a page numbering system code.
String pageSystemLabel(String code) {
  switch (code) {
    case 'vri':
      return 'VRI';
    case 'pts':
      return 'PTS';
    case 'thai':
      return 'Thai';
    case 'my':
    case 'myanmar':
      return 'Myanmar';
    default:
      return 'VRI';
  }
}
