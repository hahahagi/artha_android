import 'package:artha_android/data/ai/ai_client_models.dart';

/// Domain validation error whose [toString] returns only the user-facing [message]
/// without technical prefixes such as `Bad state:`.
///
/// Extends [StateError] to preserve compatibility with existing `StateError`
/// handlers and assertions across DAOs and tests.
class ArthaValidationException extends StateError {
  ArthaValidationException(super.message);

  @override
  String toString() => message;
}

final RegExp _technicalPrefixPattern = RegExp(
  r'^(?:Bad state|Exception|BackupValidationException|FormatException|Invalid argument(?:\s*\([^)]*\))?):\s*',
);

/// Formats any caught error into a clean, user-friendly Indonesian message
/// without leaking technical exception prefixes.
String formatUserError(Object error) {
  if (error is ArthaValidationException) {
    return error.message;
  }
  if (error is AiClientException) {
    final msg = error.userMessage.trim();
    return msg.isEmpty ? 'Terjadi kesalahan saat menghubungi layanan AI.' : msg;
  }
  if (error is ArgumentError) {
    final msg = error.message;
    if (msg is String && msg.trim().isNotEmpty) {
      return msg.trim();
    }
  }
  if (error is StateError) {
    return error.message.trim();
  }
  final raw = error.toString().trim();
  final cleaned = raw.replaceFirst(_technicalPrefixPattern, '').trim();
  return cleaned.isEmpty ? 'Terjadi kesalahan. Coba lagi.' : cleaned;
}
