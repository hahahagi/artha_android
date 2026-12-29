import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/artha_error.dart';
import '../../core/widgets/artha_toast.dart';
import '../../data/ai/ai_client_models.dart';
import '../../data/ai/ai_config_models.dart';
import '../../providers/insight_ai_providers.dart';

class AiSettingsScreen extends ConsumerStatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  ConsumerState<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends ConsumerState<AiSettingsScreen> {
  final TextEditingController _baseUrlController = TextEditingController();
  final TextEditingController _apiKeyController = TextEditingController();
  final TextEditingController _modelIdController = TextEditingController();

  AiProtocol _protocol = AiProtocol.gemini;
  bool _privacyConsentAccepted = false;
  bool _hasStoredKey = false;
  bool _obscureApiKey = true;
  bool _initialized = false;
  bool _isTesting = false;
  bool _isSaving = false;
  bool _isDeletingKey = false;

  @override
  void dispose() {
    _baseUrlController.dispose();
    _apiKeyController.dispose();
    _modelIdController.dispose();
    super.dispose();
  }

  void _applyLoadedSettings(AiSettings settings) {
    if (_initialized) return;
    _initialized = true;
    _protocol = settings.protocol;
    _baseUrlController.text = settings.baseUrl.isNotEmpty
        ? settings.baseUrl
        : (settings.protocol == AiProtocol.openAiCompatible
              ? AiSettings.defaultOpenAiBaseUrl
              : '');
    _modelIdController.text = settings.modelId.isNotEmpty
        ? settings.modelId
        : (settings.protocol == AiProtocol.gemini
              ? AiSettings.defaultGeminiModel
              : '');
    _privacyConsentAccepted = settings.privacyConsentAccepted;
    _hasStoredKey = settings.hasApiKey;
  }

  void _selectProtocol(AiProtocol next) {
    if (_protocol == next) return;
    setState(() {
      _protocol = next;
      if (next == AiProtocol.openAiCompatible &&
          _baseUrlController.text.trim().isEmpty) {
        _baseUrlController.text = AiSettings.defaultOpenAiBaseUrl;
      }
      if (next == AiProtocol.gemini &&
          _modelIdController.text.trim().isEmpty) {
        _modelIdController.text = AiSettings.defaultGeminiModel;
      }
    });
  }

  String? _validateDraft({required bool requireConsent}) {
    final modelId = _modelIdController.text.trim();
    final baseUrl = _baseUrlController.text.trim();
    final typedKey = _apiKeyController.text.trim();

    if (_protocol == AiProtocol.openAiCompatible &&
        !AiSettings.isValidHttpUrl(baseUrl)) {
      return 'Masukkan Base URL valid (diawali http:// atau https://).';
    }
    if (modelId.isEmpty) {
      return 'Masukkan Model ID terlebih dahulu.';
    }
    if (typedKey.isEmpty && !_hasStoredKey) {
      return 'Masukkan API Key terlebih dahulu.';
    }
    if (requireConsent && !_privacyConsentAccepted) {
      return 'Centang persetujuan privasi sebelum menyimpan pengaturan.';
    }
    return null;
  }

