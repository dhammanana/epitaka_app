/// English UI strings — the **source of truth** for the app's language keys.
///
/// Every key is the English text itself. To add a new language:
///   1. Copy this file to `xx.dart` (e.g. `fr.dart`).
///   2. Translate every *value* (keep the keys identical).
///   3. Register it in `app_strings.dart` (`all` + `supportedCodes`).
/// Done — the new language automatically appears in Settings.
const Map<String, String> en = {
  // ── Common ──────────────────────────────────────────────────────────
  'Save': 'Save',
  'Saving…': 'Saving…',
  'Cancel': 'Cancel',
  'Delete': 'Delete',
  'Download': 'Download',
  'Retry': 'Retry',
  'About this section': 'About this section',
  'OK': 'OK',
  'Yes': 'Yes',
  'No': 'No',
  'Error': 'Error',
  'Confirm': 'Confirm',
  'Open': 'Open',
  'Close': 'Close',
  'Done': 'Done',
  'Add': 'Add',
  'Update': 'Update',
  'Search': 'Search',
  'Clear': 'Clear',
  'Remove': 'Remove',
  'None': 'None',
  'Back': 'Back',
  'Unknown': 'Unknown',
  'Untitled': 'Untitled',
  'Apply': 'Apply',
  'Check': 'Check',
  'Rebuild': 'Rebuild',
  "What's New": "What's New",
  'Required': 'Required',
  'Installed': 'Installed',
  'Not installed': 'Not installed',
  'Coming soon': 'Coming soon',
  'Building…': 'Building…',
  'Not built': 'Not built',
  'Ready': 'Ready',
  'sentences': 'sentences',
  'results': 'results',
  'Loading…': 'Loading…',
  'Manage translation databases: download, update, and delete.':
      'Manage translation databases: download, update, and delete.',
  'Pāli': 'Pāli',
  'Pāli script': 'Pāli script',
  'Script used to write Pāli for the TTS voice. Each script needs its language voice installed. Hindi is the default — it reads Pāli best.':
      'Script used to write Pāli for the TTS voice. Each script needs its language voice installed. Hindi is the default — it reads Pāli best.',
  'Auto': 'Auto',
  'Sinhala': 'Sinhala',
  'Devanagari (Hindi)': 'Devanagari (Hindi)',
  'Roman (English)': 'Roman (English)',
  'Best available voice — Devanagari, Sinhala or Roman':
      'Best available voice — Devanagari, Sinhala or Roman',
  'Needs a Sinhala voice installed (si-LK)':
      'Needs a Sinhala voice installed (si-LK)',
  'Needs a Hindi voice installed (hi-IN)':
      'Needs a Hindi voice installed (hi-IN)',
  'Needs a Thai voice installed (th-TH)':
      'Needs a Thai voice installed (th-TH)',
  'Needs a Myanmar voice installed (my-MM)':
      'Needs a Myanmar voice installed (my-MM)',
  'Reads with an English voice — works on every device':
      'Reads with an English voice — works on every device',
  'Install voice': 'Install voice',
  'Open your device Text-to-speech settings to install voices (Sinhala/Hindi for Pāli)':
      'Open your device Text-to-speech settings to install voices (Sinhala/Hindi for Pāli)',
  'This voice is not installed on your device. Tap "Install voice" to add it.':
      'This voice is not installed on your device. Tap "Install voice" to add it.',
  'Drag to reorder enabled translations. The first one is shown when multiple are enabled.':
      'Drag to reorder enabled translations. The first one is shown when multiple are enabled.',
  'Drag to reorder': 'Drag to reorder',
  'No translations downloaded yet. Download a translation above to reorder it.':
      'No translations downloaded yet. Download a translation above to reorder it.',
  'No translations found or available for download.':
      'No translations found or available for download.',
  'Checking for updates…': 'Checking for updates…',
  'Check for translation updates from GitHub.':
      'Check for translation updates from GitHub.',
  'This will remove the database file from your device.':
      'This will remove the database file from your device.',
  'Deleted ': 'Deleted ',
  'Version Info': 'Version Info',
  'Filename': 'Filename',
  'Type': 'Type',
  'Suffix': 'Suffix',
  'Default': 'Default',
  'Size': 'Size',
  'Updated': 'Updated',
  'Installed on': 'Installed on',
  'Status': 'Status',
  'Nissaya translations show word-by-word Pāli breakdown with meanings, displayed as pali: meaning | pali: meaning.':
      'Nissaya translations show word-by-word Pāli breakdown with meanings, displayed as pali: meaning | pali: meaning.',
  'Customize the citation format. Use the variables shown below.':
      'Customize the citation format. Use the variables shown below.',
  'Quick formats': 'Quick formats',
  'Long': 'Long',
  'VRI Short': 'VRI Short',
  'PTS Short': 'PTS Short',
  'Myanmar Short': 'Myanmar Short',
  'Thai Short': 'Thai Short',
  'Available variables: {book_id}, {book_name}, {heading}, {para_id}, {vri_page}, {pts_page}, {thai_page}, {myanmar_page}':
      'Available variables: {book_id}, {book_name}, {heading}, {para_id}, {vri_page}, {pts_page}, {thai_page}, {myanmar_page}',
  'Error: ': 'Error: ',
  'Could not load preview: ': 'Could not load preview: ',
  'Bookmark saved: ': 'Bookmark saved: ',
  'Failed to save bookmark: ': 'Failed to save bookmark: ',

  // ── Annotations (highlights, notes, bookmarks, sync) ──────────────────
  'Annotations': 'Annotations',
  'No annotations yet.\nSelect text and tap Highlight or Note in the toolbar.':
      'No annotations yet.\nSelect text and tap Highlight or Note in the toolbar.',
  'Open a book to see your annotations.':
      'Open a book to see your annotations.',
  'Error loading annotations:': 'Error loading annotations:',
  'Highlight': 'Highlight',
  'Highlight the selected text': 'Highlight the selected text',
  'Note': 'Note',
  'Attach a markdown note to the selection':
      'Attach a markdown note to the selection',
  'Highlight added': 'Highlight added',
  'Could not anchor the selection — try again.':
      'Could not anchor the selection — try again.',
  'Add Note': 'Add Note',
  'Edit': 'Edit',
  'Write a note… supports **markdown**': 'Write a note… supports **markdown**',
  'Change color': 'Change color',
  'Markdown supported': 'Markdown supported',
  'Delete annotation?': 'Delete annotation?',
  'This removes the highlight or note.': 'This removes the highlight or note.',
  'This removes the bookmark.': 'This removes the bookmark.',
  'Edit note': 'Edit note',
  'Color updated': 'Color updated',
  'More actions': 'More actions',

  // ── Annotations screen (all books) ──────────────────────────────────
  'All': 'All',
  'Highlights': 'Highlights',
  'Notes': 'Notes',
  'Highlights, notes & bookmarks': 'Highlights, notes & bookmarks',
  'No highlights yet.': 'No highlights yet.',
  'No notes yet.': 'No notes yet.',
  'Search annotations…': 'Search annotations…',
  'Try a different search term.': 'Try a different search term.',
  'Clear search': 'Clear search',
  'Filter by book': 'Filter by book',
  'All books': 'All books',
  'No annotations in the selected books.':
      'No annotations in the selected books.',
  'More colors': 'More colors',
  'Collapse': 'Collapse',

  // ── Script Converter screen ──────────────────────────────────────────
  'Script Converter': 'Script Converter',
  'Pāli Script Converter': 'Pāli Script Converter',
  'Convert Pāli text between any scripts — the same converter the reader uses.':
      'Convert Pāli text between any scripts — the same converter the reader uses.',
  'From': 'From',
  'To': 'To',
  'Use result as input': 'Use result as input',
  'Type or paste Pāli text…': 'Type or paste Pāli text…',
  'characters': 'characters',
  'Your converted text will appear here.':
      'Your converted text will appear here.',

  // ── Account / Cloud Sync ──────────────────────────────────────────────
  'Sign in': 'Sign in',
  'Sign out': 'Sign out',
  'Sign in to sync': 'Sign in to sync',
  'Sign in failed. Please try again.': 'Sign in failed. Please try again.',
  'Sync active — highlights, notes & bookmarks are backed up':
      'Sync active — highlights, notes & bookmarks are backed up',
  'Sync off — annotations are stored on this device only':
      'Sync off — annotations are stored on this device only',

  // ── Settings ────────────────────────────────────────────────────────
  'Settings': 'Settings',
  'General': 'General',
  'Language': 'Language',
  'Appearance': 'Appearance',
  'Theme & accent': 'Theme & accent',
  'Data & Content': 'Data & Content',
  'Translations & Downloads': 'Translations & Downloads',
  'Reading Preferences': 'Reading Preferences',
  'Reading Options': 'Reading Options',
  'Layout, numbering & scroll': 'Layout, numbering & scroll',
  'Text-to-Speech': 'Text-to-Speech',
  'Voice & speed': 'Voice & speed',
  'TTS Replacements': 'TTS Replacements',
  'Regex text replacements': 'Regex text replacements',
  'Script': 'Script',
  'Show variant readings': 'Show variant readings',
  'Show variant readings from other textual versions':
      'Show variant readings from other textual versions',
  'Library Browser': 'Library Browser',
  'Default expand level': 'Default expand level',
  'Collapsed': 'Collapsed',
  'Category': 'Category',
  'Expand': 'Expand',
  'Theme': 'Theme',
  'Dhammatā': 'Dhammatā',
  'Tālapatta': 'Tālapatta',
  'Paññā-āloka': 'Paññā-āloka',
  'Vimutti-rasa': 'Vimutti-rasa',
  'Samādhi': 'Samādhi',
  'Passaddhi': 'Passaddhi',
  'Arañña': 'Arañña',
  'Natural Law / Adaptability': 'Natural Law / Adaptability',
  'Preserved Sacred Texts': 'Preserved Sacred Texts',
  'Illuminating Wisdom': 'Illuminating Wisdom',
  'Oceanic Taste of Freedom': 'Oceanic Taste of Freedom',
  'Meditative Stillness': 'Meditative Stillness',
  'Profound Tranquility': 'Profound Tranquility',
  'Forest Seclusion': 'Forest Seclusion',
  'Expand results by default': 'Expand results by default',
  'Rebuild search index': 'Rebuild search index',
  'Re-indexes Pāli texts & translations':
      'Re-indexes Pāli texts & translations',
  'Dictionaries': 'Dictionaries',
  'Dictionary Downloads': 'Dictionary Downloads',
  'Download dictionaries for your languages. A matching dictionary is downloaded automatically with a translation. Downloaded dictionaries appear in the Dictionaries list below.':
      'Download dictionaries for your languages. A matching dictionary is downloaded automatically with a translation. Downloaded dictionaries appear in the Dictionaries list below.',
  'No dictionaries available for download.':
      'No dictionaries available for download.',
  'Import': 'Import',
  'Dictionary Settings': 'Dictionary Settings',
  'Enable, disable & reorder': 'Enable, disable & reorder',
  'Account': 'Account',
  'Profile': 'Profile',
  'System': 'System',
  'Usage statistics': 'Usage statistics',
  'Anonymous, helps improve the app': 'Anonymous, helps improve the app',
  'Crash reports': 'Crash reports',
  'Sends error reports to fix bugs faster':
      'Sends error reports to fix bugs faster',
  'About ePitaka': 'About ePitaka',
  'Help': 'Help',
  'Keyboard Shortcuts': 'Keyboard Shortcuts',
  'Search within the book': 'Search within the book',
  'Search books…': 'Search books…',
  'Open global search': 'Open global search',
  'Close the focus tab': 'Close the focus tab',
  'Close all tabs': 'Close all tabs',
  'Open dictionary': 'Open dictionary',
  'Open library': 'Open library',
  'Open settings': 'Open settings',
  'Increase font size': 'Increase font size',
  'Decrease font size': 'Decrease font size',
  'English': 'English',
  'Vietnamese': 'Vietnamese',
  'AI Q&A': 'AI Q&A',
  'AI Q&A Settings': 'AI Q&A Settings',
  'API key, models, etc.': 'API key, models, etc.',
  'No download URL available for AI search assets':
      'No download URL available for AI search assets',

  // ── Appearance ──────────────────────────────────────────────────────
  'Accent Color': 'Accent Color',
  'Accent Pair Preview': 'Accent Pair Preview',
  'Light mode': 'Light mode',
  'Dark mode': 'Dark mode',
  'Button': 'Button',
  'Text Alignment': 'Text Alignment',
  'Text alignment for reading content': 'Text alignment for reading content',
  'Left': 'Left',
  'Center': 'Center',
  'Right': 'Right',
  'Justify': 'Justify',
  'Line Spacing': 'Line Spacing',
  'Paragraph Spacing': 'Paragraph Spacing',
  'Additional spacing in pixels': 'Additional spacing in pixels',

  // ── Reading Options ─────────────────────────────────────────────────
  'Page Numbering': 'Page Numbering',
  'Layout': 'Layout',
  'Left padding': 'Left padding',
  'Right padding': 'Right padding',
  'Side-by-Side View': 'Side-by-Side View',
  'Show Pāli and translation side by side':
      'Show Pāli and translation side by side',
  'Copy / Clipboard': 'Copy / Clipboard',
  'Quote Format': 'Quote Format',
  'Default Copy Scope': 'Default Copy Scope',
  'Add link to copied text': 'Add link to copied text',
  'A link that opens this passage in ePitaka':
      'A link that opens this passage in ePitaka',
  'Auto-Scroll Speed': 'Auto-Scroll Speed',
  'Display': 'Display',
  'Keep Screen On': 'Keep Screen On',
  'Prevent screen from dimming while reading':
      'Prevent screen from dimming while reading',
  'Show Inline Commentaries': 'Show Inline Commentaries',
  'Show links to inlined commentaries & connected books':
      'Show links to inlined commentaries & connected books',
  'Show section headings': 'Show section headings',
  'Titles and numbers like “5. Vijjasuttaṁ”':
      'Titles and numbers like “5. Vijjasuttaṁ”',
  'Show page numbers': 'Show page numbers',
  'Page-break markers like “105” in the text':
      'Page-break markers like “105” in the text',
  'Auto hide toolbar': 'Auto hide toolbar',
  'Book ID': 'Book ID',
  'Book Name': 'Book Name',
  'Full Citation': 'Full Citation',
  'Pāli Only': 'Pāli Only',
  'Translation Only': 'Translation Only',
  'Both': 'Both',
  'Slow': 'Slow',
  'Fast': 'Fast',
  'Template': 'Template',
  'Page System': 'Page System',
  'Not used: the template does not name one page':
      'Not used: the template does not name one page',
  'No translation': 'No translation',
  'Hide all translations': 'Hide all translations',
  'Line by line': 'Line by line',
  'Pāli above translation': 'Pāli above translation',
  'Side by side': 'Side by side',
  'Pāli beside translation': 'Pāli beside translation',
  'Only translation': 'Only translation',
  'Show only the translation': 'Show only the translation',
  'Translations': 'Translations',
  'Tap to translate': 'Tap to translate',
  'Any': 'Any',

  // ── Gavesana (AI search) ────────────────────────────────────────────
  'Gavesanā (AI Search)': 'Gavesanā (AI Search)',

  'Open Gavesanā': 'Open Gavesanā',
  'found': 'found',
  'Section headings': 'Section headings',
  'Describe what you\u2019re looking for — the AI will search the Tipitaka for relevant passages.':
      'Describe what you\u2019re looking for — the AI will search the Tipitaka for relevant passages.',
  'Search with AI': 'Search with AI',
  'AI is searching the Tipitaka…': 'AI is searching the Tipitaka…',
  'AI search steps': 'AI search steps',
  'AI searched for': 'AI searched for',
  'AI-found passages': 'AI-found passages',
  'The AI could not find any relevant passages. Try a different description.':
      'The AI could not find any relevant passages. Try a different description.',
  'Configure AI in Settings': 'Configure AI in Settings',
  'Gavesanā AI search needs an API key. Configure it in Settings → AI Q&A.':
      'Gavesanā AI search needs an API key. Configure it in Settings → AI Q&A.',

  // ── Translation Builder ────────────────────────────────────────────
  'Translation Builder': 'Translation Builder',
  'Translate books on-device with AI': 'Translate books on-device with AI',
  'Start Translation': 'Start Translation',
  'Share DB': 'Share DB',
  'AI Configuration': 'AI Configuration',
  'Target Language': 'Target Language',
  'Books to Translate': 'Books to Translate',
  'System Prompt': 'System Prompt',
  'API Keys': 'API Keys',
  'Manage API Keys': 'Manage API Keys',
  'Model': 'Model',
  'Books': 'Books',
  'Custom prompt': 'Custom prompt',
  'Primary': 'Primary',

  // ── Translation Settings ────────────────────────────────────────────
  'Display Mode': 'Display Mode',
  'Pāli Text': 'Pāli Text',
  'Translation Text': 'Translation Text',
  'Translation Databases': 'Translation Databases',
  'Check for Updates': 'Check for Updates',
  'All translations are up to date.': 'All translations are up to date.',
  'Active Version': 'Active Version',
  'Select this version': 'Select this version',
  'Nissaya (word-by-word)': 'Nissaya (word-by-word)',
  'Standard translation': 'Standard translation',
  'Install first': 'Install first',
  'Font Family': 'Font Family',
  'Font Size': 'Font Size',
  'Style': 'Style',
  'Color': 'Color',
  'Use for Reading': 'Use for Reading',
  'Active': 'Active',
  'Nissaya': 'Nissaya',
  'Enabled': 'Enabled',
  'Disabled': 'Disabled',
  'Delete Translation?': 'Delete Translation?',
  'Delete Translation': 'Delete Translation',
  'Delete translation': 'Delete translation',
  'Translation Order': 'Translation Order',
  'Pick Color': 'Pick Color',
  'Hide Translation': 'Hide Translation',
  'Show only Pāli text, joined as paragraphs':
      'Show only Pāli text, joined as paragraphs',
  'Line by Line': 'Line by Line',
  'Show Pāli followed by its translation':
      'Show Pāli followed by its translation',
  'Side by Side': 'Side by Side',
  'Show Pāli and translation in two columns':
      'Show Pāli and translation in two columns',
  'Update check complete.': 'Update check complete.',

  // ── TTS Settings ────────────────────────────────────────────────────
  'Speed': 'Speed',
  'Trans. speed': 'Trans. speed',
  'Pitch': 'Pitch',
  'Speaking Rate': 'Speaking Rate',
  'Low': 'Low',
  'High': 'High',
  'Preview': 'Preview',
  'Test Speech': 'Test Speech',
  'Hear a sample of the current voice & settings':
      'Hear a sample of the current voice & settings',
  'Playing…': 'Playing…',
  'Tap pause or stop to control playback':
      'Tap pause or stop to control playback',
  'Paused': 'Paused',
  'Tap resume to continue': 'Tap resume to continue',
  'Preparing audio…': 'Preparing audio…',
  'System Default': 'System Default',
  'Config': 'Config',
  'Speak': 'Speak',
  'Only first translation': 'Only first translation',
  'Reads the translation aloud': 'Reads the translation aloud',
  'Reads the Pāli aloud, written in Devanagari (Hindi) for the best pronunciation':
      'Reads the Pāli aloud, written in Devanagari (Hindi) for the best pronunciation',
  'Translation + Pāli': 'Translation + Pāli',
  'Reads the Pāli first, then its translation':
      'Reads the Pāli first, then its translation',

  // ── Voice engine (TTS backend) ───────────────────────────────────────
  'Voice engine': 'Voice engine',
  'Device voice': 'Device voice',
  "Your device's installed Text-to-Speech engine. Works offline in every language that has a voice installed.":
      "Your device's installed Text-to-Speech engine. Works offline in every language that has a voice installed.",
  'Google GenAI voice': 'Google GenAI voice',
  'Natural on-device voice from Google ML Kit. Android only, and only on supported Pixel/Galaxy devices and languages — otherwise the device voice is used automatically.':
      'Natural on-device voice from Google ML Kit. Android only, and only on supported Pixel/Galaxy devices and languages — otherwise the device voice is used automatically.',
  'Google Translate voice': 'Google Translate voice',
  'Online voice from Google Translate. Works for Sinhala, Myanmar and other languages without an installed voice, but needs internet.':
      'Online voice from Google Translate. Works for Sinhala, Myanmar and other languages without an installed voice, but needs internet.',
  'Not supported on this device': 'Not supported on this device',
  'The GenAI voice does not speak this language — the device voice will be used.':
      'The GenAI voice does not speak this language — the device voice will be used.',
  'This phone model does not support the GenAI voice — the device voice will be used.':
      'This phone model does not support the GenAI voice — the device voice will be used.',
  'Could not check the GenAI voice on this phone.':
      'Could not check the GenAI voice on this phone.',
  'The voice is not downloaded yet — tap to download it (about 100 MB).':
      'The voice is not downloaded yet — tap to download it (about 100 MB).',
  'Downloading the GenAI voice… the device voice is used until it is ready.':
      'Downloading the GenAI voice… the device voice is used until it is ready.',
  'Google Translate voice needs an internet connection.':
      'Google Translate voice needs an internet connection.',
  'Word highlighting is not available with this engine.':
      'Word highlighting is not available with this engine.',
  'Translation note': 'Translation note',
  'Translation remark': 'Translation remark',
  'Edit translation info': 'Edit translation info',
  'Paragraph': 'Paragraph',
  'Line': 'Line',
  'Conflict': 'Conflict',
  'Add remark': 'Add remark',
  'ttsNextParagraph': 'Next paragraph',
  'ttsCollapse': 'Collapse',
  'Pāli speed': 'Pāli speed',
  'Pāli voice': 'Pāli voice',
  'Translation voice': 'Translation voice',
  'Hindi voice not installed': 'Hindi voice not installed',
  'voice not installed': 'voice not installed',
  'Enter any speed up to': 'Enter any speed up to',
  'Hindi voice missing desc':
      'A Hindi (Devanagari) voice is needed to read Pāli aloud. '
      'Install one in your device Text-to-Speech settings.',
  'Install Hindi voice': 'Install Hindi voice',

  // ── TTS Replacements ────────────────────────────────────────────────
  'Replace text patterns before TTS reads them aloud.':
      'Replace text patterns before TTS reads them aloud.',
  'Add Replacement': 'Add Replacement',
  'No replacement rules yet.\nTap "Add Replacement" to create one.':
      'No replacement rules yet.\nTap "Add Replacement" to create one.',
  'Delete Replacement Rule?': 'Delete Replacement Rule?',
  'Use Regex': 'Use Regex',
  'Find:': 'Find:',
  'Replace with:': 'Replace with:',
  'Regex uses Dart RegExp syntax.': 'Regex uses Dart RegExp syntax.',
  'Edit Replacement': 'Edit Replacement',
  'Are you sure you want to delete this rule?':
      'Are you sure you want to delete this rule?',

  // ── Reading Colors ──────────────────────────────────────────────────
  'Reading Colors': 'Reading Colors',
  'Pāli Text Color': 'Pāli Text Color',
  'Translation Text Color': 'Translation Text Color',
  'Dark mode (auto)': 'Dark mode (auto)',
  'Dark Mode Preview': 'Dark Mode Preview',
  'Light Mode Preview': 'Light Mode Preview',
  'Pick a color': 'Pick a color',

  // ── Typography ──────────────────────────────────────────────────────
  'Typography & Font Size': 'Typography & Font Size',
  'No translation databases found.': 'No translation databases found.',
  'Download translations in Settings → Translations & Downloads.':
      'Download translations in Settings → Translations & Downloads.',
  'Could not load translations:': 'Could not load translations:',

  // ── Dictionary Settings ─────────────────────────────────────────────
  'Enable, disable, and reorder dictionaries.\n'
          'Dictionaries appear in this order in the dictionary panel.':
      'Enable, disable, and reorder dictionaries.\n'
      'Dictionaries appear in this order in the dictionary panel.',
  'Enabled Dictionaries': 'Enabled Dictionaries',
  'Disabled Dictionaries': 'Disabled Dictionaries',
  'No dictionaries enabled. Tap a dictionary below to enable it.':
      'No dictionaries enabled. Tap a dictionary below to enable it.',
  'Error loading dictionaries:': 'Error loading dictionaries:',

  // ── Dictionary Sheet ────────────────────────────────────────────────
  'Dictionary': 'Dictionary',
  'Search Pāḷi…': 'Search Pāḷi…',
  'Search for a Pāḷi word to see\ndefinitions across multiple dictionaries':
      'Search for a Pāḷi word to see\ndefinitions across multiple dictionaries',
  'Show full details': 'Show full details',
  'Search results for': 'Search results for',
  'No direct matches found for': 'No direct matches found for',

  // ── Library ─────────────────────────────────────────────────────────
  'Browse': 'Browse',
  'Reading': 'Reading',
  'Bookmarks': 'Bookmarks',
  'Open Tabs': 'Open Tabs',
  'books': 'books',
  'No books open yet.\nBrowse and open a book to start reading.':
      'No books open yet.\nBrowse and open a book to start reading.',
  'No books open yet.': 'No books open yet.',
  'History': 'History',
  'Reading History': 'Reading History',
  'No bookmarks yet.\nSave your reading position from the reader.':
      'No bookmarks yet.\nSave your reading position from the reader.',
  'No bookmarks yet.': 'No bookmarks yet.',
  'No reading history yet.': 'No reading history yet.',
  'Listening': 'Listening',
  'No listening history yet.': 'No listening history yet.',
  'Remove Bookmark?': 'Remove Bookmark?',
  'Remove History Entry?': 'Remove History Entry?',
  'Just now': 'Just now',
  'm ago': 'm ago',
  'h ago': 'h ago',
  'd ago': 'd ago',
  'Error loading bookmarks:': 'Error loading bookmarks:',
  'Error loading history:': 'Error loading history:',
  'No books in this Piṭaka yet.': 'No books in this Piṭaka yet.',
  'Could not load the Tipitaka library.':
      'Could not load the Tipitaka library.',
  'Delete bookmark': 'Delete bookmark',
  'Delete history entry for': 'Delete history entry for',
  'Removed: ': 'Removed: ',
  'Search Index': 'Search Index',

  // ── Search ──────────────────────────────────────────────────────────
  'Search Pāli texts…': 'Search Pāli texts…',
  'Fuzzy': 'Fuzzy',
  'Exact': 'Exact',
  'Word distance': 'Word distance',
  'Any distance': 'Any distance',
  'Within': 'Within',
  'Dist': 'Dist',
  'Search the Pāli Tipiṭaka': 'Search the Pāli Tipiṭaka',
  'Search across both Pāli text and translations.\n'
          'Diacritics are ignored (ā=a, ñ=n, ṭ=t …).':
      'Search across both Pāli text and translations.\n'
      'Diacritics are ignored (ā=a, ñ=n, ṭ=t …).',
  'Building Search Index': 'Building Search Index',
  'complete': 'complete',
  'Starting…': 'Starting…',
  'No results for': 'No results for',
  'Try enabling fuzzy search or using different terms.':
      'Try enabling fuzzy search or using different terms.',
  'Show more': 'Show more',
  'remaining': 'remaining',
  'Search failed:': 'Search failed:',
  'Type a word or phrase to search\nacross all Pāli texts':
      'Type a word or phrase to search\nacross all Pāli texts',
  'Open in Reader': 'Open in Reader',
  'No heading found for this result': 'No heading found for this result',
  'Failed to load preview:': 'Failed to load preview:',
  'Velthuis typing': 'Velthuis typing',
  'Sanskrit': 'Sanskrit',
  'Regular expression': 'Regular expression',
  'More options': 'More options',
  'Show icons': 'Show icons',
  'Invalid pattern:': 'Invalid pattern:',
  'Pattern too slow': 'Pattern too slow',
  'matches, first': 'matches, first',
  'shown': 'shown',

  // ── Reader ──────────────────────────────────────────────────────────
  'Find in book…': 'Find in book…',
  'Close search': 'Close search',
  'Previous match': 'Previous match',
  'Next match': 'Next match',
  'Search entire Tipiṭaka': 'Search entire Tipiṭaka',
  'No content found.': 'No content found.',
  'Error loading text:': 'Error loading text:',
  'Copy with Style': 'Copy with Style',
  'Select All': 'Select All',
  'Copy with Quote': 'Copy with Quote',
  'Follow': 'Follow',
  'TTS Controls': 'TTS Controls',
  'Follow TTS Position': 'Follow TTS Position',
  'Add Bookmark': 'Add Bookmark',
  'Bookmark name': 'Bookmark name',
  'Bookmark saved:': 'Bookmark saved:',
  'Failed to save bookmark:': 'Failed to save bookmark:',
  'Bookmark this line': 'Bookmark this line',
  'Remove bookmark': 'Remove bookmark',
  'Bookmark removed': 'Bookmark removed',
  'Close other tabs': 'Close other tabs',
  'Reopen closed tab': 'Reopen closed tab',
  'Open new book': 'Open new book',
  'Connected Books': 'Connected Books',
  'Jump to Page': 'Jump to Page',
  'Page Numbering System': 'Page Numbering System',
  'Page Number': 'Page Number',
  'e.g. 10 or 1.10': 'e.g. 10 or 1.10',
  'Tip: If pages are numbered like "1.3", you can type just "3" to jump to page 1.3.':
      'Tip: If pages are numbered like "1.3", you can type just "3" to jump to page 1.3.',
  'not found in this book.': 'not found in this book.',
  'No connected books found for this section.':
      'No connected books found for this section.',
  'Error loading connected books.': 'Error loading connected books.',
  'Section': 'Section',
  'Linked from': 'Linked from',
  'No content available.': 'No content available.',
  'Could not load linked content.': 'Could not load linked content.',
  'Linked paragraph not found.': 'Linked paragraph not found.',
  'Open Library': 'Open Library',
  'Close panel': 'Close panel',

  // ── Contents ────────────────────────────────────────────────────────
  'Contents': 'Contents',
  'Search contents…': 'Search contents…',
  'No matching sections': 'No matching sections',
  'No contents available': 'No contents available',

  // ── Outline ─────────────────────────────────────────────────────────
  'Outline': 'Outline',
  'Every section with its study guide': 'Every section with its study guide',
  'Open a book to see its outline': 'Open a book to see its outline',
  'No sections found for this book': 'No sections found for this book',
  'Tap a section to preview it, or read its study guide':
      'Tap a section to preview it, or read its study guide',
  'section': 'section',
  'sections': 'sections',
  'Text': 'Text',
  'Study guide': 'Study guide',
  'Loading study guide…': 'Loading study guide…',
  'No study guide available for this section':
      'No study guide available for this section',

  // ── AI Assistant ────────────────────────────────────────────────────
  'Paññā': 'Paññā',
  'AI Research Assistant': 'AI Research Assistant',
  '💬 Answer': '💬 Answer',
  'Q&A': 'Q&A',
  '📖 Literal Review': '📖 Literal Review',
  'Deep research': 'Deep research',
  'Ask a Question': 'Ask a Question',
  'Literal Review': 'Literal Review',
  'Ask any question about the Tipitaka. The Assistant will search the Pāli Canon and provide a grounded answer with sources.':
      'Ask any question about the Tipitaka. The Assistant will search the Pāli Canon and provide a grounded answer with sources.',
  'Enter a research topic to search the Tipitaka and receive a structured literal review with Pāli quotes and citations.':
      'Enter a research topic to search the Tipitaka and receive a structured literal review with Pāli quotes and citations.',
  'API key required': 'API key required',
  'Configure API Key': 'Configure API Key',
  'Start a conversation': 'Start a conversation',
  'Enter a research topic…': 'Enter a research topic…',
  'Ask a question about the Tipitaka…': 'Ask a question about the Tipitaka…',
  'AI Settings': 'AI Settings',
  'Sources': 'Sources',
  'cited': 'cited',
  'Failed to load text': 'Failed to load text',
  'Line-by-line': 'Line-by-line',
  'Start asking': 'Start asking',
  'Build': 'Build',
  'Delete conversation?': 'Delete conversation?',
  'Copied!': 'Copied!',
  'Copy message': 'Copy message',
  'Thinking...': 'Thinking...',
  'Researching...': 'Researching...',
  'Generating answer...': 'Generating answer...',
  'Passage not found in the database': 'Passage not found in the database',

  // ── AI Settings Sheet ───────────────────────────────────────────────
  'AI Assistant Settings': 'AI Assistant Settings',
  'API key is configured': 'API key is configured',
  'API key required — enter your Gemini key below':
      'API key required — enter your Gemini key below',
  'Gemini API Key': 'Gemini API Key',
  'AIza...': 'AIza...',
  'Get your free Gemini API key at makersuite.google.com':
      'Get your free Gemini API key at makersuite.google.com',
  'Render Model (for generating answers)':
      'Render Model (for generating answers)',
  'Used for the main answer generation. Needs strong reasoning.':
      'Used for the main answer generation. Needs strong reasoning.',
  'Lite Model (for filtering & search)': 'Lite Model (for filtering & search)',
  'Fast model for re-ranking results and query expansion.':
      'Fast model for re-ranking results and query expansion.',
  'Save Settings': 'Save Settings',
  'AI settings saved': 'AI settings saved',
  'AI Q&A settings saved': 'AI Q&A settings saved',
  'Failed to save: ': 'Failed to save: ',
  'Could not open the link': 'Could not open the link',
  'Could not open: ': 'Could not open: ',
  'AI Provider': 'AI Provider',
  'API Key': 'API Key',
  'Base URL': 'Base URL',
  'Check key & load models': 'Check key & load models',
  'Checking key & loading models...': 'Checking key & loading models...',
  'Tool Model (for search & function calling)':
      'Tool Model (for search & function calling)',
  'Answer Model (for final answer generation)':
      'Answer Model (for final answer generation)',
  'Max chars per tool result': 'Max chars per tool result',
  '0 = no truncation': '0 = no truncation',
  'Answer max output tokens': 'Answer max output tokens',
  'Max queries per chat': 'Max queries per chat',
  'Custom System Prompt (optional)': 'Custom System Prompt (optional)',
  'Suggestion Index': 'Suggestion Index',
  'Rebuild Suggestion Index': 'Rebuild Suggestion Index',
  'Get a free Gemini API key': 'Get a free Gemini API key',
  'Gemini is free for everyone — just 4 easy steps:':
      'Gemini is free for everyone — just 4 easy steps:',
  'Tap "Get free Gemini API key" below.':
      'Tap "Get free Gemini API key" below.',
  'Sign in with your Google account (free, no credit card).':
      'Sign in with your Google account (free, no credit card).',
  'Tap "Create API key" and copy it (it starts with AIza).':
      'Tap "Create API key" and copy it (it starts with AIza).',
  'Paste it in the API Key field above — it is checked automatically.':
      'Paste it in the API Key field above — it is checked automatically.',
  'No credit card needed. The free tier includes generous daily limits for Gemini Flash models.':
      'No credit card needed. The free tier includes generous daily limits for Gemini Flash models.',
  'Get a free OpenRouter API key': 'Get a free OpenRouter API key',
  'OpenRouter is free to join — just 4 easy steps:':
      'OpenRouter is free to join — just 4 easy steps:',
  'Tap "Get free OpenRouter API key" below.':
      'Tap "Get free OpenRouter API key" below.',
  'Sign in with Google or GitHub (free, no credit card).':
      'Sign in with Google or GitHub (free, no credit card).',
  'Tap "Create API key" and copy it (it starts with sk-or-).':
      'Tap "Create API key" and copy it (it starts with sk-or-).',
  'No credit card needed. Free models (marked :free) are selected automatically.':
      'No credit card needed. Free models (marked :free) are selected automatically.',
  'API key required — get your free OpenRouter key below':
      'API key required — get your free OpenRouter key below',
  'API key rejected — see the error below':
      'API key rejected — see the error below',
  'Key entered — press Enter or "Check key" to verify':
      'Key entered — press Enter or "Check key" to verify',
  'Checking API key...': 'Checking API key...',
  'API key valid': 'API key valid',
  'API key required — enter your key below':
      'API key required — enter your key below',
  'API key required — get your free Gemini key below':
      'API key required — get your free Gemini key below',
  'models available': 'models available',
  'Examples: https://openrouter.ai/api/v1, https://api.deepseek.com/v1':
      'Examples: https://openrouter.ai/api/v1, https://api.deepseek.com/v1',
  'Fast/cheap model for tool orchestration (e.g. gemini-flash-lite-latest)':
      'Fast/cheap model for tool orchestration (e.g. gemini-flash-lite-latest)',
  'Capable model for final answers (e.g. gemini-2.0-flash, gemini-2.5-flash)':
      'Capable model for final answers (e.g. gemini-2.0-flash, '
      'gemini-2.5-flash)',
  'Max characters per tool result sent to the model. Set to 0 for no truncation (full content). Large values may increase API usage.':
      'Max characters per tool result sent to the model. Set to 0 for no '
      'truncation (full content). Large values may increase API usage.',
  'Max output tokens for the answer model. Higher values allow longer answers. (Default: 64000)':
      'Max output tokens for the answer model. Higher values allow longer '
      'answers. (Default: 64000)',
  'Max user queries (messages) allowed per chat thread before starting a new one. (Default: 8, min: 1)':
      'Max user queries (messages) allowed per chat thread before starting a '
      'new one. (Default: 8, min: 1)',
  'Leave empty to use the default system prompt.\n\nCustomize how the AI behaves, what tools to use,\nand how to format answers.':
      'Leave empty to use the default system prompt.\n\n'
      'Customize how the AI behaves, what tools to use,\n'
      'and how to format answers.',
  'Reset the @ mention suggestion index to pick up any new or updated books/headings.':
      'Reset the @ mention suggestion index to pick up any new or updated '
      'books/headings.',
  'Attached headings': 'Attached headings',
  'Clear all': 'Clear all',

  // ── Gavesana Screen ─────────────────────────────────────────────────
  'Ask about the Tipitaka…': 'Ask about the Tipitaka…',

  'Search semantically across the Tipitaka':
      'Search semantically across the Tipitaka',
  "Gavesana uses AI to find passages related to your\nquery, even if they don't share exact words.":
      "Gavesana uses AI to find passages related to your\nquery, even if they don't share exact words.",

  'Semantic search': 'Semantic search',
  'Investigation & exploration': 'Investigation & exploration',
  'Tipiṭaka': 'Tipiṭaka',
  'Feedback': 'Feedback',
  'Pāli Tipiṭaka Reader': 'Pāli Tipiṭaka Reader',
  'Vīmaṃsā': 'Vīmaṃsā',

  // ── Gavesana FTS Build Dialog ───────────────────────────────────────

  // ── Indexing ────────────────────────────────────────────────────────
  'Available Translations': 'Available Translations',
  'No translations available.\nPlease download a translation first.':
      'No translations available.\nPlease download a translation first.',
  'Build Index': 'Build Index',
  'Select a Translation': 'Select a Translation',
  'Build Failed': 'Build Failed',
  'Index Built!': 'Index Built!',
  'Index Built': 'Index Built',
  'Preparing…': 'Preparing…',
  'Installing…': 'Installing…',
  'Ready to index': 'Ready to index',
  'Download cancelled': 'Download cancelled',
  'Download failed': 'Download failed',
  'Checking search index…': 'Checking search index…',
  'Welcome to ePitaka': 'Welcome to ePitaka',
  'To enable full-text search, we need to build a search index for the Pāli texts and translations.':
      'To enable full-text search, we need to build a search index for the Pāli texts and translations.',
  'The indexing only needs to happen once.\nYou can rebuild later from Settings.':
      'The indexing only needs to happen once.\nYou can rebuild later from Settings.',
  'No translations available for download.':
      'No translations available for download.',
  'Download a translation to get started:':
      'Download a translation to get started:',
  'Choose a translation to index:': 'Choose a translation to index:',
  'Build Index (Pāli)': 'Build Index (Pāli)',
  'Something went wrong': 'Something went wrong',
  'Unknown error': 'Unknown error',
  'Download the required databases to get started.':
      'Download the required databases to get started.',
  'You can add more translations later.':
      'You can add more translations later.',
  'Required Databases': 'Required Databases',
  'These are needed for the app to function.':
      'These are needed for the app to function.',
  'Required Translations': 'Required Translations',
  'An English translation is needed for AI search features.':
      'An English translation is needed for AI search features.',
  'Optional Translations': 'Optional Translations',
  'Text Colors': 'Text Colors',
  'Pick Pāli Text Color': 'Pick Pāli Text Color',
  'Pick Translation Text Color': 'Pick Translation Text Color',
  'Download required items first': 'Download required items first',
  'Loading available translations…': 'Loading available translations…',
  'Building Heading Index…': 'Building Heading Index…',
  'This will delete and rebuild the full-text search index from scratch. '
          'It may take a few seconds on slower devices. '
          'You can continue using the app while indexing runs in the background.':
      'This will delete and rebuild the full-text search index from scratch. '
      'It may take a few seconds on slower devices. '
      'You can continue using the app while indexing runs in the background.',
  'This will clear the current search index and rebuild it from '
          'scratch. Previously indexed data will be lost until the rebuild '
          'completes.':
      'This will clear the current search index and rebuild it from '
      'scratch. Previously indexed data will be lost until the rebuild '
      'completes.',

  // ── Index Build Dialog ──────────────────────────────────────────────
  'Build Search Index': 'Build Search Index',
  'Choose a translation to include in the search index.':
      'Choose a translation to include in the search index.',
  'Rebuild Search Index?': 'Rebuild Search Index?',
  'Resetting & Rebuilding': 'Resetting & Rebuilding',
  'Rebuilding Index': 'Rebuilding Index',
  'Reset & Rebuild': 'Reset & Rebuild',
  'Reset & Rebuild?': 'Reset & Rebuild?',
  'Clear bookmarks, history & rebuild search index':
      'Clear bookmarks, history & rebuild search index',
  'This will permanently delete all bookmarks and reading history, then rebuild the search index from scratch.':
      'This will permanently delete all bookmarks and reading history, then rebuild the search index from scratch.',
  'Database location:': 'Database location:',
  'Tip: Export your bookmarks and reading history as a JSON file before resetting. Online backup will be supported in a future update.':
      'Tip: Export your bookmarks and reading history as a JSON file before resetting. Online backup will be supported in a future update.',
  'Export Backups': 'Export Backups',
  'Reset Now': 'Reset Now',
  'Backup saved to: ': 'Backup saved to: ',
  'Failed to export data: ': 'Failed to export data: ',
  'Database folder': 'Database folder',
  'Open folder': 'Open folder',
  'Copy path': 'Copy path',
  'Path copied to clipboard': 'Path copied to clipboard',
  'Could not open folder: ': 'Could not open folder: ',
  'Loading databases…': 'Loading databases…',
  'No databases found.': 'No databases found.',

  // ── Feedback ────────────────────────────────────────────────────────
  'Send Feedback': 'Send Feedback',
  'Search shortcuts': 'Search shortcuts',

  // ── Page systems ────────────────────────────────────────────────────
  'Thai': 'Thai',
  'Myanmar': 'Myanmar',

  // ── Mention overlay ─────────────────────────────────────────────────
  'Attach: ': 'Attach: ',
  'Type a sutta or heading name': 'Type a sutta or heading name',
  'Start typing a sutta or heading name':
      'Start typing a sutta or heading name',
  'Tip: Try @cankisutta, @dn1, or a heading title':
      'Tip: Try @cankisutta, @dn1, or a heading title',
  'Select': 'Select',
  'Navigate': 'Navigate',
  'Esc': 'Esc',
  'Rebuild suggestion index': 'Rebuild suggestion index',

  // ── Search panel / search screen ───────────────────────────────────
  'Search Pāli…': 'Search Pāli…',
  'Toggle filters': 'Toggle filters',
  'Layer': 'Layer',
  'Nikāya': 'Nikāya',
  'No matches for': 'No matches for',
  'No matches found for': 'No matches found for',
  'Did you mean…': 'Did you mean…',
  'No results': 'No results',
  'Font size': 'Font size',
  'words': 'words',
  'Show': 'Show',
  'more': 'more',
  'result': 'result',
  'Recent searches': 'Recent searches',
  'Clear history': 'Clear history',

  // ── Dictionary panel / sheet ────────────────────────────────────────
  'DPD Dictionary': 'DPD Dictionary',
  'Compound breakdown': 'Compound breakdown',
  'Pin to side panel': 'Pin to side panel',
  'Unpin from side panel': 'Unpin from side panel',

  // ── Reader toolbar / paragraphs ─────────────────────────────────────
  'Jump': 'Jump',
  'Hide': 'Hide',
  'Line/L': 'Line/L',
  'Side/S': 'Side/S',
  'Stop': 'Stop',
  'Play': 'Play',
  'Pause': 'Pause',
  'Previous paragraph': 'Previous paragraph',
  'Next paragraph': 'Next paragraph',
  'Less': 'Less',
  'Library': 'Library',
  'Reset layout': 'Reset layout',

  // ── Gavesana ────────────────────────────────────────────────────────
  'Gavesanā': 'Gavesanā',
  'Gavesanā AI Search': 'Gavesanā AI Search',
  'AI-powered semantic search across the Tipiṭaka.\n\nOpen the full Gavesanā panel for detailed results.':
      'AI-powered semantic search across the Tipiṭaka.\n\nOpen the full Gavesanā panel for detailed results.',

  // ── AI Q&A (Vīmaṃsā) ────────────────────────────────────────────────
  'Navigation menu': 'Navigation menu',
  'Chat history': 'Chat history',
  'New chat': 'New chat',
  'Clear chat': 'Clear chat',
  'Vīmaṃsā Settings': 'Vīmaṃsā Settings',
  'Building heading index…': 'Building heading index…',
  'Heading index needed for @ — build now?':
      'Heading index needed for @ — build now?',
  'Ask about the Tipitaka': 'Ask about the Tipitaka',
  'Vīmaṃsā — investigation through questioning.\n'
          'The AI searches the Tipiṭaka using tools, gathers relevant passages,\n'
          'and provides detailed answers with clickable citations.\n'
          'Each chat thread is saved — you can continue later.':
      'Vīmaṃsā — investigation through questioning.\n'
      'The AI searches the Tipiṭaka using tools, gathers relevant passages,\n'
      'and provides detailed answers with clickable citations.\n'
      'Each chat thread is saved — you can continue later.',
  'View past conversations': 'View past conversations',
  'Orthodox': 'Orthodox',
  'Answers use only the passages found in the Tipitaka.':
      'Answers use only the passages found in the Tipitaka.',
  'The AI may also use its own knowledge alongside the found passages.':
      'The AI may also use its own knowledge alongside the found passages.',
  'Type @ to attach a heading': 'Type @ to attach a heading',
  'Thread is full — start a new chat': 'Thread is full — start a new chat',
  'Ask about the Tipitaka, or type @ to attach a heading…':
      'Ask about the Tipitaka, or type @ to attach a heading…',
  'Chat History': 'Chat History',
  'New Chat': 'New Chat',
  'No conversations yet': 'No conversations yet',
  'Start a new chat to begin': 'Start a new chat to begin',
  'and all its messages?': 'and all its messages?',
  'query': 'query',
  'queries': 'queries',
  'remaining in this thread': 'remaining in this thread',
  'Translation': 'Translation',

  // ── Context Menu ────────────────────────────────────────────────────
  'Context Menu': 'Context Menu',
  'Customize the selection toolbar': 'Customize the selection toolbar',
  'Customize the actions shown when you select text in the reader. Drag to reorder, toggle to hide, and add apps or AI prompts.':
      'Customize the actions shown when you select text in the reader. Drag to reorder, toggle to hide, and add apps or AI prompts.',
  'Add Prompt': 'Add Prompt',
  'Add App': 'Add App',
  'Prompt Name': 'Prompt Name',
  'Prompt': 'Prompt',
  'Use {selectedText} as a placeholder for the selected text.':
      'Use {selectedText} as a placeholder for the selected text.',
  'Edit Prompt': 'Edit Prompt',
  'Installed Apps': 'Installed Apps',
  'No compatible apps found on this device.':
      'No compatible apps found on this device.',
  'Install a dictionary or translator app that supports text sharing, then tap Add App again.':
      'Install a dictionary or translator app that supports text sharing, then tap Add App again.',
  'No context menu actions yet. Add apps or prompts below.':
      'No context menu actions yet. Add apps or prompts below.',
  'External app': 'External app',
  'Copy': 'Copy',
  'Copy the selected text': 'Copy the selected text',
  'Excerpt': 'Excerpt',
  'Copy with citation': 'Copy with citation',
  'Copy Link': 'Copy Link',
  'Copy a link to this passage': 'Copy a link to this passage',
  'Explain': 'Explain',
  'Explain the selected text with AI': 'Explain the selected text with AI',
  'Summarize Ch.': 'Summarize Ch.',
  'Summarize the current chapter with AI':
      'Summarize the current chapter with AI',
  'Share': 'Share',
  'Share the selected text': 'Share the selected text',
  'Look up the selected word': 'Look up the selected word',
  'Look Up': 'Look Up',
  'Look up in device dictionary (iOS/macOS)':
      'Look up in device dictionary (iOS/macOS)',
  'Speak the selected text (iOS/macOS)': 'Speak the selected text (iOS/macOS)',
  'Reset to default': 'Reset to default',
  'Reset context menu actions and order to default?':
      'Reset context menu actions and order to default?',
  'Speak from here': 'Speak from here',
  'Start TTS from the selected line': 'Start TTS from the selected line',

  // ── Toolbar (reader bottom toolbar) ────────────────────────────────
  'Toolbar': 'Toolbar',
  'Customize the reader toolbar': 'Customize the reader toolbar',
  'Choose which actions appear in the reader toolbar and their order. Drag to reorder, toggle to hide.':
      'Choose which actions appear in the reader toolbar and their order. '
      'Drag to reorder, toggle to hide.',
  'Contents, Outline, Search, Dictionary and Annotations appear on the mobile toolbar only.':
      'Contents, Outline, Search, Dictionary and Annotations appear on the '
      'mobile toolbar only.',
  'Display layout': 'Display layout',
  'Bookmark': 'Bookmark',
  'Reset toolbar items and order to default?':
      'Reset toolbar items and order to default?',

  // ── Feature Guide ──────────────────────────────────────────────────
  'Feature Guide': 'Feature Guide',
  'Learn what ePitaka can do': 'Learn what ePitaka can do',
  'Step-by-step instructions for the reader toolbar, text selection, settings and the AI assistant.':
      'Step-by-step instructions for the reader toolbar, text selection, settings and the AI assistant.',
  'Take a quick tour of the main features — you can reopen this guide anytime from the menu.':
      'Take a quick tour of the main features — you can reopen this guide anytime from the menu.',
  'Explore features': 'Explore features',
  'Got it': 'Got it',
  'While you wait…': 'While you wait…',
  'While you wait, here is a quick tour of what you can do with ePitaka.':
      'While you wait, here is a quick tour of what you can do with ePitaka.',

  // ── Feature Guide: Reader Toolbar ─────────────────────────────────
  'Reader Toolbar': 'Reader Toolbar',
  'The floating toolbar at the bottom of the reader puts every action one tap away.':
      'The floating toolbar at the bottom of the reader puts every action one tap away.',
  'Contents — jump between sections from the table of contents.':
      'Contents — jump between sections from the table of contents.',
  'Outline — see every section of the book listed out, with its study guide.':
      'Outline — see every section of the book listed out, with its study guide.',
  'Search — find a word or phrase inside the current book.':
      'Search — find a word or phrase inside the current book.',
  'Dictionary — look up any Pāli word instantly.':
      'Dictionary — look up any Pāli word instantly.',
  'Jump — go to a page number or a connected book.':
      'Jump — go to a page number or a connected book.',
  'Display layout — choose how the Pāli and the translation appear: only Pāli, line by line, side by side, or only the translation.':
      'Display layout — choose how the Pāli and the translation appear: '
      'only Pāli, line by line, side by side, or only the translation.',
  'Commentaries — show the matching commentary or sub-commentary beside the book, or in a new tab.':
      'Commentaries — show the matching commentary or sub-commentary '
      'beside the book, or in a new tab.',
  'Listen — read the passage aloud with text-to-speech; tap again to stop.':
      'Listen — read the passage aloud with text-to-speech; tap again to stop.',
  'Ask AI — chat about the section you are reading; one tap can summarize it, explain it, analyse the grammar or draw a mindmap.':
      'Ask AI — chat about the section you are reading; one tap can '
      'summarize it, explain it, analyse the grammar or draw a mindmap.',
  'Bookmark — save your place and return to it later from the Library.':
      'Bookmark — save your place and return to it later from the Library.',
  'Tabs — open more than one book at the same time; each tab remembers where you were.':
      'Tabs — open more than one book at the same time; each tab remembers '
      'where you were.',

  // ── Feature Guide: Context Menu ───────────────────────────────────
  'Select any text in the reader and a toolbar of smart actions appears above it.':
      'Select any text in the reader and a toolbar of smart actions appears above it.',
  'Select text — tap and drag, or double-tap a word.':
      'Select text — tap and drag, or double-tap a word.',
  'Highlight — mark the passage in a colour you choose.':
      'Highlight — mark the passage in a colour you choose.',
  'Note — attach your own note to the passage.':
      'Note — attach your own note to the passage.',
  'Copy — copy the selection as plain text.':
      'Copy — copy the selection as plain text.',
  'Excerpt — copy with a formatted citation.':
      'Excerpt — copy with a formatted citation.',
  'Copy Link — copy a shareable link to this exact passage.':
      'Copy Link — copy a shareable link to this exact passage.',
  'Dictionary — look up the selected word.':
      'Dictionary — look up the selected word.',
  'Explain — ask Vīmaṃsā AI to explain the selection.':
      'Explain — ask Vīmaṃsā AI to explain the selection.',
  'Summarize Ch. — summarize the current chapter with AI.':
      'Summarize Ch. — summarize the current chapter with AI.',
  'Speak — hear the selected text, or start reading aloud from there.':
      'Speak — hear the selected text, or start reading aloud from there.',
  'Share — share the selection via the system share sheet.':
      'Share — share the selection via the system share sheet.',
  'Customize — Settings → Context Menu lets you reorder, hide, or add apps and AI prompts.':
      'Customize — Settings → Context Menu lets you reorder, hide, or add apps and AI prompts.',

  // ── Feature Guide: Find Anything ──────────────────────────────────
  'Find Anything': 'Find Anything',
  'Search the whole Tipiṭaka, jump straight to a sutta, or bring text in from other apps.':
      'Search the whole Tipiṭaka, jump straight to a sutta, or bring text '
      'in from other apps.',
  'Search — look for any word or phrase in the whole Tipiṭaka; your recent searches are kept, and you can narrow the search to parts of the Canon.':
      'Search — look for any word or phrase in the whole Tipiṭaka; your '
      'recent searches are kept, and you can narrow the search to parts of '
      'the Canon.',
  'Go to sutta — type a sutta code like mn10 and land right on it.':
      'Go to sutta — type a sutta code like mn10 and land right on it.',
  'Share into ePitaka — select text in any app, share it, and ePitaka searches for it.':
      'Share into ePitaka — select text in any app, share it, and ePitaka '
      'searches for it.',
  'Open links — a passage link copied from ePitaka opens here at the exact spot.':
      'Open links — a passage link copied from ePitaka opens here at the '
      'exact spot.',

  // ── Feature Guide: Highlights & Notes ─────────────────────────────
  'Highlights & Notes': 'Highlights & Notes',
  'Mark up the texts and find your marks again anytime.':
      'Mark up the texts and find your marks again anytime.',
  'All in one place — every highlight, note and bookmark listed together, searchable and grouped by book.':
      'All in one place — every highlight, note and bookmark listed '
      'together, searchable and grouped by book.',
  'Colours — change the colour of a highlight whenever you like.':
      'Colours — change the colour of a highlight whenever you like.',
  'Sync — sign in with your Google account and your marks follow you to your other devices.':
      'Sync — sign in with your Google account and your marks follow you '
      'to your other devices.',

  // ── Feature Guide: AI (Vīmaṃsā) ───────────────────────────────────
  'AI — Vīmaṃsā': 'AI — Vīmaṃsā',
  'Ask the AI about the Tipiṭaka. It searches the Canon and answers with citations.':
      'Ask the AI about the Tipiṭaka. It searches the Canon and answers with citations.',
  'Ask a question — open Vīmaṃsā from the menu and ask anything.':
      'Ask a question — open Vīmaṃsā from the menu and ask anything.',
  'Explain — select text in the reader and tap Explain for a commentary-grounded explanation.':
      'Explain — select text in the reader and tap Explain for a commentary-grounded explanation.',
  'Summarize — tap Summarize Ch. to get an overview of the current chapter.':
      'Summarize — tap Summarize Ch. to get an overview of the current chapter.',
  'Attach a passage — type @ to attach a sutta or heading to your question.':
      'Attach a passage — type @ to attach a sutta or heading to your question.',
  'Chat history — your conversations are saved; continue them anytime.':
      'Chat history — your conversations are saved; continue them anytime.',
  'Custom prompts — add your own AI prompts in Settings → Context Menu; use {selectedText} as a placeholder.':
      'Custom prompts — add your own AI prompts in Settings → Context Menu; use {selectedText} as a placeholder.',

  // ── Feature Guide: Gavesanā (AI search) ───────────────────────────
  'Gavesanā — AI Search': 'Gavesanā — AI Search',
  'Describe what you are looking for and the AI hunts down the passages.':
      'Describe what you are looking for and the AI hunts down the passages.',
  'Describe it — type what you want to find in your own words; Gavesanā searches the Canon and shows the passages.':
      'Describe it — type what you want to find in your own words; '
      'Gavesanā searches the Canon and shows the passages.',
  'Saved searches — runs you did before are kept; tap one to see its results again.':
      'Saved searches — runs you did before are kept; tap one to see its '
      'results again.',

  // ── Feature Guide: More Tools ─────────────────────────────────────
  'More Tools': 'More Tools',
  'A few extras you may find handy.': 'A few extras you may find handy.',
  'Dictionary — a full dictionary screen with suggestions, your lookup history, and extra dictionaries you can add.':
      'Dictionary — a full dictionary screen with suggestions, your lookup '
      'history, and extra dictionaries you can add.',
  'Script converter — turn Pāli text into any of 19 scripts; paste, convert, copy.':
      'Script converter — turn Pāli text into any of 19 scripts; paste, '
      'convert, copy.',
  'Map — the places of the texts on a map; search for a place, person, deity or animal and zoom to it.':
      'Map — the places of the texts on a map; search for a place, person, '
      'deity or animal and zoom to it.',
  'Names — every name in the texts — places, people, deities, animals — with how often each appears.':
      'Names — every name in the texts — places, people, deities, animals '
      '— with how often each appears.',
  'Translation Builder — translate whole books into your language on your device, using your AI key.':
      'Translation Builder — translate whole books into your language on '
      'your device, using your AI key.',

  // ── Feature Guide: Settings ───────────────────────────────────────
  'Everything you need to personalize ePitaka.':
      'Everything you need to personalize ePitaka.',
  'Language & script — choose the UI language and the Pāli script (Roman, Devanagari, Sinhala, Myanmar, Thai…).':
      'Language & script — choose the UI language and the Pāli script (Roman, Devanagari, Sinhala, Myanmar, Thai…).',
  'Appearance — themes, accent color and reading colors.':
      'Appearance — themes, accent color and reading colors.',
  'Translations & Downloads — download, update and reorder translation databases.':
      'Translations & Downloads — download, update and reorder translation databases.',
  'Reading Options — layout, page numbering, quote format and auto-scroll.':
      'Reading Options — layout, page numbering, quote format and auto-scroll.',
  'Text-to-Speech — voice, speed, pitch and word replacements.':
      'Text-to-Speech — voice, speed, pitch and word replacements.',
  'Dictionaries — enable, disable and reorder dictionaries.':
      'Dictionaries — enable, disable and reorder dictionaries.',
  'Toolbar — choose which buttons appear in the reader toolbar and drag them into the order you like.':
      'Toolbar — choose which buttons appear in the reader toolbar and '
      'drag them into the order you like.',
  'AI Q&A — enter your API key and pick models for Vīmaṃsā.':
      'AI Q&A — enter your API key and pick models for Vīmaṃsā.',

  // ── Feature Guide: On a Computer ──────────────────────────────────
  'On a Computer': 'On a Computer',
  'ePitaka works like a study desk on a big screen.':
      'ePitaka works like a study desk on a big screen.',
  'Side panels — the icon rail on the left opens the library, contents, outline, your notes, search, dictionary and more; drag the divider to resize.':
      'Side panels — the icon rail on the left opens the library, contents, '
      'outline, your notes, search, dictionary and more; drag the divider '
      'to resize.',
  'Keyboard shortcuts — every action has one; see and change them in Settings → Keyboard Shortcuts.':
      'Keyboard shortcuts — every action has one; see and change them in '
      'Settings → Keyboard Shortcuts.',
  'Updates — ePitaka checks for new versions and offers to download them.':
      'Updates — ePitaka checks for new versions and offers to download them.',

  // ── App shell ───────────────────────────────────────────────────────
  'Listen': 'Listen',

  // ── AI error card ───────────────────────────────────────────────────
  'Search Google': 'Search Google',
  'Show full error': 'Show full error',
  'Hide full error': 'Hide full error',

  // ── Go to sutta ─────────────────────────────────────────────────────
  'Go to sutta': 'Go to sutta',
  'Type a sutta code or name, e.g. mn10':
      'Type a sutta code or name, e.g. mn10',
  'No sutta found for ': 'No sutta found for ',
  'Could not look up sutta codes. The error is in the log.':
      'Could not look up sutta codes. The error is in the log.',
  // ── mūla / aṭṭhakathā / ṭīkā columns ─────────────────────────────
  'Show beside': 'Show beside',
  'Scroll these columns together': 'Scroll these columns together',
  'Scroll these columns separately': 'Scroll these columns separately',
  'This book': 'This book',
  'No book at this level': 'No book at this level',
  'mūla, aṭṭhakathā, ṭīkā': 'mūla, aṭṭhakathā, ṭīkā',
  'Show the matching mūla, aṭṭhakathā or ṭīkā as a column, or in a new tab where columns do not fit':
      'Show the matching mūla, aṭṭhakathā or ṭīkā as a column, or in a new tab where columns do not fit',
  'Open mūla / aṭṭhakathā / ṭīkā': 'Open mūla / aṭṭhakathā / ṭīkā',
  'Open in a tab': 'Open in a tab',

  // ── Map of places ───────────────────────────────────────────────────
  'Map': 'Map',
  'Names of the texts': 'Names of the texts',
  'Sort by': 'Sort by',
  'Alphabetical': 'Alphabetical',
  'Places of the texts': 'Places of the texts',
  'Places': 'Places',
  'Place': 'Place',
  'People': 'People',
  'Person': 'Person',
  'Deity': 'Deity',
  'Animals': 'Animals',
  'Animal': 'Animal',
  'People and clans': 'People and clans',
  'Search places': 'Search places',
  'No places found': 'No places found',
  'Search names': 'Search names',
  'No names found': 'No names found',
  'Loading the map…': 'Loading the map…',
  'The map could not be loaded.': 'The map could not be loaded.',
  'Sources of the map': 'Sources of the map',
  'The code is ported from the tipitaka.app with some adjustments.':
      'The code is ported from the tipitaka.app with some adjustments.',
  'Zoom in': 'Zoom in',
  'Zoom out': 'Zoom out',
  'Show the whole map': 'Show the whole map',
  'This name is not on the map.': 'This name is not on the map.',
  'Overview': 'Overview',
  'Details': 'Details',
  'Occurrences': 'Occurrences',
  'Family': 'Family',
  'Coordinates': 'Coordinates',
  'Accuracy': 'Accuracy',
  'Exact location': 'Exact location',
  'Approximate location': 'Approximate location',
  'Approximate position': 'Approximate position',
  'In or near another place': 'In or near another place',
  'Texts that name it': 'Texts that name it',
  'Mentions': 'Mentions',
  'Scanning the texts…': 'Scanning the texts…',
  'Reading the text index…': 'Reading the text index…',
  'The texts could not be searched.': 'The texts could not be searched.',
  'This name was not found in the Pāli text.':
      'This name was not found in the Pāli text.',
  'This name has no word forms to search for.':
      'This name has no word forms to search for.',
  'Open in dictionary': 'Open in dictionary',
  'Open the map': 'Open the map',
  'book': 'book',
  'paragraph': 'paragraph',
  'paragraphs': 'paragraphs',

  'User': 'User',
  'Assistant': 'Assistant',

  // Community: suggestions and chat
  'Suggest correction': 'Suggest correction',
  'Send a better translation to the reviewers':
      'Send a better translation to the reviewers',
  'Your translation': 'Your translation',
  'Wrong meaning': 'Wrong meaning',
  'Better term': 'Better term',
  'Typo or grammar': 'Typo or grammar',
  'Missing text': 'Missing text',
  'Note for the reviewer (optional)': 'Note for the reviewer (optional)',
  'Sign in to send it. Your name is shown to the reviewers.':
      'Sign in to send it. Your name is shown to the reviewers.',
  'Thank you! Your suggestion was sent.':
      'Thank you! Your suggestion was sent.',
  'No connection. Your suggestion will be sent later.':
      'No connection. Your suggestion will be sent later.',
  'Please sign in again.': 'Please sign in again.',
  'The suggestion could not be sent.': 'The suggestion could not be sent.',
  'This line has no translation.': 'This line has no translation.',
  'Send': 'Send',
  'Community chat': 'Community chat',
  'Talk about translation and practice':
      'Talk about translation and practice',
  'Choose a group': 'Choose a group',
  'No messages yet': 'No messages yet',
  'Write a message': 'Write a message',
  'Reply': 'Reply',
  'Edit message': 'Edit message',
  'edited': 'edited',
  'Delete this message?': 'Delete this message?',
  'Report': 'Report',
  'What is wrong with this message?': 'What is wrong with this message?',
  'Thank you. A moderator will look at it.':
      'Thank you. A moderator will look at it.',
  'Block this person': 'Block this person',
  'Blocked. You can undo this in the chat settings.':
      'Blocked. You can undo this in the chat settings.',
  'Blocked people': 'Blocked people',
  'Unblock': 'Unblock',
  'Chat settings': 'Chat settings',
  'Name shown in the chat': 'Name shown in the chat',
  'Sign in to write. Please be kind: no spam and nothing offensive.':
      'Sign in to write. Please be kind: no spam and nothing offensive.',
  'Only moderators can write here.': 'Only moderators can write here.',
  'Hidden until a moderator has looked at it':
      'Hidden until a moderator has looked at it',
  'Message removed': 'Message removed',
  'The chat cannot be reached right now.':
      'The chat cannot be reached right now.',
  'Delete account': 'Delete account',
  'Delete account?': 'Delete account?',
  'Your account, your synced notes and your chat messages will be deleted for good. Notes on this device stay.':
      'Your account, your synced notes and your chat messages will be deleted for good. Notes on this device stay.',
  'Your account was deleted.': 'Your account was deleted.',
  'The account could not be deleted. Please try again.':
      'The account could not be deleted. Please try again.',
  'Other': 'Other',
  'Try again': 'Try again',
};
