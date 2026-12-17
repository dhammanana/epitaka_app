import 'dart:convert';

import 'package:epitaka/features/mcp/mcp_clients.dart';
import 'package:epitaka/features/mcp/mcp_connect_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const endpoint = McpServerEndpoint(
    url: 'http://127.0.0.1:3847/mcp',
    token: 's3cret',
  );
  const noToken = McpServerEndpoint(url: 'http://127.0.0.1:3847/mcp');

  group('deep links', () {
    test('cursor link carries the url-encoded base64 server entry', () {
      final link = McpConfigs.cursorDeepLink(endpoint);
      final uri = Uri.parse(link);

      expect(uri.scheme, 'cursor');
      expect(uri.host, 'anysphere.cursor-deeplink');
      expect(uri.path, '/mcp/install');
      expect(uri.queryParameters['name'], 'epitaka');

      final config =
          jsonDecode(
                utf8.decode(base64Decode(uri.queryParameters['config']!)),
              )
              as Map<String, dynamic>;
      expect(config, {
        'url': endpoint.url,
        'headers': {'Authorization': 'Bearer s3cret'},
      });
    });

    test('lmstudio link carries the url-encoded base64 server entry', () {
      final link = McpConfigs.lmStudioDeepLink(noToken);
      final uri = Uri.parse(link);

      expect(uri.scheme, 'lmstudio');
      expect(uri.host, 'add_mcp');
      expect(uri.queryParameters['name'], 'epitaka');

      final config =
          jsonDecode(
                utf8.decode(base64Decode(uri.queryParameters['config']!)),
              )
              as Map<String, dynamic>;
      expect(config, {'url': noToken.url});
    });

    test('vscode link encodes name, transport, url and headers', () {
      final link = McpConfigs.vscodeDeepLink(endpoint);
      const prefix = 'vscode:mcp/install?';
      expect(link, startsWith(prefix));

      final config =
          jsonDecode(Uri.decodeComponent(link.substring(prefix.length)))
              as Map<String, dynamic>;
      expect(config, {
        'name': 'epitaka',
        'type': 'http',
        'url': endpoint.url,
        'headers': {'Authorization': 'Bearer s3cret'},
      });
    });

    test('vscode web redirect carries the same config', () {
      final webUri = Uri.parse(McpConfigs.vscodeWebLink(endpoint));
      expect(webUri.host, 'vscode.dev');
      expect(webUri.queryParameters['name'], 'epitaka');

      final config =
          jsonDecode(webUri.queryParameters['config']!)
              as Map<String, dynamic>;
      expect(config['name'], 'epitaka');
      expect(config['type'], 'http');
      expect(config['url'], endpoint.url);
      expect(config['headers'], {'Authorization': 'Bearer s3cret'});
    });
  });

  group('client config entries', () {
    test('claude desktop bridges through mcp-remote with the header', () {
      final entry = McpConfigs.claudeDesktopEntry(endpoint);
      expect(entry['command'], 'npx');
      expect(entry['args'], [
        '-y',
        'mcp-remote',
        endpoint.url,
        '--header',
        'Authorization: Bearer s3cret',
      ]);

      final plain = McpConfigs.claudeDesktopEntry(noToken);
      expect(plain['args'], ['-y', 'mcp-remote', noToken.url]);
    });

    test('gemini cli uses httpUrl and antigravity uses serverUrl', () {
      expect(McpConfigs.geminiCliEntry(endpoint), {
        'httpUrl': endpoint.url,
        'headers': {'Authorization': 'Bearer s3cret'},
      });
      expect(McpConfigs.antigravityEntry(endpoint), {
        'serverUrl': endpoint.url,
        'headers': {'Authorization': 'Bearer s3cret'},
      });
    });

    test('codex toml has the table, url and headers', () {
      final toml = McpConfigs.codexToml(endpoint);
      expect(toml, contains('[mcp_servers.epitaka]'));
      expect(toml, contains('url = "${endpoint.url}"'));
      expect(
        toml,
        contains('http_headers = { Authorization = "Bearer s3cret" }'),
      );
      expect(McpConfigs.codexToml(noToken), isNot(contains('http_headers')));
    });

    test('claude code command includes --header only with a token', () {
      expect(
        McpConfigs.claudeCodeCommand(endpoint),
        'claude mcp add --transport http epitaka '
        'http://127.0.0.1:3847/mcp --header "Authorization: Bearer s3cret"',
      );
      expect(
        McpConfigs.claudeCodeCommand(noToken),
        'claude mcp add --transport http epitaka '
        'http://127.0.0.1:3847/mcp',
      );
    });

    test('gemini cli command includes --scope user and header', () {
      expect(
        McpConfigs.geminiCliCommand(endpoint),
        'gemini mcp add --transport http --scope user '
        '--header "Authorization: Bearer s3cret" epitaka '
        'http://127.0.0.1:3847/mcp',
      );
    });

    test('vs code manual offers the code --add-mcp alternative', () {
      final client = McpClients.byId('vscode');
      final command = McpConfigs.commandFor(client, noToken);
      expect(command, startsWith("code --add-mcp '"));
      final config = jsonDecode(
        command!.substring('code --add-mcp '.length + 1, command.length - 1),
      );
      expect(config['name'], 'epitaka');
      expect(config['type'], 'http');
      expect(config['url'], noToken.url);
    });

    test('web clients get a public-url placeholder', () {
      final chatgpt = McpClients.byId('chatgpt');
      final snippet = McpConfigs.configSnippetFor(chatgpt, endpoint);
      expect(snippet, contains('<public-https-url>/mcp'));
      expect(snippet, isNot(contains(endpoint.url)));
      expect(
        McpConfigs.tunnelInstructions(endpoint),
        contains('Authorization: Bearer'),
      );
    });
  });

  group('mergeJsonConfig', () {
    test('creates the top-level map when the file is empty', () {
      final merged = McpConnectService.mergeJsonConfig(
        '',
        'mcpServers',
        endpoint.serverEntry,
      );
      expect(jsonDecode(merged), {
        'mcpServers': {
          'epitaka': {
            'url': endpoint.url,
            'headers': {'Authorization': 'Bearer s3cret'},
          },
        },
      });
    });

    test('keeps other servers and unrelated top-level keys', () {
      final existing = jsonEncode({
        'mcpServers': {
          'other': {'url': 'http://other/mcp'},
        },
        'inputs': [
          {'id': 'x'},
        ],
      });
      final merged = McpConnectService.mergeJsonConfig(
        existing,
        'mcpServers',
        endpoint.serverEntry,
      );
      final root = jsonDecode(merged) as Map<String, dynamic>;
      final servers = root['mcpServers'] as Map<String, dynamic>;

      expect(servers['other'], {'url': 'http://other/mcp'});
      expect(servers['epitaka'], endpoint.serverEntry);
      expect(root['inputs'], [
        {'id': 'x'},
      ]);
    });

    test('replaces an existing epitaka entry', () {
      final existing = jsonEncode({
        'mcpServers': {
          'epitaka': {'url': 'http://old/mcp'},
        },
      });
      final merged = McpConnectService.mergeJsonConfig(
        existing,
        'mcpServers',
        endpoint.serverEntry,
      );
      final servers =
          (jsonDecode(merged) as Map<String, dynamic>)['mcpServers']
              as Map<String, dynamic>;
      expect(servers['epitaka'], endpoint.serverEntry);
    });

    test('rejects invalid json and non-object roots', () {
      expect(
        () => McpConnectService.mergeJsonConfig(
          '{bad',
          'mcpServers',
          endpoint.serverEntry,
        ),
        throwsFormatException,
      );
      expect(
        () => McpConnectService.mergeJsonConfig(
          '[]',
          'mcpServers',
          endpoint.serverEntry,
        ),
        throwsFormatException,
      );
      expect(
        () => McpConnectService.mergeJsonConfig(
          jsonEncode({'mcpServers': 'nope'}),
          'mcpServers',
          endpoint.serverEntry,
        ),
        throwsFormatException,
      );
    });
  });

  group('mergeCodexToml', () {
    test('appends the table to a non-empty file', () {
      final merged = McpConnectService.mergeCodexToml(
        'model = "gpt-5"\n',
        McpConfigs.codexToml(endpoint),
      );
      expect(merged, startsWith('model = "gpt-5"\n\n[mcp_servers.epitaka]'));
      expect(merged, endsWith('\n'));
    });

    test('writes the table when the file is empty', () {
      final merged = McpConnectService.mergeCodexToml(
        '',
        McpConfigs.codexToml(endpoint),
      );
      expect(merged, '${McpConfigs.codexToml(endpoint)}\n');
    });

    test('replaces only the epitaka table and is idempotent', () {
      const existing = '''
model = "gpt-5"

[mcp_servers.other]
url = "http://other/mcp"

[mcp_servers.epitaka]
url = "http://old/mcp"
http_headers = { Authorization = "Bearer old" }

[profiles.fast]
model = "o4-mini"
''';
      final merged = McpConnectService.mergeCodexToml(
        existing,
        McpConfigs.codexToml(endpoint),
      );

      expect(merged, contains('[mcp_servers.other]'));
      expect(merged, contains('url = "http://other/mcp"'));
      expect(merged, contains('[profiles.fast]'));
      expect(merged, contains('model = "o4-mini"'));
      expect(merged, isNot(contains('http://old/mcp')));
      expect(merged, contains('url = "http://127.0.0.1:3847/mcp"'));
      expect(
        merged,
        contains('http_headers = { Authorization = "Bearer s3cret" }'),
      );

      final again = McpConnectService.mergeCodexToml(
        merged,
        McpConfigs.codexToml(endpoint),
      );
      expect(again, merged);
    });

    test('handles crlf input', () {
      final merged = McpConnectService.mergeCodexToml(
        'model = "gpt-5"\r\n[mcp_servers.epitaka]\r\nurl = "http://old"\r\n',
        McpConfigs.codexToml(noToken),
      );
      expect(merged, isNot(contains('\r')));
      expect(merged, isNot(contains('http://old')));
      expect(merged, contains('url = "http://127.0.0.1:3847/mcp"'));
    });
  });

  group('config paths', () {
    test('claude desktop path per platform', () {
      final claude = McpClients.byId('claudeDesktop');
      expect(
        McpConnectService.configPathFor(
          claude,
          platform: McpHostPlatform.macOS,
          home: '/Users/me',
        ),
        '/Users/me/Library/Application Support/Claude/'
        'claude_desktop_config.json',
      );
      expect(
        McpConnectService.configPathFor(
          claude,
          platform: McpHostPlatform.linux,
          home: '/home/me',
        ),
        '/home/me/.config/Claude/claude_desktop_config.json',
      );
      expect(
        McpConnectService.configPathFor(
          claude,
          platform: McpHostPlatform.windows,
          home: r'C:\Users\me',
        ),
        endsWith('AppData/Roaming/Claude/claude_desktop_config.json'),
      );
    });

    test('codex, gemini cli and antigravity paths', () {
      expect(
        McpConnectService.configPathFor(
          McpClients.byId('codex'),
          platform: McpHostPlatform.linux,
          home: '/home/me',
        ),
        '/home/me/.codex/config.toml',
      );
      expect(
        McpConnectService.configPathFor(
          McpClients.byId('geminiCli'),
          platform: McpHostPlatform.macOS,
          home: '/Users/me',
        ),
        '/Users/me/.gemini/settings.json',
      );
      expect(
        McpConnectService.configPathFor(
          McpClients.byId('antigravity'),
          platform: McpHostPlatform.macOS,
          home: '/Users/me',
        ),
        '/Users/me/.gemini/config/mcp_config.json',
      );
    });

    test('non-file clients have no config path', () {
      for (final id in ['cursor', 'vscode', 'lmstudio', 'chatgpt', 'cline']) {
        expect(
          McpConnectService.configPathFor(
            McpClients.byId(id),
            platform: McpHostPlatform.macOS,
            home: '/Users/me',
          ),
          isNull,
        );
      }
    });
  });

  group('client metadata', () {
    test('every client id is unique and lookup falls back safely', () {
      final ids = McpClients.all.map((c) => c.id).toSet();
      expect(ids.length, McpClients.all.length);
      expect(McpClients.byId('does-not-exist').id, McpClients.all.first.id);
    });

    test('config snippets are valid json or toml for file clients', () {
      for (final client in McpClients.all) {
        final snippet = McpConfigs.configSnippetFor(client, endpoint);
        if (client.id == 'codex') {
          expect(snippet, contains('[mcp_servers.epitaka]'));
        } else if (client.id == 'claudeCode') {
          expect(snippet, startsWith('claude mcp add'));
        } else {
          expect(jsonDecode(snippet), isA<Map<String, dynamic>>());
        }
      }
    });

    test('setup request contains the url and optional header', () {
      final request = McpConfigs.setupRequestFor(
        McpClients.byId('codex'),
        endpoint,
      );
      expect(request, contains(endpoint.url));
      expect(request, contains('Authorization: Bearer s3cret'));
      expect(
        McpConfigs.setupRequestFor(McpClients.byId('codex'), noToken),
        isNot(contains('Authorization')),
      );
    });
  });
}
