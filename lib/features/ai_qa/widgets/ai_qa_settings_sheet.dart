library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_localizations.dart';
import '../../mcp/mcp_server_provider.dart';
import '../../mcp/widgets/mcp_connect_sheet.dart';
import '../../shared/models/ai_provider.dart';
import '../../shared/services/ai_model_service.dart';
import '../../shared/services/gemini_text_models.dart';
import '../providers/ai_qa_settings_provider.dart';
import '../providers/ai_usage_provider.dart';
import '../services/answer_fallbacks.dart';
import 'mention_index_build_dialog.dart';

/// Show the AI Q&A settings bottom sheet.
void showAiQaSettingsSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => const _AiQaSettingsSheet(),
  );
}

class _AiQaSettingsSheet extends ConsumerStatefulWidget {
  const _AiQaSettingsSheet();

  @override
  ConsumerState<_AiQaSettingsSheet> createState() => _AiQaSettingsSheetState();
}

class _AiQaSettingsSheetState extends ConsumerState<_AiQaSettingsSheet> {
  late TextEditingController _apiKeyController;
  late TextEditingController _toolModelController;
  late TextEditingController _answerModelController;
  late TextEditingController _baseUrlController;
  late TextEditingController _systemPromptController;
  late TextEditingController _maxResultCharsController;
  late TextEditingController _answerMaxTokensController;
  late TextEditingController _maxQueriesController;
  bool _obscureKey = true;
  bool _saving = false;

  // Model fetching
  bool _loadingModels = false;
  List<String> _availableModels = [];

  /// Models the provider reports as completely free (OpenRouter only).
  List<String> _freeModels = [];
  String? _modelsError;

  /// Last API key that was successfully validated against the provider.
  String _lastValidatedKey = '';

  /// Whether the currently-typed key passed validation (models loaded).
  bool _keyIsValid = false;

  /// Whether the currently-typed key failed validation.
  bool _keyCheckFailed = false;

