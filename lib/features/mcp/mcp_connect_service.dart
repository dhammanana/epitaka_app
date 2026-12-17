/// Applies an MCP client definition: opens a deep link, merges a config file,
/// or copies a snippet. Every file write is backed up and every action is
/// remembered so the UI can show a "Configured" badge.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/utils/platform_info.dart';
import 'mcp_clients.dart';

class McpConnectResult {
  final bool success;
  final bool copied;
  final bool needsRestart;
  final String message;
  final String? configPath;

  const McpConnectResult({
    required this.success,
    required this.message,
    this.copied = false,
    this.needsRestart = false,
    this.configPath,
  });
}

class McpConnectService {
  static const String _configuredPrefix = 'mcp_client_configured_';

  // ── Platform / paths ───────────────────────────────────────────────────

  static McpHostPlatform currentPlatform() {
    if (Platform.isMacOS) return McpHostPlatform.macOS;
    if (Platform.isWindows) return McpHostPlatform.windows;
    if (Platform.isLinux) return McpHostPlatform.linux;
    if (Platform.isAndroid) return McpHostPlatform.android;
    return McpHostPlatform.iOS;
  }

  /// macOS App Sandbox rewrites HOME to
  /// `~/Library/Containers/<bundle>/Data`; client configs live in the real
  /// home directory.
  static String realHome() {
    if (Platform.isWindows) {
      return Platform.environment['USERPROFILE'] ??
          Platform.environment['HOME'] ??
          '';
    }
    final home = Platform.environment['HOME'] ?? '';
    const marker = '/Library/Containers/';
    final index = home.indexOf(marker);
    return index > 0 ? home.substring(0, index) : home;
  }

  static String? configPathFor(
    McpClient client, {
    McpHostPlatform? platform,
    String? home,
  }) {
    final host = platform ?? currentPlatform();
    final base = home ?? realHome();
    if (base.isEmpty) return null;
    switch (client.id) {
      case 'claudeDesktop':
        switch (host) {
          case McpHostPlatform.macOS:
            return p.join(
              base,
              'Library',
              'Application Support',
              'Claude',
              'claude_desktop_config.json',
            );
          case McpHostPlatform.windows:
            return p.join(
              base,
              'AppData',
              'Roaming',
              'Claude',
              'claude_desktop_config.json',
            );
          case McpHostPlatform.linux:
            return p.join(
              base,
              '.config',
              'Claude',
              'claude_desktop_config.json',
            );
          default:
            return null;
        }
      case 'codex':
        return p.join(base, '.codex', 'config.toml');
      case 'geminiCli':
        return p.join(base, '.gemini', 'settings.json');
      case 'antigravity':
        return p.join(base, '.gemini', 'config', 'mcp_config.json');
      default:
        return null;
    }
  }

  // ── Public action ──────────────────────────────────────────────────────

  static Future<McpConnectResult> connect(
    McpClient client,
    McpServerEndpoint endpoint,
  ) async {
    if (client.desktopOnly && !PlatformInfo.isDesktop) {
      return _copyText(
        client,
        McpConfigs.configSnippetFor(client, endpoint),
        '${client.name} setup runs on a desktop computer. '
            'The config was copied — use it there.',
      );
    }

    switch (client.id) {
      case 'cursor':
      case 'vscode':
      case 'lmstudio':
        return _openDeepLink(client, endpoint);
      case 'claudeDesktop':
      case 'codex':
      case 'geminiCli':
      case 'antigravity':
        return _writeConfig(client, endpoint);
      case 'claudeCode':
        return _copyText(
          client,
          McpConfigs.claudeCodeCommand(endpoint),
          'Command copied. Run it in a terminal, then restart Claude Code.',
        );
      case 'chatgpt':
      case 'claudeWeb':
        return _copyText(
          client,
          McpConfigs.tunnelInstructions(endpoint),
          'Tunnel steps copied. Add the public HTTPS URL as a custom connector.',
        );
      default:
        return _copyText(
          client,
          McpConfigs.configSnippetFor(client, endpoint),
          'Config copied. Paste it into ${client.name}.',
        );
    }
  }

  // ── Deep links ─────────────────────────────────────────────────────────

  static Future<McpConnectResult> _openDeepLink(
    McpClient client,
    McpServerEndpoint endpoint,
  ) async {
    final links = <String>[
      switch (client.id) {
        'cursor' => McpConfigs.cursorDeepLink(endpoint),
        'lmstudio' => McpConfigs.lmStudioDeepLink(endpoint),
        _ => McpConfigs.vscodeDeepLink(endpoint),
      },
      if (client.id == 'vscode') McpConfigs.vscodeWebLink(endpoint),
    ];

    for (final link in links) {
      try {
        final opened = await launchUrl(
          Uri.parse(link),
          mode: LaunchMode.externalApplication,
        );
        if (opened) {
          await markConfigured(client.id);
          return McpConnectResult(
            success: true,
            needsRestart: true,
            message:
                'Opening ${client.name}. ${client.setupNote ?? ''}'.trim(),
          );
        }
      } catch (_) {
        // Try the next candidate link, then fall back to copying.
      }
    }

    await Clipboard.setData(
      ClipboardData(text: McpConfigs.configSnippetFor(client, endpoint)),
    );
    return McpConnectResult(
      success: false,
      copied: true,
      message:
          'Could not open ${client.name} automatically. '
          'The config was copied — paste it into ${client.name}.',
    );
  }

