/// Definitions and config builders for the external AI clients that can
/// connect to ePitaka's local MCP server.
///
/// This file is intentionally Flutter-free (only dart:convert) so the link and
/// config formats can be unit-tested without a widget tree.
library;

import 'dart:convert';

/// How a client is configured.
enum McpInstallMethod {
  /// A URL scheme the client registers (Cursor, VS Code, LM Studio).
  deepLink,

  /// ePitaka writes/merges a config file on disk.
  configFile,

  /// ePitaka copies a JSON/TOML snippet or a CLI command.
  copy,
}

enum McpHostPlatform { macOS, windows, linux, android, iOS }

class McpClient {
  final String id;
  final String name;
  final String vendor;
  final String description;
  final McpInstallMethod method;
  final bool desktopOnly;
  final bool recommended;
  final bool needsPublicUrl;
  final String? setupNote;

  const McpClient({
    required this.id,
    required this.name,
    required this.vendor,
    required this.description,
    required this.method,
    this.desktopOnly = true,
    this.recommended = false,
    this.needsPublicUrl = false,
    this.setupNote,
  });
}

class McpClients {
  static const String epitaka = 'epitaka';

  static const List<McpClient> all = [
    McpClient(
      id: 'claudeDesktop',
      name: 'Claude Desktop',
      vendor: 'Anthropic',
      description:
          'Adds ePitaka to Claude Desktop through the mcp-remote bridge. '
          'Needs Node.js installed.',
      method: McpInstallMethod.configFile,
      recommended: true,
      setupNote:
          'Writes claude_desktop_config.json and keeps a .bak backup. '
          'Quit and reopen Claude Desktop afterwards.',
    ),
    McpClient(
      id: 'cursor',
      name: 'Cursor',
      vendor: 'Anysphere',
      description: 'Opens Cursor\'s one-click MCP install link.',
      method: McpInstallMethod.deepLink,
      recommended: true,
      setupNote: 'Restart Cursor if it was already open.',
    ),
    McpClient(
      id: 'vscode',
      name: 'VS Code',
      vendor: 'Microsoft',
      description: 'Opens the VS Code MCP install link (or the vscode.dev '
          'redirect when the app is not registered).',
      method: McpInstallMethod.deepLink,
      recommended: true,
      setupNote: 'Accept the prompt in VS Code, then reload the window.',
    ),
    McpClient(
      id: 'codex',
      name: 'Codex',
      vendor: 'OpenAI',
      description: 'Adds ePitaka to the Codex CLI/app config.',
      method: McpInstallMethod.configFile,
      setupNote: 'Writes ~/.codex/config.toml. Restart Codex afterwards.',
    ),
    McpClient(
      id: 'geminiCli',
      name: 'Gemini CLI',
      vendor: 'Google',
      description: 'Adds ePitaka to Gemini CLI user settings.',
      method: McpInstallMethod.configFile,
      setupNote:
          'Writes ~/.gemini/settings.json. Run /mcp reload or restart Gemini.',
    ),
    McpClient(
      id: 'antigravity',
      name: 'Antigravity',
      vendor: 'Google',
      description: 'Adds ePitaka to Google Antigravity.',
      method: McpInstallMethod.configFile,
      setupNote:
          'Writes ~/.gemini/config/mcp_config.json. Restart Antigravity.',
    ),
    McpClient(
      id: 'claudeCode',
      name: 'Claude Code',
      vendor: 'Anthropic',
      description: 'Copies the `claude mcp add` command for Claude Code.',
      method: McpInstallMethod.copy,
      setupNote: 'Run the copied command in a terminal.',
    ),
    McpClient(
      id: 'lmstudio',
      name: 'LM Studio',
      vendor: 'LM Studio',
      description: 'Opens LM Studio\'s one-click MCP install link.',
      method: McpInstallMethod.deepLink,
      setupNote: 'Restart LM Studio if it was already open.',
    ),
    McpClient(
      id: 'chatgpt',
      name: 'ChatGPT',
      vendor: 'OpenAI',
      description:
          'ChatGPT web/phone cannot reach a server on your computer. '
          'Expose ePitaka with an HTTPS tunnel, then add a custom connector.',
      method: McpInstallMethod.copy,
      desktopOnly: false,
      needsPublicUrl: true,
    ),
    McpClient(
      id: 'claudeWeb',
      name: 'Claude (web)',
      vendor: 'Anthropic',
      description:
          'Claude web/phone cannot reach a server on your computer. '
          'Expose ePitaka with an HTTPS tunnel and add a custom connector.',
      method: McpInstallMethod.copy,
      desktopOnly: false,
      needsPublicUrl: true,
    ),
    McpClient(
      id: 'cline',
      name: 'Cline',
      vendor: 'Cline',
      description: 'Copy the JSON into Cline\'s MCP Servers settings.',
      method: McpInstallMethod.copy,
    ),
    McpClient(
      id: 'cherryStudio',
      name: 'Cherry Studio',
      vendor: 'Cherry Studio',
      description:
          'Copy the JSON into Settings → MCP Servers → Add from JSON.',
      method: McpInstallMethod.copy,
    ),
    McpClient(
      id: 'librechat',
      name: 'LibreChat',
      vendor: 'LibreChat',
      description: 'Copy the JSON into mcpServers in librechat.yaml.',
      method: McpInstallMethod.copy,
    ),
  ];

