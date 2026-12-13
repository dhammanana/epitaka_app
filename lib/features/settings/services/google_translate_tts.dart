// lib/features/settings/services/google_translate_tts.dart
//
// Online TTS through Google Translate's speak endpoint. Useful for languages
// that have no installable device voice (Sinhala, Myanmar, …): Translate
// speaks them, the audio is fetched as MP3 and played with `audioplayers`.
//
// This is an unofficial endpoint, so every failure is reported (never thrown)
// and the caller falls back to the system engine.
//
// Limitations (by design): no word progress and no pitch control.

import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io' show Directory, File, Platform;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class GoogleTranslateTts {
  /// Chunks are capped well below Translate's ~200 character limit so a
  /// request never trips the endpoint's length check.
  static const int _maxChars = 180;

  static const Duration _requestTimeout = Duration(seconds: 12);

  final AudioPlayer _player = AudioPlayer();
  bool _cancelled = false;

  /// The MP3 currently handed to the native player.
  ///
  /// audioplayers' `BytesSource` is not implemented on iOS/macOS — the darwin
  /// plugin throws `setSourceBytes is not currently implemented`. That failure
  /// used to be swallowed as "engine unavailable", so every language silently
  /// fell back to the device voice (an English voice reading Pāli/Thai/etc.
  /// and skipping non-Latin letters). Spool each chunk to a temp file and play
  /// it by path, which every platform supports.
  File? _currentChunkFile;

  /// Audio playback is available on Android/iOS/macOS/Windows via
  /// audioplayers. Linux has no TTS support in the app at all; the web build
  /// does not ship the native player.
  static bool get isSupported =>
      !kIsWeb &&
      (Platform.isAndroid ||
          Platform.isIOS ||
          Platform.isMacOS ||
          Platform.isWindows);

  /// Fetches and plays [text] in [language] (Google Translate's `tl` code).
  ///
  /// Returns true when playback was started and finished normally. When it
  /// returns false nothing is speaking and the caller should fall back.
  /// [onCompletion] is only called for a started playback.
  Future<bool> speak(
    String text, {
    required String language,
    required double speed,
    VoidCallback? onStarted,
    VoidCallback? onCompletion,
  }) async {
    if (!isSupported) return false;
    final chunks = _chunk(text);
    if (chunks.isEmpty) return false;
    _cancelled = false;
    var completed = false;
    try {
      await _player.stop();
      await _player.setReleaseMode(ReleaseMode.stop);
      var started = false;
      for (var i = 0; i < chunks.length; i++) {
        if (_cancelled) return false;
        final bytes = await _fetch(
          chunks[i],
          language,
          index: i,
          total: chunks.length,
        );
        if (bytes == null) return false;
        if (_cancelled) return false;
        final file = await _writeTempFile(bytes);
        if (file == null) return false;
        _currentChunkFile = file;
        final done = Completer<void>();
        final sub = _player.onPlayerComplete.listen((_) {
          if (!done.isCompleted) done.complete();
        });
        try {
          await _player.setPlaybackRate(speed.clamp(0.5, 2.0));
          await _player.play(DeviceFileSource(file.path));
          if (!started) {
            started = true;
            onStarted?.call();
          }
          await done.future.timeout(
            Duration(
              milliseconds: 8000 + (chunks[i].length * 220).clamp(4000, 120000),
            ),
            onTimeout: () {},
          );
        } finally {
          await sub.cancel();
          await _deleteQuietly(file);
          if (identical(_currentChunkFile, file)) _currentChunkFile = null;
        }
      }
      completed = true;
      return !_cancelled;
    } catch (e) {
      developer.log(
        '[TTS] Google Translate TTS failed: $e',
        name: 'epitaka.tts',
      );
      return false;
    } finally {
      if (completed && !_cancelled) onCompletion?.call();
    }
  }

  /// Stops playback and aborts any in-flight chunk requests.
  Future<void> stop() async {
    _cancelled = true;
    try {
      await _player.stop();
    } catch (_) {}
    final file = _currentChunkFile;
    _currentChunkFile = null;
    if (file != null) await _deleteQuietly(file);
  }

  /// Spool fetched MP3 bytes to a temp file the native player can open.
  Future<File?> _writeTempFile(Uint8List bytes) async {
    try {
      final dir = Directory.systemTemp;
      final file = File(
        '${dir.path}/epitaka_tts_'
        '${DateTime.now().microsecondsSinceEpoch}.mp3',
      );
      await file.writeAsBytes(bytes, flush: true);
      return file;
    } catch (e) {
      developer.log(
        '[TTS] Google Translate TTS could not write audio: $e',
        name: 'epitaka.tts',
      );
      return null;
    }
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  Future<Uint8List?> _fetch(
    String chunk,
    String language, {
    required int index,
    required int total,
  }) async {
    final query = {
      'ie': 'UTF-8',
      'client': 'tw-ob',
      'tl': language,
      'q': chunk,
      'idx': '$index',
      'total': '$total',
      'textlen': '${chunk.runes.length}',
    };
    final uri = Uri.https('translate.google.com', '/translate_tts', query);
    try {
      final response = await http
          .get(
            uri,
            headers: const {
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
                  '(KHTML, like Gecko) Chrome/120.0 Safari/537.36',
              'Referer': 'https://translate.google.com/',
            },
          )
          .timeout(_requestTimeout);
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        developer.log(
          '[TTS] Google Translate TTS HTTP ${response.statusCode}',
          name: 'epitaka.tts',
        );
        return null;
      }
      return response.bodyBytes;
    } catch (e) {
      developer.log(
        '[TTS] Google Translate TTS request failed: $e',
        name: 'epitaka.tts',
      );
      return null;
    }
  }

  /// Split [text] into ≤[_maxChars] pieces, preferably on sentence then word
  /// boundaries so the voice pauses naturally between pieces.
  ///
  /// Works on code points, not UTF-16 units: the endpoint's limit is a
  /// character count, and several scripts (Brahmi, some emoji) use surrogate
  /// pairs. Sentence punctuation covers the dandas and the Thai/Myanmar/
  /// Khmer/CJK markers, so translations in those scripts break at natural
  /// pauses instead of mid-word.
  static List<String> _chunk(String text) {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isEmpty) return const [];
    final runes = clean.runes.toList();
    if (runes.length <= _maxChars) return [clean];

    const breakChars = <int>{
      0x2E, 0x21, 0x3F, 0x3B, 0x3A, // . ! ? ; :
      0x0964, 0x0965, // Devanagari danda / double danda
      0x104A, 0x104B, // Myanmar little section / section
      0x17D4, 0x17D5, // Khmer khan / bariyoosan
      0x3002, 0xFF01, 0xFF1F, // CJK 。！？
    };

    final chunks = <String>[];
    var start = 0;
    while (start < runes.length) {
      final remaining = runes.length - start;
      if (remaining <= _maxChars) {
        final tail = String.fromCharCodes(runes.sublist(start)).trim();
        if (tail.isNotEmpty) chunks.add(tail);
        break;
      }
      final windowEnd = start + _maxChars;
      var cut = -1;
      // Prefer a sentence break in the second half of the window.
      for (var i = windowEnd - 1; i >= start + _maxChars ~/ 2; i--) {
        if (breakChars.contains(runes[i])) {
          cut = i + 1;
          break;
        }
      }
      if (cut <= start) {
        // Otherwise break on the last space in the window.
        for (var i = windowEnd - 1; i >= start + _maxChars ~/ 2; i--) {
          if (runes[i] == 0x20) {
            cut = i;
            break;
          }
        }
      }
      // No punctuation/space (e.g. Thai or Myanmar without spaces): take a
      // hard cut at the window edge.
      if (cut <= start) cut = windowEnd;
      final piece = String.fromCharCodes(runes.sublist(start, cut)).trim();
      if (piece.isNotEmpty) chunks.add(piece);
      start = cut;
      while (start < runes.length && runes[start] == 0x20) {
        start++;
      }
    }
    return chunks;
  }

  /// Release the native player (call when the notifier is disposed).
  Future<void> dispose() async {
    await stop();
    try {
      await _player.dispose();
    } catch (_) {}
  }
}
