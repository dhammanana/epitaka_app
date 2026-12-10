/// Copying a passage selected across several lines must keep its line breaks.
///
/// The reader draws each Pāli line (or each joined block of a paragraph) as
/// its own selectable widget, and Flutter's SelectionArea concatenates the
/// selected widgets' text with NO separator. Copy therefore has to rebuild the
/// lines from the book data; when that matching failed, Copy fell back to the
/// concatenated selection and the passage was pasted as one long line.
///
/// The order of the drawn widgets depends on the display mode — line-by-line
/// draws Pāli then translation per line, while side-by-side (and the joined
/// modes) draw one block of Pāli per paragraph, then one block per translation
/// language — so each mode is checked here. Real rows: Peṭakopadesa 636.
library;

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter.services.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:epitaka/core/database/epitaka_database.dart';
import 'package:epitaka/core/database/translation_database.dart';
import 'package:epitaka/core/providers/database_provider.dart';
import 'package:epitaka/core/providers/settings_provider.dart';
import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/core/utils/pali_script_converter.dart';
import 'package:epitaka/features/reader/providers/reader_selection_notifier.dart';
import 'package:epitaka/features/reader/providers/reader_tabs_provider.dart';
import 'package:epitaka/features/reader/services/reader_copy_service.dart';
import 'package:epitaka/router/app_router.dart';