  static McpClient byId(String id) =>
      all.firstWhere((c) => c.id == id, orElse: () => all.first);
}

/// The live local server address plus the optional bearer token.
class McpServerEndpoint {
  final String url;
  final String token;

  const McpServerEndpoint({required this.url, this.token = ''});

  bool get hasToken => token.trim().isNotEmpty;

  Map<String, String> get authHeaders =>
      hasToken ? {'Authorization': 'Bearer ${token.trim()}'} : const {};

  /// Streamable-HTTP server entry used by most MCP config files.
  Map<String, dynamic> get serverEntry => {
    'url': url,
    if (hasToken) 'headers': authHeaders,
  };
}

/// Pure builders for every supported client format.
class McpConfigs {
  // ── Entries ────────────────────────────────────────────────────────────

  static Map<String, dynamic> cursorEntry(McpServerEndpoint e) =>
      e.serverEntry;

  static Map<String, dynamic> lmStudioEntry(McpServerEndpoint e) =>
      e.serverEntry;

  /// VS Code install links include the server name and transport type.
  static Map<String, dynamic> vscodeInstallEntry(McpServerEndpoint e) => {
    'name': McpClients.epitaka,
    'type': 'http',
    'url': e.url,
    if (e.hasToken) 'headers': e.authHeaders,
  };

  /// VS Code settings files use the same fields minus `name`.
  static Map<String, dynamic> vscodeConfigEntry(McpServerEndpoint e) => {
    'type': 'http',
    'url': e.url,
    if (e.hasToken) 'headers': e.authHeaders,
  };

  /// Claude Desktop only speaks stdio, so bridge to HTTP with mcp-remote.
  static Map<String, dynamic> claudeDesktopEntry(McpServerEndpoint e) => {
    'command': 'npx',
    'args': [
      '-y',
      'mcp-remote',
      e.url,
      if (e.hasToken) ...['--header', 'Authorization: Bearer ${e.token.trim()}'],
    ],
  };

  static Map<String, dynamic> geminiCliEntry(McpServerEndpoint e) => {
    'httpUrl': e.url,
    if (e.hasToken) 'headers': e.authHeaders,
  };

  static Map<String, dynamic> antigravityEntry(McpServerEndpoint e) => {
    'serverUrl': e.url,
    if (e.hasToken) 'headers': e.authHeaders,
  };

  // ── JSON helpers ───────────────────────────────────────────────────────

  static String prettyJson(Object? value) =>
      const JsonEncoder.withIndent('  ').convert(value);

  static Map<String, dynamic> jsonFile(
    McpServerEndpoint e, {
    String topLevelKey = 'mcpServers',
    Map<String, dynamic>? entry,
  }) => {
    topLevelKey: {McpClients.epitaka: entry ?? e.serverEntry},
  };

  // ── Deep links ─────────────────────────────────────────────────────────

  static String _base64Json(Object? value) =>
      base64Encode(utf8.encode(jsonEncode(value)));

  static String cursorDeepLink(McpServerEndpoint e) =>
      'cursor://anysphere.cursor-deeplink/mcp/install'
      '?name=${McpClients.epitaka}'
      '&config=${Uri.encodeComponent(_base64Json(cursorEntry(e)))}';

  static String lmStudioDeepLink(McpServerEndpoint e) =>
      'lmstudio://add_mcp'
      '?name=${McpClients.epitaka}'
      '&config=${Uri.encodeComponent(_base64Json(lmStudioEntry(e)))}';

  /// `code --add-mcp` alternative for VS Code.
  static String vscodeCliCommand(McpServerEndpoint e) =>
      "code --add-mcp '${jsonEncode(vscodeInstallEntry(e))}'";

  static String vscodeDeepLink(McpServerEndpoint e) =>
      'vscode:mcp/install?'
      '${Uri.encodeComponent(jsonEncode(vscodeInstallEntry(e)))}';

