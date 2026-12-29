class AiToolDefinition {
  const AiToolDefinition({
    required this.name,
    required this.description,
    required this.parametersSchema,
  });

  final String name;
  final String description;
  final Map<String, dynamic> parametersSchema;
}

class AiToolCall {
  const AiToolCall({
    required this.id,
    required this.name,
    required this.arguments,
    this.thoughtSignature,
  });

  final String id;
  final String name;
  final Map<String, dynamic> arguments;
  final String? thoughtSignature;
}

class AiMessagePayload {
  const AiMessagePayload({
    required this.role,
    this.text,
    this.toolCalls = const <AiToolCall>[],
    this.toolCallId,
    this.toolName,
    this.toolResponse,
  });

  final String role;
  final String? text;
  final List<AiToolCall> toolCalls;
  final String? toolCallId;
  final String? toolName;
  final Map<String, dynamic>? toolResponse;
}

class AiTurnResponse {
  const AiTurnResponse({
    this.text,
    this.toolCalls = const <AiToolCall>[],
  });

  final String? text;
  final List<AiToolCall> toolCalls;
}

enum AiErrorKind {
  unauthorized,
  notFound,
  rateLimited,
  network,
  timeout,
  invalidResponse,
  server,
}

class AiClientException implements Exception {
  const AiClientException({
    required this.kind,
    required this.userMessage,
    this.statusCode,
  });

  final AiErrorKind kind;
  final String userMessage;
  final int? statusCode;

  @override
  String toString() =>
      'AiClientException(kind: $kind, statusCode: $statusCode, message: $userMessage)';
}