  Future<void> _handleTestConnection() async {
    if (_isTesting || _isSaving) return;
    final validationError = _validateDraft(requireConsent: false);
    if (validationError != null) {
      showArthaToast(context, validationError, type: ArthaToastType.error);
      return;
    }

    setState(() => _isTesting = true);
    try {
      final storage = ref.read(aiSecureStorageServiceProvider);
      final typedKey = _apiKeyController.text.trim();
      final effectiveKey = typedKey.isNotEmpty
          ? typedKey
          : (await storage.readApiKey() ?? '');
      if (effectiveKey.isEmpty) {
        if (!mounted) return;
        showArthaToast(
          context,
          'API Key tidak ditemukan. Masukkan API Key baru.',
          type: ArthaToastType.error,
        );
        return;
      }

      final draftSettings = AiSettings(
        protocol: _protocol,
        baseUrl: _baseUrlController.text.trim(),
        modelId: _modelIdController.text.trim(),
        privacyConsentAccepted: _privacyConsentAccepted,
        hasApiKey: true,
      );

      final result = await ref
          .read(aiProviderClientProvider)
          .testConnection(settings: draftSettings, apiKey: effectiveKey);
      if (!mounted) return;
      showArthaToast(context, result, type: ArthaToastType.success);
    } on AiClientException catch (e) {
      if (!mounted) return;
      showArthaToast(context, e.userMessage, type: ArthaToastType.error);
    } catch (e) {
      if (!mounted) return;
      showArthaToast(
        context,
        'Gagal menguji koneksi: ${formatUserError(e)}',
        type: ArthaToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _isTesting = false);
      }
    }
  }

  Future<void> _handleSaveSettings() async {
    if (_isSaving || _isTesting) return;
    final validationError = _validateDraft(requireConsent: true);
    if (validationError != null) {
      showArthaToast(context, validationError, type: ArthaToastType.error);
      return;
    }

    setState(() => _isSaving = true);
    try {
      final storage = ref.read(aiSecureStorageServiceProvider);
      final typedKey = _apiKeyController.text.trim();
      await storage.saveSettings(
        protocol: _protocol,
        baseUrl: _protocol == AiProtocol.openAiCompatible
            ? _baseUrlController.text.trim()
            : '',
        modelId: _modelIdController.text.trim(),
        privacyConsentAccepted: _privacyConsentAccepted,
        newApiKey: typedKey.isNotEmpty ? typedKey : null,
      );
      await ref.read(aiSettingsProvider.notifier).reload();
      if (!mounted) return;
      setState(() {
        if (typedKey.isNotEmpty) {
          _hasStoredKey = true;
          _apiKeyController.clear();
        }
      });
      showArthaToast(
        context,
        'Pengaturan AI berhasil disimpan.',
        type: ArthaToastType.success,
      );
    } catch (e) {
      if (!mounted) return;
      showArthaToast(
        context,
        'Gagal menyimpan pengaturan: ${formatUserError(e)}',
        type: ArthaToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _handleDeleteApiKey() async {
    if (_isDeletingKey || _isSaving || _isTesting) return;
    setState(() => _isDeletingKey = true);
    try {
      await ref.read(aiSecureStorageServiceProvider).deleteApiKey();
      await ref.read(aiSettingsProvider.notifier).reload();
      if (!mounted) return;
      setState(() {
        _hasStoredKey = false;
        _apiKeyController.clear();
      });
      showArthaToast(
        context,
        'API Key tersimpan berhasil dihapus.',
        type: ArthaToastType.info,
      );
    } catch (e) {
      if (!mounted) return;
      showArthaToast(
        context,
        'Gagal menghapus API Key: ${formatUserError(e)}',
        type: ArthaToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _isDeletingKey = false);
      }
    }
  }

  InputDecoration _inputDecoration(
    BuildContext context, {
    required String hintText,
    Widget? suffixIcon,
  }) {
    final tokens = context.arthaColors;
    return InputDecoration(
      hintText: hintText,
      filled: true,
      fillColor: tokens.input,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: tokens.borderSubtle),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: tokens.borderSubtle),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: tokens.borderStrong, width: 1.5),
      ),
      suffixIcon: suffixIcon,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final settingsAsync = ref.watch(aiSettingsProvider);

    final loadedSettings = settingsAsync.value;
    if (loadedSettings != null) {
      _applyLoadedSettings(loadedSettings);
    }

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        toolbarHeight: 64,
        backgroundColor: tokens.canvas,
        foregroundColor: tokens.textPrimary,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Pengaturan AI (BYOK)',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: settingsAsync.isLoading && !_initialized
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: tokens.card,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: tokens.borderSubtle),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Protokol Penyedia',
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          _ProtocolSegmentedToggle(
                            selected: _protocol,
                            onChanged: _selectProtocol,
                          ),
                          if (_protocol == AiProtocol.openAiCompatible) ...[
                            const SizedBox(height: 16),
                            Text('Base URL', style: textTheme.labelMedium),
                            const SizedBox(height: 6),
                            TextField(
                              key: const Key('ai_base_url_field'),
                              controller: _baseUrlController,
                              keyboardType: TextInputType.url,
                              autocorrect: false,
                              decoration: _inputDecoration(
                                context,
                                hintText: AiSettings.defaultOpenAiBaseUrl,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          Text('API Key', style: textTheme.labelMedium),
                          const SizedBox(height: 6),
                          TextField(
                            key: const Key('ai_api_key_field'),
                            controller: _apiKeyController,
                            obscureText: _obscureApiKey,
                            autocorrect: false,
                            enableSuggestions: false,
                            decoration: _inputDecoration(
                              context,
                              hintText: _hasStoredKey
                                  ? 'Tersimpan (kosongkan untuk tetap memakai)'
                                  : 'Tempel API Key Anda',
                              suffixIcon: IconButton(
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                onPressed: () => setState(
                                  () => _obscureApiKey = !_obscureApiKey,
                                ),
                                tooltip: _obscureApiKey
                                    ? 'Tampilkan API Key'
                                    : 'Sembunyikan API Key',
                                icon: Icon(
                                  _obscureApiKey
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  color: tokens.textSecondary,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Disimpan terenkripsi di perangkat, tidak ikut Backup JSON.',
                            style: textTheme.labelSmall?.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                          if (_hasStoredKey) ...[
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                key: const Key('ai_delete_key_button'),
                                onPressed: _isDeletingKey
                                    ? null
                                    : _handleDeleteApiKey,
                                style: TextButton.styleFrom(
                                  foregroundColor: tokens.expense,
                                  minimumSize: const Size(48, 48),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  _isDeletingKey
                                      ? 'Menghapus...'
                                      : 'Hapus API Key Tersimpan',
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          Text('Model ID', style: textTheme.labelMedium),
                          const SizedBox(height: 6),
                          TextField(
                            key: const Key('ai_model_id_field'),
                            controller: _modelIdController,
                            autocorrect: false,
                            decoration: _inputDecoration(
                              context,
                              hintText: _protocol == AiProtocol.gemini
                                  ? AiSettings.defaultGeminiModel
                                  : 'gpt-4o-mini',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      decoration: BoxDecoration(
                        color: tokens.warningContainer,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: tokens.warning.withValues(alpha: 0.3),
                        ),
                      ),
                      child: CheckboxListTile(
                        key: const Key('ai_privacy_consent_checkbox'),
                        value: _privacyConsentAccepted,
                        onChanged: (value) => setState(
                          () => _privacyConsentAccepted = value ?? false,
                        ),
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: tokens.actionPrimary,
                        checkColor: tokens.actionOnPrimary,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        title: Text(
                          'Persetujuan Privasi (Opt-in)',
                          style: textTheme.titleSmall?.copyWith(
                            color: tokens.warning,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'Ringkasan keuangan dan data yang saya tanyakan akan dikirim langsung dari perangkat ke endpoint AI pilihan saya.',
                            style: textTheme.bodyMedium?.copyWith(
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    OutlinedButton.icon(
                      key: const Key('ai_test_connection_button'),
                      onPressed: (_isTesting || _isSaving)
                          ? null
                          : _handleTestConnection,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        foregroundColor: tokens.textPrimary,
                        side: BorderSide(color: tokens.borderStrong),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      icon: _isTesting
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: tokens.textPrimary,
                              ),
                            )
                          : const Icon(Icons.wifi_tethering_rounded, size: 18),
                      label: Text(_isTesting ? 'Menguji...' : 'Tes Koneksi'),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      key: const Key('ai_save_settings_button'),
                      onPressed: (_isSaving || _isTesting)
                          ? null
                          : _handleSaveSettings,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        backgroundColor: tokens.actionPrimary,
                        foregroundColor: tokens.actionOnPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      child: _isSaving
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: tokens.actionOnPrimary,
                              ),
                            )
                          : const Text('Simpan Pengaturan'),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _ProtocolSegmentedToggle extends StatelessWidget {
  final AiProtocol selected;
  final ValueChanged<AiProtocol> onChanged;

  const _ProtocolSegmentedToggle({
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    Widget buildOption({
      required Key key,
      required String label,
      required AiProtocol value,
    }) {
      final isSelected = selected == value;
      return Expanded(
        child: Material(
          color: isSelected ? tokens.actionPrimary : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            key: key,
            borderRadius: BorderRadius.circular(999),
            onTap: () => onChanged(value),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              alignment: Alignment.center,
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: textTheme.labelMedium?.copyWith(
                  color: isSelected
                      ? tokens.actionOnPrimary
                      : tokens.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: tokens.input,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          buildOption(
            key: const Key('ai_protocol_gemini'),
            label: 'Google Gemini',
            value: AiProtocol.gemini,
          ),
          buildOption(
            key: const Key('ai_protocol_openai'),
            label: 'OpenAI-Compatible',
            value: AiProtocol.openAiCompatible,
          ),
        ],
      ),
    );
  }
}