  static String vscodeWebLink(McpServerEndpoint e) =>
      'https://vscode.dev/redirect/mcp/install'
      '?name=${McpClients.epitaka}'
      '&config=${Uri.encodeComponent(jsonEncode(vscodeInstallEntry(e)))}';

  // ── Commands / TOML ────────────────────────────────────────────────────

  static String claudeCodeCommand(McpServerEndpoint e) {
    final header = e.hasToken
        ? ' --header "Authorization: Bearer ${e.token.trim()}"'
        : '';
    return 'claude mcp add --transport http ${McpClients.epitaka} '
        '${e.url}$header';
  }

  static String geminiCliCommand(McpServerEndpoint e) {
    final header = e.hasToken
        ? ' --header "Authorization: Bearer ${e.token.trim()}"'
        : '';
    return 'gemini mcp add --transport http --scope user$header '
        '${McpClients.epitaka} ${e.url}';
  }

  static String codexToml(McpServerEndpoint e) {
    final headers = e.hasToken
        ? '\nhttp_headers = { Authorization = "${_tomlString('Bearer ${e.token.trim()}')}" }'
        : '';
    return '[mcp_servers.${McpClients.epitaka}]\n'
        'url = "${_tomlString(e.url)}"$headers';
  }

  static String _tomlString(String value) =>
      value.replaceAll(r'\', r'\\').replaceAll('"', r'\"');

  // ── Snippets shown in the UI ───────────────────────────────────────────

  static String configSnippetFor(McpClient client, McpServerEndpoint e) {
    switch (client.id) {
      case 'cursor':
        return prettyJson(
          jsonFile(e, topLevelKey: 'mcpServers', entry: cursorEntry(e)),
        );
      case 'vscode':
        return prettyJson(
          jsonFile(e, topLevelKey: 'servers', entry: vscodeConfigEntry(e)),
        );
      case 'lmstudio':
        return prettyJson(
          jsonFile(e, topLevelKey: 'mcpServers', entry: lmStudioEntry(e)),
        );
      case 'claudeDesktop':
        return prettyJson(
          jsonFile(
            e,
            topLevelKey: 'mcpServers',
            entry: claudeDesktopEntry(e),
          ),
        );
      case 'geminiCli':
        return prettyJson(
          jsonFile(e, topLevelKey: 'mcpServers', entry: geminiCliEntry(e)),
        );
      case 'antigravity':
        return prettyJson(
          jsonFile(e, topLevelKey: 'mcpServers', entry: antigravityEntry(e)),
        );
      case 'codex':
        return codexToml(e);
      case 'claudeCode':
        return claudeCodeCommand(e);
      default:
        return prettyJson(
          jsonFile(
            e,
            topLevelKey: 'mcpServers',
            entry: client.needsPublicUrl
                ? McpServerEndpoint(
                    url: '<public-https-url>/mcp',
                    token: e.token,
                  ).serverEntry
                : e.serverEntry,
          ),
        );
    }
  }

  static String? commandFor(McpClient client, McpServerEndpoint e) {
    switch (client.id) {
      case 'claudeCode':
        return claudeCodeCommand(e);
      case 'geminiCli':
        return geminiCliCommand(e);
      case 'vscode':
        return vscodeCliCommand(e);
      default:
        return null;
    }
  }

  /// A prompt the user can paste into a desktop AI app that is able to edit
  /// its own MCP settings (Codex, Antigravity, Claude Code, Gemini CLI).
  static String setupRequestFor(McpClient client, McpServerEndpoint e) {
    final header = e.hasToken
        ? '\nUse the header: Authorization: Bearer ${e.token.trim()}'
        : '';
    return 'Please add this MCP server to your own settings and tell me when '
        'it is available.\n\n'
        'Name: ${McpClients.epitaka}\n'
        'Transport: Streamable HTTP\n'
        'URL: ${e.url}$header\n\n'
        'It exposes read-only Tipitaka search and dictionary tools.';
  }

  /// Step-by-step text for web/phone clients that cannot reach localhost.
  static String tunnelInstructions(McpServerEndpoint e) =>
      'ChatGPT and Claude web/phone cannot reach 127.0.0.1.\n\n'
      '1. Expose the MCP port with a tunnel, e.g. Cloudflare Tunnel or ngrok.\n'
      '2. Copy the public HTTPS URL and append /mcp.\n'
      '3. In the AI app, add a custom connector / remote MCP server with that '
      'URL.\n'
      '4. If ePitaka\'s access token is on, add the header:\n'
      '   Authorization: Bearer <your token>\n\n'
      'Local URL (for reference): ${e.url}';
}