  // ── Config files ───────────────────────────────────────────────────────

  static Future<McpConnectResult> _writeConfig(
    McpClient client,
    McpServerEndpoint endpoint,
  ) async {
    final path = configPathFor(client);
    if (path == null) {
      return _copyText(
        client,
        McpConfigs.configSnippetFor(client, endpoint),
        '${client.name} config path is unavailable here. '
            'The config was copied instead.',
      );
    }

    final file = File(path);
    var existing = '';
    try {
      if (await file.exists()) existing = await file.readAsString();
    } catch (error) {
      return _copyText(
        client,
        McpConfigs.configSnippetFor(client, endpoint),
        'Could not read the ${client.name} config ($error). '
            'The config was copied instead.',
      );
    }

    String content;
    try {
      if (client.id == 'codex') {
        content = mergeCodexToml(existing, McpConfigs.codexToml(endpoint));
      } else {
        final entry = switch (client.id) {
          'claudeDesktop' => McpConfigs.claudeDesktopEntry(endpoint),
          'geminiCli' => McpConfigs.geminiCliEntry(endpoint),
          'antigravity' => McpConfigs.antigravityEntry(endpoint),
          _ => endpoint.serverEntry,
        };
        content = mergeJsonConfig(existing, 'mcpServers', entry);
      }
    } on FormatException {
      return _copyText(
        client,
        McpConfigs.configSnippetFor(client, endpoint),
        'The existing ${client.name} config could not be parsed. '
            'The new config was copied instead.',
      );
    }

    try {
      await file.parent.create(recursive: true);
      if (await file.exists()) {
        await file.copy('$path.bak');
      }
      await file.writeAsString(content);
      await markConfigured(client.id);
      return McpConnectResult(
        success: true,
        needsRestart: true,
        configPath: path,
        message: 'Added to ${client.name}. ${client.setupNote ?? ''}'.trim(),
      );
    } catch (error) {
      return _copyText(
        client,
        McpConfigs.configSnippetFor(client, endpoint),
        'Could not write the ${client.name} config ($error). '
            'The config was copied instead.',
      );
    }
  }

  // ── Merge helpers (public for tests) ───────────────────────────────────

  static String mergeJsonConfig(
    String existing,
    String topLevelKey,
    Map<String, dynamic> entry,
  ) {
    final root = <String, dynamic>{};
    if (existing.trim().isNotEmpty) {
      final decoded = jsonDecode(existing);
      if (decoded is! Map) {
        throw const FormatException('MCP config root is not a JSON object');
      }
      decoded.forEach((key, value) => root[key.toString()] = value);
    }

    final rawServers = root[topLevelKey];
    if (rawServers != null && rawServers is! Map) {
      throw FormatException('"$topLevelKey" is not a JSON object');
    }
    final servers = <String, dynamic>{};
    if (rawServers is Map) {
      rawServers.forEach((key, value) => servers[key.toString()] = value);
    }
    servers[McpClients.epitaka] = entry;
    root[topLevelKey] = servers;
    return McpConfigs.prettyJson(root);
  }

  static String mergeCodexToml(String existing, String block) {
    final normalized = existing.replaceAll('\r\n', '\n');
    final lines = normalized.split('\n');
    final header = '[mcp_servers.${McpClients.epitaka}]';
    bool isEpitakaTable(String line) =>
        line == header ||
        line.startsWith('[mcp_servers.${McpClients.epitaka}.');

    final start = lines.indexWhere((line) => isEpitakaTable(line.trim()));
    if (start == -1) {
      final trimmed = normalized.trimRight();
      return trimmed.isEmpty ? '$block\n' : '$trimmed\n\n$block\n';
    }

    var end = lines.length;
    for (var i = start + 1; i < lines.length; i++) {
      final trimmed = lines[i].trim();
      if (trimmed.startsWith('[') && !isEpitakaTable(trimmed)) {
        end = i;
        break;
      }
    }

    final out = <String>[
      ...lines.sublist(0, start),
      ...block.split('\n'),
    ];
    final after = lines.sublist(end);
    if (after.isNotEmpty) {
      if (out.isNotEmpty && out.last.trim().isNotEmpty) out.add('');
      out.addAll(after);
    }
    return '${out.join('\n').trimRight()}\n';
  }

  // ── Copy + bookkeeping ─────────────────────────────────────────────────

  static Future<McpConnectResult> _copyText(
    McpClient client,
    String text,
    String message,
  ) async {
    await Clipboard.setData(ClipboardData(text: text));
    await markConfigured(client.id);
    return McpConnectResult(
      success: true,
      copied: true,
      message: '$message ${client.setupNote ?? ''}'.trim(),
    );
  }

  static Future<void> markConfigured(String clientId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_configuredPrefix$clientId',
        DateTime.now().toIso8601String(),
      );
    } catch (_) {
      // Bookkeeping only — never block the connect action.
    }
  }

  static Future<DateTime?> configuredAt(String clientId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_configuredPrefix$clientId');
      return raw == null ? null : DateTime.tryParse(raw);
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearConfigured(String clientId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_configuredPrefix$clientId');
    } catch (_) {}
  }
}