  late final FocusNode _apiKeyFocusNode;
  late AiProvider _selectedProvider;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(aiQaSettingsProvider);
    _apiKeyController = TextEditingController(text: settings.apiKey);
    _toolModelController = TextEditingController(text: settings.toolModel);
    _answerModelController = TextEditingController(text: settings.answerModel);
    _baseUrlController = TextEditingController(text: settings.baseUrl);
    _systemPromptController = TextEditingController(
      text: settings.customSystemPrompt,
    );
    _maxResultCharsController = TextEditingController(
      text: settings.maxToolResultChars > 0
          ? settings.maxToolResultChars.toString()
          : '',
    );
    _answerMaxTokensController = TextEditingController(
      text: settings.answerMaxTokens.toString(),
    );
    _maxQueriesController = TextEditingController(
      text: settings.maxQueriesPerChat.toString(),
    );
    _selectedProvider = settings.provider;
    _toolModelController.addListener(_onModelTextChanged);
    _answerModelController.addListener(_onModelTextChanged);
    // Prefill the base URL for providers without a fixed endpoint so the
    // field is never empty when opened (and the fetch works out of the
    // box). Gemini/Claude endpoints are hardcoded, left untouched.
    if (!settings.provider.hasFixedEndpoint &&
        _baseUrlController.text.trim().isEmpty) {
      _baseUrlController.text = settings.provider.defaultBaseUrl;
    }
    _apiKeyFocusNode = FocusNode()..addListener(_onApiKeyFocusChanged);
  }

  void _onModelTextChanged() {
    if (mounted) setState(() {});
  }

  List<String> _previewFallbacks() {
    final answer = _answerModelController.text.trim();
    if (answer.isEmpty) return const [];
    final tool = _toolModelController.text.trim();
    if (_availableModels.isNotEmpty) {
      return resolveAnswerFallbacks(
        answerModel: answer,
        toolModel: tool,
        availableModels: _availableModels,
      );
    }
    final saved = ref.read(aiQaSettingsProvider);
    if (answer == saved.answerModel.trim() &&
        tool == saved.toolModel.trim() &&
        saved.answerFallbacks.isNotEmpty) {
      return saved.answerFallbacks;
    }
    return resolveAnswerFallbacks(
      answerModel: answer,
      toolModel: tool,
      availableModels: const [],
    );
  }

  @override
  void dispose() {
    _toolModelController.removeListener(_onModelTextChanged);
    _answerModelController.removeListener(_onModelTextChanged);
    _apiKeyController.dispose();
    _toolModelController.dispose();
    _answerModelController.dispose();
    _baseUrlController.dispose();
    _systemPromptController.dispose();
    _maxResultCharsController.dispose();
    _answerMaxTokensController.dispose();
    _maxQueriesController.dispose();
    _apiKeyFocusNode.dispose();
    super.dispose();
  }

  /// Validates the current API key by fetching the model list from the
  /// provider. Persists the key first so a valid key survives even if the
  /// user closes the sheet without tapping Save.
  Future<void> _fetchModels() async {
    if (_loadingModels || !mounted) return;
    final key = _apiKeyController.text.trim();
    if (key.isEmpty) return;

    setState(() {
      _loadingModels = true;
      _modelsError = null;
      _keyIsValid = false;
      _keyCheckFailed = false;
    });

    await ref.read(aiQaSettingsProvider.notifier).setApiKey(key);

    final result = await AiModelService.fetchModels(
      provider: _selectedProvider,
      apiKey: key,
      baseUrl: _baseUrlController.text.trim(),
    );

    if (!mounted) return;
    setState(() {
      _loadingModels = false;
      _lastValidatedKey = key;
      if (result.isSuccess) {
        _availableModels = result.models;
        _freeModels = result.freeModels;
        _keyIsValid = true;
        _keyCheckFailed = false;
        _autoFillModelFieldsIfEmpty();
      } else {
        _modelsError = result.error;
        _keyIsValid = false;
        _keyCheckFailed = true;
      }
    });
  }

  /// Called when the API key field loses focus: validate the key (and load
  /// models) automatically if it changed and is non-empty.
  void _onApiKeyFocusChanged() {
    if (!mounted) return;
    if (!_apiKeyFocusNode.hasFocus) {
      _validateApiKey();
    }
  }

  /// Validate the key on submit or focus-loss — skip if unchanged/empty.
  Future<void> _validateApiKey() async {
    if (!mounted) return;
    final key = _apiKeyController.text.trim();
    if (key.isEmpty || key == _lastValidatedKey) return;
    await _fetchModels();
  }

  /// Reload the text fields from the (possibly just-switched) provider
  /// settings: api key, base URL and models now show the selected
  /// provider's own saved values. Validation state is reset because the
  /// key belongs to a different provider.
  void _refreshControllersFromSettings() {
    final settings = ref.read(aiQaSettingsProvider);
    _apiKeyController.text = settings.apiKey;
    _baseUrlController.text = settings.baseUrl.isNotEmpty
        ? settings.baseUrl
        : (settings.provider.hasFixedEndpoint
              ? ''
              : settings.provider.defaultBaseUrl);
    _toolModelController.text = settings.toolModel;
    _answerModelController.text = settings.answerModel;
    _availableModels = [];
    _freeModels = [];
    _modelsError = null;
    _lastValidatedKey = '';
    _keyIsValid = false;
    _keyCheckFailed = false;
  }

  /// If the tool/answer model fields are empty or no longer in the fetched
  /// list, pick sensible defaults from the models we just loaded.
  void _autoFillModelFieldsIfEmpty() {
    if (_availableModels.isEmpty) return;

    if (_selectedProvider == AiProvider.openrouter) {
      _autoFillOpenRouterModels();
      return;
    }

    // Gemini / OpenAI: pick the best text model via [pickBestGeminiToolModel]
    // / [pickBestGeminiAnswerModel] so specialized audio/video/image models
    // (e.g. gemini-3.8-flash-tts) are never auto-filled into text fields,
    // whatever Google releases next. Non-Gemini providers keep the old
    // newest-first heuristic.
    final tool = _toolModelController.text.trim();
    if (tool.isEmpty || !_availableModels.contains(tool)) {
      final best = _selectedProvider == AiProvider.gemini
          ? pickBestGeminiToolModel(_availableModels)
          : null;
      if (best != null) {
        _toolModelController.text = best;
      } else {
        final flashLite = _availableModels
            .where((m) => m.toLowerCase().contains('flash-lite'))
            .toList();
        final fallback = flashLite.isNotEmpty
            ? flashLite.first
            : _availableModels.first;
        _toolModelController.text = fallback;
      }
    }

    final answer = _answerModelController.text.trim();
    if (answer.isEmpty || !_availableModels.contains(answer)) {
      final best = _selectedProvider == AiProvider.gemini
          ? pickBestGeminiAnswerModel(_availableModels)
          : null;
      if (best != null) {
        _answerModelController.text = best;
      } else {
        final flash = _availableModels
            .where(
              (m) =>
                  m.toLowerCase().contains('flash') &&
                  !m.toLowerCase().contains('lite'),
            )
            .toList();
        final fallback = flash.isNotEmpty
            ? flash.first
            : _availableModels.first;
        _answerModelController.text = fallback;
      }
    }
  }

  /// Auto-pick free OpenRouter models (never hardcoded — free detection comes
  /// from the API's pricing data). Prefers a fast/cheap model for tool
  /// orchestration and a more capable one for the final answer.
  void _autoFillOpenRouterModels() {
    // Prefer free models when the provider reports any; otherwise fall back
    // to the full list (e.g. a key with only paid models).
    final pool = _freeModels.isNotEmpty ? _freeModels : _availableModels;

    bool looksFast(String id) {
      final lower = id.toLowerCase();
      return lower.contains('flash') ||
          lower.contains('lite') ||
          lower.contains('mini') ||
          lower.contains('small') ||
          lower.contains('haiku') ||
          lower.contains('nano');
    }

    bool looksCapable(String id) {
      final lower = id.toLowerCase();
      return lower.contains('pro') ||
          lower.contains('maverick') ||
          lower.contains('thinking') ||
          lower.contains('sonnet') ||
          lower.contains('opus') ||
          lower.contains('r1') ||
          lower.contains('flash') ||
          lower.contains('3.5') ||
          lower.contains('4.0') ||
          lower.contains('v3');
    }

    final tool = _toolModelController.text.trim();
    if (tool.isEmpty || !_availableModels.contains(tool)) {
      final fast = pool.where(looksFast).toList();
      _toolModelController.text = fast.isNotEmpty ? fast.first : pool.first;
    }

    final answer = _answerModelController.text.trim();
    if (answer.isEmpty || !_availableModels.contains(answer)) {
      final capable = pool.where(looksCapable).toList();
      final fallback = capable.isNotEmpty ? capable.first : pool.first;
      // Don't use the same model for both roles if we can help it.
      _answerModelController.text =
          fallback == _toolModelController.text && pool.length > 1
          ? pool.firstWhere(
              (m) => m != _toolModelController.text,
              orElse: () => fallback,
            )
          : fallback;
    }
  }

  Future<void> _save() async {
    final loc = AppLocalizations.of(context);
    setState(() => _saving = true);
    try {
      final notifier = ref.read(aiQaSettingsProvider.notifier);
      await notifier.setApiKey(_apiKeyController.text.trim());
      await notifier.setProvider(_selectedProvider);
      await notifier.setBaseUrl(_baseUrlController.text.trim());
      final toolText = _toolModelController.text.trim();
      final answerText = _answerModelController.text.trim();
      await notifier.setToolModel(toolText);
      await notifier.setAnswerModel(answerText);
      await notifier.setAnswerFallbacks(
        resolveAnswerFallbacks(
          answerModel: answerText,
          toolModel: toolText,
          availableModels: _availableModels,
        ),
      );
      await notifier.setCustomSystemPrompt(_systemPromptController.text.trim());
      final maxCharsText = _maxResultCharsController.text.trim();
      final maxChars = maxCharsText.isEmpty
          ? 0
          : int.tryParse(maxCharsText) ?? 0;
      await notifier.setMaxToolResultChars(maxChars);
      final answerTokensText = _answerMaxTokensController.text.trim();
      final answerTokens = int.tryParse(answerTokensText) ?? 64000;
      await notifier.setAnswerMaxTokens(answerTokens);
      final maxQueriesText = _maxQueriesController.text.trim();
      final maxQueries = int.tryParse(maxQueriesText) ?? 8;
      await notifier.setMaxQueriesPerChat(maxQueries);
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(loc.aiSettingsSaved),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(loc.failedToSave(e.toString())),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context);

    return DraggableScrollableSheet(
      // Don't fill the whole screen (see dictionary_sheet.dart): with the
      // default `expand: true` the sheet's scrollable covers the full
      // screen and swallows taps above the sheet, so tapping outside can
      // no longer dismiss the modal. `expand: false` keeps the top space
      // as the dismissible modal barrier.
      expand: false,
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (ctx, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppDimensions.radiusSheet),
            ),
          ),
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.all(AppDimensions.md),
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          colors.primary,
                          colors.primary.withValues(alpha: 0.7),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.question_answer,
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    loc.vimamsaSettings,
                    style: AppTypography.headlineSmall.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.bold,
                      fontSize: 20,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Status indicator (reflects live validation state)
              _buildStatusCard(colors),
              const SizedBox(height: 20),

              // ── Provider ─────────────────────────────────────────
              _sectionLabel(colors, loc.aiProvider),
              const SizedBox(height: 6),
              DropdownButtonFormField<AiProvider>(
                initialValue: _selectedProvider,
                items: AiProvider.values
                    .map(
                      (p) => DropdownMenuItem(
                        value: p,
                        child: Text(p.displayName),
                      ),
                    )
                    .toList(),
                onChanged: (value) async {
                  if (value != null && value != _selectedProvider) {
                    // Stash the current fields under the old provider,
                    // then restore the newly-selected provider's saved
                    // key/URL/models (anx-reader per-provider history).
                    final notifier = ref.read(aiQaSettingsProvider.notifier);
                    final current = ref.read(aiQaSettingsProvider);
                    await notifier.updateAll(
                      current.copyWith(
                        provider: _selectedProvider,
                        apiKey: _apiKeyController.text.trim(),
                        baseUrl: _baseUrlController.text.trim(),
                        toolModel: _toolModelController.text.trim(),
                        answerModel: _answerModelController.text.trim(),
                      ),
                    );
                    await notifier.setProvider(value);
                    if (!mounted) return;
                    setState(() {
                      _selectedProvider = value;
                      _refreshControllersFromSettings();
                    });
                  }
                },
                decoration: _inputDecoration(colors),
                style: TextStyle(color: colors.onSurface, fontSize: 14),
                dropdownColor: colors.surface,
              ),
              const SizedBox(height: 20),

              // ── API Key ─────────────────────────────────────────
              _sectionLabel(colors, loc.apiKey),
              const SizedBox(height: 6),
              TextField(
                controller: _apiKeyController,
                focusNode: _apiKeyFocusNode,
                obscureText: _obscureKey,
                maxLines: 1,
                style: TextStyle(color: colors.onSurface, fontSize: 14),
                onChanged: (_) {
                  setState(() {
                    _keyIsValid = false;
                    _keyCheckFailed = false;
                    _modelsError = null;
                    _availableModels = [];
                    _freeModels = [];
                  });
                },
                onSubmitted: (_) => _validateApiKey(),
                decoration: InputDecoration(
                  hintText: switch (_selectedProvider) {
                    AiProvider.gemini => 'AIza...',
                    AiProvider.openrouter => 'sk-or-...',
                    AiProvider.openai => 'sk-...',
                    AiProvider.claude => 'sk-ant-...',
                    AiProvider.deepseek => 'sk-...',
                  },
                  hintStyle: TextStyle(
                    color: colors.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                  filled: true,
                  fillColor: colors.surfaceContainerHighest.withValues(
                    alpha: 0.3,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
                    borderSide: BorderSide(color: colors.outlineVariant),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: Icon(
                          _obscureKey ? Icons.visibility_off : Icons.visibility,
                          size: 18,
                        ),
                        onPressed: () =>
                            setState(() => _obscureKey = !_obscureKey),
                      ),
                      if (_apiKeyController.text.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _apiKeyController.clear();
                            _lastValidatedKey = '';
                            _keyIsValid = false;
                            _keyCheckFailed = false;
                            _modelsError = null;
                            _availableModels = [];
                            _freeModels = [];
                            ref
                                .read(aiQaSettingsProvider.notifier)
                                .clearApiKey();
                            setState(() {});
                          },
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),

              // ── Beginner guide: get a free API key ──────────────
              if (_selectedProvider == AiProvider.gemini ||
                  _selectedProvider == AiProvider.openrouter)
                _buildProviderGuide(colors),
              const SizedBox(height: 20),

              // ── Help links ───────────────────────────────────────
              _HelpLinks(provider: _selectedProvider),
              const SizedBox(height: 20),

              // ── Base URL (providers without a fixed endpoint) ──
              if (!_selectedProvider.hasFixedEndpoint) ...[
                _sectionLabel(colors, loc.baseUrl),
                const SizedBox(height: 6),
                TextField(
                  controller: _baseUrlController,
                  maxLines: 1,
                  style: TextStyle(color: colors.onSurface, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: _selectedProvider.defaultBaseUrl,
                    hintStyle: TextStyle(
                      color: colors.onSurfaceVariant.withValues(alpha: 0.5),
                    ),
                    filled: true,
                    fillColor: colors.surfaceContainerHighest.withValues(
                      alpha: 0.3,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusSm,
                      ),
                      borderSide: BorderSide(color: colors.outlineVariant),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  loc.baseUrlExamples,
                  style: AppTypography.labelSmall.copyWith(
                    color: colors.onSurfaceVariant.withValues(alpha: 0.6),
                    fontSize: 10,
                  ),
                ),
                const SizedBox(height: 20),
              ],

              // ── Fetch Models (also validates the key) ───────────
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _apiKeyController.text.trim().isEmpty
                      ? null
                      : _fetchModels,
                  icon: _loadingModels
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.cloud_download_outlined, size: 18),
                  label: Text(
                    _loadingModels
                        ? loc.checkingKeyLoadingModels
                        : loc.checkKeyLoadModels,
                  ),
                ),
              ),
              if (_modelsError != null) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline, size: 14, color: colors.error),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _modelsError!,
                          style: AppTypography.labelSmall.copyWith(
                            color: colors.error,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (_availableModels.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  loc.modelsFound(_availableModels.length),
                  style: AppTypography.labelSmall.copyWith(
                    color: Colors.green[600],
                    fontSize: 11,
                  ),
                ),
              ],
              const SizedBox(height: 20),

              // ── Tool Model ──────────────────────────────────────
              _sectionLabel(colors, loc.toolModelLabel),
              const SizedBox(height: 6),
              _buildModelField(
                controller: _toolModelController,
                colors: colors,
                hintText: _selectedProvider == AiProvider.openrouter
                    ? 'google/gemini-2.5-flash-lite:free'
                    : 'gemini-flash-lite-latest',
              ),
              const SizedBox(height: 4),
              Text(
                loc.toolModelHint,
                style: AppTypography.labelSmall.copyWith(
                  color: colors.onSurfaceVariant.withValues(alpha: 0.6),
                  fontSize: 10,
                ),
              ),
              const SizedBox(height: 20),

              // ── Answer Model ────────────────────────────────────
              _sectionLabel(colors, loc.answerModelLabel),
              const SizedBox(height: 6),
              _buildModelField(
                controller: _answerModelController,
                colors: colors,
                hintText: _selectedProvider == AiProvider.openrouter
                    ? 'meta-llama/llama-4-maverick:free'
                    : 'gemini-flash-latest',
              ),
              const SizedBox(height: 4),
              Text(
                loc.answerModelHint,
                style: AppTypography.labelSmall.copyWith(
                  color: colors.onSurfaceVariant.withValues(alpha: 0.6),
                  fontSize: 10,
                ),
              ),
              const SizedBox(height: 8),
              _buildFallbackChainCard(colors),
              const SizedBox(height: 20),

              // ── Max Tool Result Chars ──────────────────────────
              Row(
                children: [
                  Icon(Icons.text_snippet, size: 16, color: colors.primary),
                  const SizedBox(width: 6),
                  Text(
                    loc.maxCharsPerToolResult,
                    style: AppTypography.labelMedium.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _maxResultCharsController,
                maxLines: 1,
                keyboardType: TextInputType.number,
                style: TextStyle(color: colors.onSurface, fontSize: 14),
                decoration: InputDecoration(
                  hintText: loc.zeroNoTruncation,
                  hintStyle: TextStyle(
                    color: colors.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                  filled: true,
                  fillColor: colors.surfaceContainerHighest.withValues(
                    alpha: 0.3,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
                    borderSide: BorderSide(color: colors.outlineVariant),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                loc.maxCharsPerToolResultDesc,
                style: AppTypography.labelSmall.copyWith(
                  color: colors.onSurfaceVariant.withValues(alpha: 0.6),
                  fontSize: 10,
                ),
              ),
              const SizedBox(height: 20),

              // ── Answer Max Tokens ────────────────────────────────
              Row(
                children: [
                  Icon(Icons.token, size: 16, color: colors.primary),
                  const SizedBox(width: 6),
                  Text(
                    loc.answerMaxOutputTokens,
                    style: AppTypography.labelMedium.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _answerMaxTokensController,
                maxLines: 1,
                keyboardType: TextInputType.number,
                style: TextStyle(color: colors.onSurface, fontSize: 14),
                decoration: InputDecoration(
                  hintText: '64000',
                  hintStyle: TextStyle(
                    color: colors.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                  filled: true,
                  fillColor: colors.surfaceContainerHighest.withValues(
                    alpha: 0.3,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
                    borderSide: BorderSide(color: colors.outlineVariant),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                loc.answerMaxOutputTokensDesc,
                style: AppTypography.labelSmall.copyWith(
                  color: colors.onSurfaceVariant.withValues(alpha: 0.6),
                  fontSize: 10,
                ),
              ),
              const SizedBox(height: 20),

              // ── Max Queries Per Chat ─────────────────────────────
              Row(
                children: [
                  Icon(Icons.forum, size: 16, color: colors.primary),
                  const SizedBox(width: 6),
                  Text(
                    loc.maxQueriesPerChat,
                    style: AppTypography.labelMedium.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _maxQueriesController,
                maxLines: 1,
                keyboardType: TextInputType.number,
                style: TextStyle(color: colors.onSurface, fontSize: 14),
                decoration: InputDecoration(
                  hintText: '8',
                  hintStyle: TextStyle(
                    color: colors.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                  filled: true,
                  fillColor: colors.surfaceContainerHighest.withValues(
                    alpha: 0.3,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
                    borderSide: BorderSide(color: colors.outlineVariant),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                loc.maxQueriesPerChatDesc,
                style: AppTypography.labelSmall.copyWith(
                  color: colors.onSurfaceVariant.withValues(alpha: 0.6),
                  fontSize: 10,
                ),
              ),
              const SizedBox(height: 20),

              // ── Custom System Prompt ────────────────────────────
              Row(
                children: [
                  Icon(Icons.psychology, size: 16, color: colors.primary),
                  const SizedBox(width: 6),
                  Text(
                    loc.customSystemPrompt,
                    style: AppTypography.labelMedium.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _systemPromptController,
                maxLines: 8,
                style: TextStyle(
                  color: colors.onSurface,
                  fontSize: 13,
                  fontFamily: 'monospace',
                ),
                decoration: InputDecoration(
                  hintText: loc.customSystemPromptHint,
                  hintStyle: TextStyle(
                    color: colors.onSurfaceVariant.withValues(alpha: 0.4),
                    fontSize: 12,
                  ),
                  filled: true,
                  fillColor: colors.surfaceContainerHighest.withValues(
                    alpha: 0.3,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
                    borderSide: BorderSide(color: colors.outlineVariant),
                  ),
                  contentPadding: const EdgeInsets.all(14),
                ),
              ),
              const SizedBox(height: 20),

              // ── Save Button ─────────────────────────────────────
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check, size: 20),
                  label: Text(_saving ? loc.saving : loc.saveSettings),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // ── Connect external AI apps (MCP) ──────────────────
              _McpConnectEntry(colors: colors),
              const SizedBox(height: 16),

              // ── Rebuild Suggestion Index ────────────────────────
              const Divider(height: 1),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(Icons.refresh, size: 16, color: colors.primary),
                  const SizedBox(width: 6),
                  Text(
                    loc.suggestionIndex,
                    style: AppTypography.labelMedium.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                loc.suggestionIndexDesc,
                style: AppTypography.labelSmall.copyWith(
                  color: colors.onSurfaceVariant.withValues(alpha: 0.6),
                  fontSize: 10,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _rebuildIndex(context),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: Text(loc.rebuildSuggestionIndex),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: BorderSide(
                      color: colors.primary.withValues(alpha: 0.3),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // ── AI usage (estimated) ────────────────────────────
              const Divider(height: 1),
              const SizedBox(height: 16),
              _AiUsageSection(colors: colors),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }

  /// Status banner that reflects the live validation state of the API key
  /// field (empty / typed / checking / valid / failed).
  Widget _buildStatusCard(ColorScheme colors) {
    final loc = AppLocalizations.of(context);
    final hasKey = _apiKeyController.text.trim().isNotEmpty;

    final IconData icon;
    final Color color;
    final String text;

    if (!hasKey) {
      icon = Icons.warning_amber;
      color = Colors.orange[700]!;
      text = switch (_selectedProvider) {
        AiProvider.gemini => loc.apiKeyRequiredGemini,
        AiProvider.openrouter => loc.apiKeyRequiredOpenRouter,
        AiProvider.openai ||
        AiProvider.claude ||
        AiProvider.deepseek => loc.apiKeyRequired,
      };
    } else if (_loadingModels) {
      icon = Icons.sync;
      color = Colors.blue[700]!;
      text = loc.checkingApiKey;
    } else if (_keyCheckFailed) {
      icon = Icons.error_outline;
      color = Colors.red[700]!;
      text = loc.apiKeyRejected;
    } else if (_keyIsValid) {
      icon = Icons.check_circle;
      color = Colors.green[700]!;
      text = _availableModels.isNotEmpty
          ? loc.apiKeyValidModels(_availableModels.length)
          : loc.apiKeyValid;
    } else {
      icon = Icons.info_outline;
      color = Colors.blue[700]!;
      text = loc.keyEnteredVerify;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: AppTypography.labelSmall.copyWith(
                color: color,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Shows the saved answer-model attempt order: primary first, then the
  /// two automatic fallbacks (lower flash version + flash-lite). Recomputed
  /// live as the user edits the model fields; persisted on Save.
  Widget _buildFallbackChainCard(ColorScheme colors) {
    final loc = AppLocalizations.of(context);
    final answer = _answerModelController.text.trim();
    final fallbacks = _previewFallbacks();
    final chain = [if (answer.isNotEmpty) answer, ...fallbacks];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.low_priority, size: 16, color: colors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  loc.answerFallbackTitle,
                  style: AppTypography.labelMedium.copyWith(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            loc.answerFallbackDesc,
            style: AppTypography.labelSmall.copyWith(
              color: colors.onSurfaceVariant.withValues(alpha: 0.7),
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 8),
          if (chain.isEmpty)
            Text(
              loc.answerFallbackEmpty,
              style: AppTypography.labelSmall.copyWith(
                color: colors.onSurfaceVariant.withValues(alpha: 0.7),
                fontSize: 11,
              ),
            )
          else
            for (var i = 0; i < chain.length; i++)
              Padding(
                padding: EdgeInsets.only(bottom: i == chain.length - 1 ? 0 : 6),
                child: Row(
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: i == 0
                            ? colors.primary
                            : colors.primary.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: i == 0 ? colors.onPrimary : colors.primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        chain[i],
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurface,
                          fontFamily: 'monospace',
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      i == 0
                          ? loc.answerFallbackPrimary
                          : loc.answerFallbackBackup,
                      style: AppTypography.labelSmall.copyWith(
                        color: colors.onSurfaceVariant.withValues(alpha: 0.7),
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  /// Step-by-step card that walks a non-technical user through getting a
  /// free API key for the selected provider and pasting it back here.
  Widget _buildProviderGuide(ColorScheme colors) {
    final loc = AppLocalizations.of(context);
    final isGemini = _selectedProvider == AiProvider.gemini;
    final title = isGemini ? loc.getFreeGeminiKey : loc.getFreeOpenRouterKey;
    final intro = isGemini ? loc.geminiFree4Steps : loc.openRouterFree4Steps;
    final steps = isGemini
        ? [loc.guideStep1, loc.guideStep2, loc.guideStep3, loc.guideStep4]
        : [
            loc.openRouterStep1,
            loc.openRouterStep2,
            loc.openRouterStep3,
            loc.openRouterStep4,
          ];
    final footer = isGemini ? loc.noCreditCard : loc.openRouterFreeNote;
    return Container(
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(color: colors.primary.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      colors.primary,
                      colors.primary.withValues(alpha: 0.7),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.key, size: 16, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.labelMedium.copyWith(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            intro,
            style: AppTypography.labelSmall.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < steps.length; i++)
            _guideStep(colors, '${i + 1}', steps[i]),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () =>
                  _openUrl(context, _selectedProvider.apiKeyCreationUrl),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: Text(title),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            footer,
            style: AppTypography.labelSmall.copyWith(
              color: colors.onSurfaceVariant.withValues(alpha: 0.8),
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _guideStep(ColorScheme colors, String num, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                num,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: colors.primary,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: AppTypography.labelSmall.copyWith(
                color: colors.onSurface,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openUrl(BuildContext context, String urlString) async {
    final loc = AppLocalizations.of(context);
    final uri = Uri.tryParse(urlString);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(loc.couldNotOpenLink),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Widget _sectionLabel(ColorScheme colors, String label) {
    return Text(
      label,
      style: AppTypography.labelMedium.copyWith(
        color: colors.onSurface,
        fontWeight: FontWeight.w600,
        fontSize: 13,
      ),
    );
  }

  InputDecoration _inputDecoration(ColorScheme colors, {String hintText = ''}) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(
        color: colors.onSurfaceVariant.withValues(alpha: 0.5),
        fontSize: 14,
      ),
      filled: true,
      fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.3),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    );
  }

  Widget _buildModelField({
    required TextEditingController controller,
    required ColorScheme colors,
    String hintText = '',
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: controller,
          maxLines: 1,
          style: TextStyle(color: colors.onSurface, fontSize: 14),
          decoration: _inputDecoration(colors, hintText: hintText),
        ),
        if (_availableModels.isNotEmpty) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 32,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: _availableModels.take(15).map((model) {
                final isSelected = controller.text == model;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ActionChip(
                    label: Text(
                      model,
                      style: TextStyle(
                        fontSize: 11,
                        color: isSelected ? colors.onPrimary : colors.onSurface,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    onPressed: () {
                      controller.text = model;
                      controller.selection = TextSelection.fromPosition(
                        TextPosition(offset: controller.text.length),
                      );
                      setState(() {});
                    },
                    backgroundColor: isSelected
                        ? colors.primary
                        : colors.surfaceContainerHighest,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _rebuildIndex(BuildContext context) async {
    final count = await showMentionIndexBuildDialog(context);
    debugPrint('[SETTINGS] Mention index rebuild: $count entries');
  }
}

/// Widget that shows clickable help links for getting API keys.
class _HelpLinks extends StatelessWidget {
  final AiProvider provider;

  const _HelpLinks({required this.provider});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _LinkTile(
          icon: Icons.info_outline,
          label: provider.helpLabel,
          url: provider.helpUrl,
          color: colors.primary,
          iconColor: colors.primary.withValues(alpha: 0.8),
        ),
        ...provider.additionalHelps.map(
          (help) => _LinkTile(
            icon: Icons.link,
            label: help.label,
            url: help.url,
            color: colors.onSurfaceVariant,
            iconColor: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _LinkTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String url;
  final Color color;
  final Color iconColor;

  const _LinkTile({
    required this.icon,
    required this.label,
    required this.url,
    required this.color,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _openUrl(context, url),
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            SizedBox(width: 14, child: Icon(icon, size: 14, color: iconColor)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                style: AppTypography.labelSmall.copyWith(
                  color: color,
                  decoration: TextDecoration.underline,
                  fontSize: 11,
                ),
              ),
            ),
            Icon(
              Icons.open_in_new,
              size: 12,
              color: color.withValues(alpha: 0.5),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openUrl(BuildContext context, String urlString) async {
    final loc = AppLocalizations.of(context);
    final uri = Uri.tryParse(urlString);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(loc.couldNotOpen(urlString)),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }
}

/// Entry point to the MCP connect sheet. Shared by Vīmaṃsā and Gavesanā
/// because both open this settings sheet.
class _McpConnectEntry extends ConsumerWidget {
  final ColorScheme colors;

  const _McpConnectEntry({required this.colors});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mcp = ref.watch(mcpServerProvider);
    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        onTap: () => showMcpConnectSheet(context),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.hub_outlined, size: 20, color: colors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Use ePitaka in Claude, ChatGPT, Gemini…',
                      style: AppTypography.labelMedium.copyWith(
                        color: colors.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Connect an AI app to the same Tipitaka tools (MCP)',
                      style: AppTypography.labelSmall.copyWith(
                        color: colors.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: mcp.running
                      ? Colors.green
                      : mcp.enabled
                      ? Colors.orange
                      : colors.outline,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right,
                size: 20,
                color: colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Running token/cost summary for AI calls. Values come from the usage ledger;
/// prices are approximate published list prices, so the section is labelled
/// estimated.
class _AiUsageSection extends ConsumerWidget {
  final ColorScheme colors;

  const _AiUsageSection({required this.colors});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usage = ref.watch(aiUsageProvider);
    final tokens = NumberFormat.decimalPattern();

    String formatCost(double cost) {
      if (cost <= 0) return '\$0.00';
      if (cost < 0.01) return '\$${cost.toStringAsFixed(4)}';
      return '\$${cost.toStringAsFixed(2)}';
    }

    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: AppTypography.labelSmall.copyWith(
                color: colors.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
          ),
          Text(
            value,
            style: AppTypography.labelMedium.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );

    final providerEntries = usage.byProvider.entries.toList()
      ..sort((a, b) => b.value.calls.compareTo(a.value.calls));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.insights_outlined, size: 16, color: colors.primary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'AI usage (estimated)',
                style: AppTypography.labelMedium.copyWith(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (usage.calls > 0)
              TextButton(
                onPressed: () => _confirmReset(context, ref),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: const Text('Reset'),
              ),
          ],
        ),
        const SizedBox(height: 6),
        if (usage.calls == 0)
          Text(
            'No AI calls recorded yet.',
            style: AppTypography.labelSmall.copyWith(
              color: colors.onSurfaceVariant.withValues(alpha: 0.7),
              fontSize: 11,
            ),
          )
        else ...[
          Text(
            'Tokens reported by providers, or estimated from the answer text '
            'when a provider does not report usage.',
            style: AppTypography.labelSmall.copyWith(
              color: colors.onSurfaceVariant.withValues(alpha: 0.6),
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
            ),
            child: Column(
              children: [
                row('Calls', tokens.format(usage.calls)),
                row('Input tokens', tokens.format(usage.inputTokens)),
                row('Output tokens', tokens.format(usage.outputTokens)),
                row('Estimated cost', formatCost(usage.costUsd)),
                if (providerEntries.isNotEmpty) ...[
                  const Divider(height: 18),
                  for (final entry in providerEntries) ...[
                    row(
                      () {
                        final matches = AiProvider.values.where(
                          (p) => p.name == entry.key,
                        );
                        return matches.isEmpty
                            ? entry.key
                            : matches.first.displayName;
                      }(),
                      '${tokens.format(entry.value.calls)} calls · '
                      '${formatCost(entry.value.costUsd)}',
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          '${tokens.format(entry.value.inputTokens)} in · '
                          '${tokens.format(entry.value.outputTokens)} out',
                          style: AppTypography.labelSmall.copyWith(
                            color: colors.onSurfaceVariant.withValues(
                              alpha: 0.6,
                            ),
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Approximate, based on published list prices. Unknown models count '
            'as \$0.',
            style: AppTypography.labelSmall.copyWith(
              color: colors.onSurfaceVariant.withValues(alpha: 0.6),
              fontSize: 10,
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset AI usage?'),
        content: const Text(
          'Clears the recorded token counts and estimated cost.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await ref.read(aiUsageProvider.notifier).reset();
    }
  }
}
