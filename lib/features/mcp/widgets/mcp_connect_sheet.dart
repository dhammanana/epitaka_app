/// Bottom sheet that connects ePitaka's local MCP server to an external AI app.
///
/// Clients are kept in a compact dropdown; the selected client expands into a
/// single primary action plus a collapsed manual-setup section. English-only,
/// like the rest of the technical MCP UI.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/platform_info.dart';
import '../epitaka_tool_registry.dart';
import '../mcp_clients.dart';
import '../mcp_connect_service.dart';
import '../mcp_server_provider.dart';

Future<void> showMcpConnectSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const McpConnectSheet(),
  );
}

class McpConnectSheet extends ConsumerStatefulWidget {
  const McpConnectSheet({super.key});

  @override
  ConsumerState<McpConnectSheet> createState() => _McpConnectSheetState();
}

class _McpConnectSheetState extends ConsumerState<McpConnectSheet> {
  late String _selectedId;
  bool _busy = false;
  bool _showToken = false;
  DateTime? _configuredAt;
  McpConnectResult? _result;

  @override
  void initState() {
    super.initState();
    _selectedId = PlatformInfo.isDesktop ? 'claudeDesktop' : 'chatgpt';
    _loadConfigured(_selectedId);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final mcp = ref.watch(mcpServerProvider);
    final client = McpClients.byId(_selectedId);
    final endpoint = McpServerEndpoint(url: mcp.localUrl, token: mcp.token);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.92;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 680, maxHeight: maxHeight),
          child: Material(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppDimensions.radiusSheet),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _dragHandle(colors),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _header(colors),
                        const SizedBox(height: 16),
                        _serverCard(colors, mcp, endpoint),
                        const SizedBox(height: 20),
                        _sectionLabel(colors, 'AI app'),
                        const SizedBox(height: 6),
                        _clientDropdown(colors),
                        const SizedBox(height: 12),
                        _clientDetails(colors, client),
                        const SizedBox(height: 14),
                        _primaryAction(colors, client, endpoint, mcp.running),
                        if (_secondaryActions(client, endpoint).isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: _secondaryActions(client, endpoint),
                          ),
                        ],
                        if (_result != null) ...[
                          const SizedBox(height: 12),
                          _resultBanner(colors, _result!),
                        ],
                        const SizedBox(height: 8),
                        _manualSetup(colors, client, endpoint, mcp.running),
                        const SizedBox(height: 16),
                        Text(
                          'Keep ePitaka open while the AI app is connected. '
                          'Every MCP tool is read-only.',
                          style: AppTypography.labelSmall.copyWith(
                            color: colors.onSurfaceVariant,
                            fontSize: 11,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dragHandle(ColorScheme colors) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 6),
    child: Container(
      width: 36,
      height: 4,
      decoration: BoxDecoration(
        color: colors.outlineVariant,
        borderRadius: BorderRadius.circular(2),
      ),
    ),
  );

  Widget _header(ColorScheme colors) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Connect an AI app',
              style: AppTypography.headlineSmall.copyWith(
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Let Claude, ChatGPT, Cursor and others call ePitaka\'s '
              '${kEpitakaTools.length} Tipitaka tools.',
              style: AppTypography.labelSmall.copyWith(
                color: colors.onSurfaceVariant,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
      IconButton(
        icon: const Icon(Icons.close, size: 20),
        color: colors.onSurfaceVariant,
        tooltip: 'Close',
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
  );

  Widget _serverCard(
    ColorScheme colors,
    McpServerState mcp,
    McpServerEndpoint endpoint,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: mcp.running
                      ? Colors.green
                      : mcp.enabled
                      ? Colors.orange
                      : colors.outline,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  mcp.running
                      ? 'Server running · ${kEpitakaTools.length} tools'
                      : mcp.enabled
                      ? 'Starting the server…'
                      : 'Server is off',
                  style: AppTypography.labelMedium.copyWith(
                    color: colors.onSurface,
                  ),
                ),
              ),
              if (mcp.running)
                IconButton(
                  icon: const Icon(Icons.copy, size: 18),
                  color: colors.onSurfaceVariant,
                  tooltip: 'Copy URL',
                  onPressed: () => _copy(endpoint.url, 'URL copied'),
                ),
            ],
          ),
          const SizedBox(height: 6),
          SelectableText(
            mcp.localUrl,
            style: TextStyle(
              fontSize: 12,
              fontFamily: 'monospace',
              color: colors.onSurfaceVariant,
            ),
          ),
          if (!mcp.running) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: _busy ? null : _startServer,
                icon: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.play_arrow, size: 18),
                label: const Text('Start server'),
              ),
            ),
          ],
          if (mcp.error != null) ...[
            const SizedBox(height: 6),
            Text(
              'Could not start: ${mcp.error}',
              style: AppTypography.labelSmall.copyWith(
                color: colors.error,
                fontSize: 11,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Require access token',
                      style: AppTypography.labelMedium.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      mcp.token.isEmpty
                          ? 'Anyone who can reach the URL can use the tools.'
                          : 'Clients must send Authorization: Bearer …',
                      style: AppTypography.labelSmall.copyWith(
                        color: colors.onSurfaceVariant,
                        fontSize: 11,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: mcp.token.isNotEmpty,
                onChanged: _busy ? null : _toggleToken,
              ),
            ],
          ),
          if (mcp.token.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: SelectableText(
                    _showToken ? mcp.token : _masked(mcp.token),
                    style: TextStyle(
                      fontSize: 12,
                      fontFamily: 'monospace',
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(
                    _showToken ? Icons.visibility_off : Icons.visibility,
                    size: 18,
                  ),
                  color: colors.onSurfaceVariant,
                  tooltip: _showToken ? 'Hide token' : 'Show token',
                  onPressed: () => setState(() => _showToken = !_showToken),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, size: 18),
                  color: colors.onSurfaceVariant,
                  tooltip: 'Regenerate token',
                  onPressed: _busy ? null : _regenerateToken,
                ),
                IconButton(
                  icon: const Icon(Icons.copy, size: 18),
                  color: colors.onSurfaceVariant,
                  tooltip: 'Copy token',
                  onPressed: () => _copy(mcp.token, 'Token copied'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _clientDropdown(ColorScheme colors) => DropdownButtonFormField<String>(
    initialValue: _selectedId,
    isExpanded: true,
    decoration: InputDecoration(
      filled: true,
      fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.3),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    ),
    items: [
      for (final client in McpClients.all)
        DropdownMenuItem(
          value: client.id,
          child: Row(
            children: [
              Icon(
                _iconFor(client.id),
                size: 18,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  client.name,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.labelMedium.copyWith(
                    color: colors.onSurface,
                  ),
                ),
              ),
              _methodBadge(colors, client.method),
            ],
          ),
        ),
    ],
    onChanged: (id) {
      if (id == null) return;
      setState(() {
        _selectedId = id;
        _configuredAt = null;
        _result = null;
      });
      _loadConfigured(id);
    },
  );

  Widget _clientDetails(ColorScheme colors, McpClient client) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: colors.primaryContainer,
                child: Icon(
                  _iconFor(client.id),
                  size: 18,
                  color: colors.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            client.name,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.labelMedium.copyWith(
                              color: colors.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (client.recommended) ...[
                          const SizedBox(width: 6),
                          _pill(colors, 'Recommended'),
                        ],
                      ],
                    ),
                    Text(
                      client.vendor,
                      style: AppTypography.labelSmall.copyWith(
                        color: colors.onSurfaceVariant,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              if (_configuredAt != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle,
                      size: 14,
                      color: Colors.green.shade600,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      'Configured',
                      style: AppTypography.labelSmall.copyWith(
                        color: Colors.green.shade700,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            client.description,
            style: AppTypography.labelSmall.copyWith(
              color: colors.onSurfaceVariant,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          if (client.setupNote != null) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  size: 13,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    client.setupNote!,
                    style: AppTypography.labelSmall.copyWith(
                      color: colors.onSurfaceVariant,
                      fontSize: 11,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (_configuredAt != null) ...[
            const SizedBox(height: 6),
            Text(
              'Last configured ${_relative(_configuredAt!)}. '
              'Reconnect after changing the token or port.',
              style: AppTypography.labelSmall.copyWith(
                color: colors.onSurfaceVariant,
                fontSize: 10,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _primaryAction(
    ColorScheme colors,
    McpClient client,
    McpServerEndpoint endpoint,
    bool running,
  ) {
    final enabled = running && !_busy;
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: enabled ? () => _connect(client, endpoint) : null,
        icon: _busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Icon(_actionIcon(client), size: 18),
        label: Text(_actionLabel(client)),
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 13),
        ),
      ),
    );
  }

  List<Widget> _secondaryActions(
    McpClient client,
    McpServerEndpoint endpoint,
  ) {
    final actions = <Widget>[];
    if (client.method != McpInstallMethod.copy || client.needsPublicUrl) {
      actions.add(
        OutlinedButton.icon(
          onPressed: () => _copy(
            McpConfigs.configSnippetFor(client, endpoint),
            'Config copied',
          ),
          icon: const Icon(Icons.copy, size: 16),
          label: const Text('Copy config'),
        ),
      );
    }
    if (_supportsSetupRequest(client)) {
      actions.add(
        TextButton.icon(
          onPressed: () => _copy(
            McpConfigs.setupRequestFor(client, endpoint),
            'Setup request copied',
          ),
          icon: const Icon(Icons.auto_fix_high, size: 16),
          label: const Text('Copy setup request'),
        ),
      );
    }
    return actions;
  }

  Widget _resultBanner(ColorScheme colors, McpConnectResult result) {
    final accent = result.success ? Colors.green : colors.error;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            result.success ? Icons.check_circle_outline : Icons.info_outline,
            size: 18,
            color: accent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.message,
                  style: AppTypography.labelSmall.copyWith(
                    color: colors.onSurface,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
                if (result.configPath != null) ...[
                  const SizedBox(height: 4),
                  SelectableText(
                    result.configPath!,
                    style: TextStyle(
                      fontSize: 10,
                      fontFamily: 'monospace',
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _manualSetup(
    ColorScheme colors,
    McpClient client,
    McpServerEndpoint endpoint,
    bool running,
  ) {
    final snippet = McpConfigs.configSnippetFor(client, endpoint);
    final command = McpConfigs.commandFor(client, endpoint);
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        title: Text(
          'Manual setup',
          style: AppTypography.labelMedium.copyWith(color: colors.onSurface),
        ),
        subtitle: Text(
          'Paste this into ${client.name} if the button above does not work.',
          style: AppTypography.labelSmall.copyWith(
            color: colors.onSurfaceVariant,
            fontSize: 11,
          ),
        ),
        children: [
          if (!running)
            Text(
              'Start the server first so the URL and token are final.',
              style: AppTypography.labelSmall.copyWith(
                color: colors.onSurfaceVariant,
                fontSize: 11,
              ),
            )
          else ...[
            _codeBox(colors, snippet),
            if (command != null && command != snippet) ...[
              const SizedBox(height: 8),
              _codeBox(colors, command),
            ],
          ],
        ],
      ),
    );
  }

  Widget _codeBox(ColorScheme colors, String text) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
    decoration: BoxDecoration(
      color: colors.surfaceContainerHighest.withValues(alpha: 0.4),
      borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: SelectableText(
            text,
            style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.copy, size: 16),
          color: colors.onSurfaceVariant,
          tooltip: 'Copy',
          onPressed: () => _copy(text, 'Copied'),
        ),
      ],
    ),
  );

  Widget _methodBadge(ColorScheme colors, McpInstallMethod method) {
    final (label, background, foreground) = switch (method) {
      McpInstallMethod.deepLink => (
        'One-click',
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      McpInstallMethod.configFile => (
        'Config file',
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      McpInstallMethod.copy => (
        'Copy',
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
      ),
      child: Text(
        label,
        style: AppTypography.labelSmall.copyWith(
          color: foreground,
          fontSize: 9,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _pill(ColorScheme colors, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      color: colors.primary.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
    ),
    child: Text(
      label,
      style: AppTypography.labelSmall.copyWith(
        color: colors.primary,
        fontSize: 9,
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  Widget _sectionLabel(ColorScheme colors, String text) => Text(
    text,
    style: AppTypography.labelMedium.copyWith(
      color: colors.onSurface,
      fontWeight: FontWeight.w600,
    ),
  );

  // ── Actions ────────────────────────────────────────────────────────────

  Future<void> _startServer() async {
    setState(() => _busy = true);
    try {
      await ref
          .read(mcpServerProvider.notifier)
          .setEnabled(ProviderScope.containerOf(context), true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleToken(bool on) async {
    setState(() => _busy = true);
    try {
      final container = ProviderScope.containerOf(context);
      final notifier = ref.read(mcpServerProvider.notifier);
      if (on) {
        await notifier.regenerateToken(container);
      } else {
        await notifier.clearToken(container);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _regenerateToken() async {
    setState(() => _busy = true);
    try {
      await ref
          .read(mcpServerProvider.notifier)
          .regenerateToken(ProviderScope.containerOf(context));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connect(McpClient client, McpServerEndpoint endpoint) async {
    setState(() {
      _busy = true;
      _result = null;
    });
    final result = await McpConnectService.connect(client, endpoint);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = result;
    });
    if (result.copied) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Copied to clipboard')),
      );
    }
    _loadConfigured(client.id);
  }

  Future<void> _loadConfigured(String clientId) async {
    final at = await McpConnectService.configuredAt(clientId);
    if (!mounted || _selectedId != clientId) return;
    setState(() => _configuredAt = at);
  }

  void _copy(String text, String message) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  // ── Helpers ────────────────────────────────────────────────────────────

  String _actionLabel(McpClient client) {
    switch (client.method) {
      case McpInstallMethod.deepLink:
        return 'Add to ${client.name}';
      case McpInstallMethod.configFile:
        return 'Configure ${client.name}';
      case McpInstallMethod.copy:
        return client.needsPublicUrl
            ? 'Copy tunnel steps'
            : 'Copy config';
    }
  }

  IconData _actionIcon(McpClient client) {
    switch (client.method) {
      case McpInstallMethod.deepLink:
        return Icons.open_in_new;
      case McpInstallMethod.configFile:
        return Icons.description_outlined;
      case McpInstallMethod.copy:
        return Icons.copy_all_outlined;
    }
  }

  bool _supportsSetupRequest(McpClient client) =>
      client.id == 'claudeCode' ||
      client.id == 'codex' ||
      client.id == 'geminiCli' ||
      client.id == 'antigravity';

  String _masked(String token) {
    if (token.length <= 8) return '••••••••';
    return '${token.substring(0, 4)}…${token.substring(token.length - 4)}';
  }

  String _relative(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  IconData _iconFor(String id) {
    switch (id) {
      case 'claudeDesktop':
      case 'claudeCode':
      case 'claudeWeb':
        return Icons.auto_awesome;
      case 'cursor':
        return Icons.near_me_outlined;
      case 'vscode':
        return Icons.code;
      case 'codex':
      case 'chatgpt':
        return Icons.smart_toy_outlined;
      case 'geminiCli':
      case 'antigravity':
        return Icons.auto_awesome_mosaic_outlined;
      case 'lmstudio':
        return Icons.science_outlined;
      case 'cline':
        return Icons.account_tree_outlined;
      case 'cherryStudio':
        return Icons.local_florist_outlined;
      case 'librechat':
        return Icons.forum_outlined;
      default:
        return Icons.hub_outlined;
    }
  }
}
