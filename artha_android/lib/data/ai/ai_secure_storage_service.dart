import 'package:artha_android/data/ai/ai_config_models.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AiSecureStorageService {
  AiSecureStorageService({
    MethodChannel? channel,
    Future<SharedPreferences> Function()? prefsLoader,
  })  : _channel = channel ?? const MethodChannel(channelName),
        _prefsLoader = prefsLoader ?? SharedPreferences.getInstance;

  static const String channelName = 'id.artha.app/secure_storage';

  static const String _prefProtocol = 'ai_byok_protocol';
  static const String _prefBaseUrl = 'ai_byok_base_url';
  static const String _prefModelId = 'ai_byok_model_id';
  static const String _prefPrivacyConsent = 'ai_byok_privacy_consent_accepted';

  final MethodChannel _channel;
  final Future<SharedPreferences> Function() _prefsLoader;

  Future<AiSettings> loadSettings() async {
    final prefs = await _prefsLoader();
    final protocolRaw = prefs.getString(_prefProtocol);
    final protocol = protocolRaw == AiProtocol.openAiCompatible.name
        ? AiProtocol.openAiCompatible
        : AiProtocol.gemini;
    final baseUrl = prefs.getString(_prefBaseUrl) ?? '';
    final modelId = prefs.getString(_prefModelId) ?? '';
    final privacyConsentAccepted =
        prefs.getBool(_prefPrivacyConsent) ?? false;
    final hasApiKey = await _hasApiKey();

    return AiSettings(
      protocol: protocol,
      baseUrl: baseUrl,
      modelId: modelId,
      privacyConsentAccepted: privacyConsentAccepted,
      hasApiKey: hasApiKey,
    );
  }

  Future<void> saveSettings({
    required AiProtocol protocol,
    required String baseUrl,
    required String modelId,
    required bool privacyConsentAccepted,
    String? newApiKey,
  }) async {
    final prefs = await _prefsLoader();
    await prefs.setString(_prefProtocol, protocol.name);
    await prefs.setString(_prefBaseUrl, baseUrl.trim());
    await prefs.setString(_prefModelId, modelId.trim());
    await prefs.setBool(_prefPrivacyConsent, privacyConsentAccepted);

    if (newApiKey != null && newApiKey.trim().isNotEmpty) {
      await _writeApiKey(newApiKey.trim());
    }
  }

  Future<String?> readApiKey() async {
    try {
      final value = await _channel.invokeMethod<String>('readApiKey');
      if (value == null || value.isEmpty) return null;
      return value;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<void> deleteApiKey() async {
    try {
      await _channel.invokeMethod<bool>('deleteApiKey');
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  Future<bool> _hasApiKey() async {
    try {
      return await _channel.invokeMethod<bool>('hasApiKey') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> _writeApiKey(String key) async {
    try {
      return await _channel.invokeMethod<bool>(
            'writeApiKey',
            <String, Object?>{'key': key},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
