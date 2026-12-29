enum AiProtocol {
  gemini,
  openAiCompatible,
}

class AiSettings {
  const AiSettings({
    required this.protocol,
    required this.baseUrl,
    required this.modelId,
    required this.privacyConsentAccepted,
    required this.hasApiKey,
  });

  final AiProtocol protocol;
  final String baseUrl;
  final String modelId;
  final bool privacyConsentAccepted;
  final bool hasApiKey;

  static const String defaultGeminiModel = 'gemini-2.5-flash';
  static const String defaultOpenAiBaseUrl = 'https://api.openai.com/v1';

  bool get isReady {
    if (!hasApiKey || !privacyConsentAccepted || modelId.trim().isEmpty) {
      return false;
    }
    if (protocol == AiProtocol.openAiCompatible) {
      return isValidHttpUrl(baseUrl);
    }
    return true;
  }

  String get providerLabel => switch (protocol) {
        AiProtocol.gemini => 'Google Gemini',
        AiProtocol.openAiCompatible => 'OpenAI-Compatible',
      };

  static bool isValidHttpUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasAuthority || uri.host.trim().isEmpty) {
      return false;
    }
    return uri.scheme == 'http' || uri.scheme == 'https';
  }
}
