import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:artha_android/data/ai/ai_client_models.dart';
import 'package:artha_android/data/ai/ai_config_models.dart';

abstract class AiProviderClient {
  Future<AiTurnResponse> sendTurn({
    required AiSettings settings,
    required String apiKey,
    required String systemPrompt,
    required List<AiMessagePayload> messages,
    required List<AiToolDefinition> tools,
  });

  Future<String> testConnection({
    required AiSettings settings,
    required String apiKey,
  });
}

class HttpAiProviderClient implements AiProviderClient {
  HttpAiProviderClient({
    HttpClient Function()? httpClientFactory,
    String? geminiBaseUrlOverride,
    this.timeout = const Duration(seconds: 30),
  })  : _httpClientFactory = httpClientFactory ?? HttpClient.new,
        _geminiBaseUrlOverride = geminiBaseUrlOverride;

  static const String defaultGeminiBaseUrl =
      'https://generativelanguage.googleapis.com';

  final HttpClient Function() _httpClientFactory;
  final String? _geminiBaseUrlOverride;
  final Duration timeout;

  @override
  Future<AiTurnResponse> sendTurn({
    required AiSettings settings,
    required String apiKey,
    required String systemPrompt,
    required List<AiMessagePayload> messages,
    required List<AiToolDefinition> tools,
  }) {
    return switch (settings.protocol) {
      AiProtocol.gemini => _sendGeminiTurn(
          settings: settings,
          apiKey: apiKey,
          systemPrompt: systemPrompt,
          messages: messages,
          tools: tools,
        ),
      AiProtocol.openAiCompatible => _sendOpenAiTurn(
          settings: settings,
          apiKey: apiKey,
          systemPrompt: systemPrompt,
          messages: messages,
          tools: tools,
        ),
    };
  }

  @override
  Future<String> testConnection({
    required AiSettings settings,
    required String apiKey,
  }) async {
    await sendTurn(
      settings: settings,
      apiKey: apiKey,
      systemPrompt: 'Balas singkat dengan kata OK.',
      messages: const <AiMessagePayload>[
        AiMessagePayload(role: 'user', text: 'Tes koneksi.'),
      ],
      tools: const <AiToolDefinition>[],
    );
    return 'Koneksi berhasil ke ${settings.providerLabel} (${settings.modelId}).';
  }

  Future<AiTurnResponse> _sendGeminiTurn({
    required AiSettings settings,
    required String apiKey,
    required String systemPrompt,
    required List<AiMessagePayload> messages,
    required List<AiToolDefinition> tools,
  }) async {
    final baseUrl = _normalizeBaseUrl(
      _geminiBaseUrlOverride ?? defaultGeminiBaseUrl,
    );
    final modelId = Uri.encodeComponent(settings.modelId.trim());
    final uri = Uri.parse('$baseUrl/v1beta/models/$modelId:generateContent');

    final contents = <Map<String, dynamic>>[];
    var previousWasTool = false;
    for (final msg in messages) {
      if (msg.role == 'tool') {
        final responsePart = <String, dynamic>{
          'functionResponse': <String, dynamic>{
            'name': msg.toolName ?? '',
            'response': msg.toolResponse ?? const <String, dynamic>{},
          },
        };
        if (previousWasTool && contents.isNotEmpty) {
          final parts = contents.last['parts'] as List<Map<String, dynamic>>;
          parts.add(responsePart);
        } else {
          contents.add(<String, dynamic>{
            'role': 'user',
            'parts': <Map<String, dynamic>>[responsePart],
          });
        }
        previousWasTool = true;
      } else if (msg.role == 'assistant') {
        final parts = <Map<String, dynamic>>[];
        if (msg.text != null && msg.text!.isNotEmpty) {
          parts.add(<String, dynamic>{'text': msg.text});
        }
        for (final call in msg.toolCalls) {
          parts.add(<String, dynamic>{
            'functionCall': <String, dynamic>{
              'name': call.name,
              'args': call.arguments,
            },
            if (call.thoughtSignature != null &&
                call.thoughtSignature!.isNotEmpty)
              'thoughtSignature': call.thoughtSignature,
          });
        }
        if (parts.isNotEmpty) {
          contents.add(<String, dynamic>{
            'role': 'model',
            'parts': parts,
          });
        }
        previousWasTool = false;
      } else {
        contents.add(<String, dynamic>{
          'role': 'user',
          'parts': <Map<String, dynamic>>[
            <String, dynamic>{'text': msg.text ?? ''},
          ],
        });
        previousWasTool = false;
      }
    }

    final payload = <String, dynamic>{
      if (systemPrompt.trim().isNotEmpty)
        'systemInstruction': <String, dynamic>{
          'parts': <Map<String, dynamic>>[
            <String, dynamic>{'text': systemPrompt},
          ],
        },
      'contents': contents,
      if (tools.isNotEmpty)
        'tools': <Map<String, dynamic>>[
          <String, dynamic>{
            'functionDeclarations':
                tools.map(_buildGeminiFunctionDeclaration).toList(),
          },
        ],
    };

    final rawJson = await _postJson(
      uri: uri,
      headers: <String, String>{
        'x-goog-api-key': apiKey,
      },
      body: payload,
      apiKeyToRedact: apiKey,
    );

    return _parseGeminiResponse(rawJson);
  }

  Future<AiTurnResponse> _sendOpenAiTurn({
    required AiSettings settings,
    required String apiKey,
    required String systemPrompt,
    required List<AiMessagePayload> messages,
    required List<AiToolDefinition> tools,
  }) async {
    if (!AiSettings.isValidHttpUrl(settings.baseUrl)) {
      throw const AiClientException(
        kind: AiErrorKind.invalidResponse,
        userMessage: 'Alamat Base URL tidak valid. Gunakan http:// atau https://.',
      );
    }

    final baseUrl = _normalizeBaseUrl(settings.baseUrl);
    final uri = Uri.parse('$baseUrl/chat/completions');

    final wireMessages = <Map<String, dynamic>>[
      if (systemPrompt.trim().isNotEmpty)
        <String, dynamic>{
          'role': 'system',
          'content': systemPrompt,
        },
    ];

    for (final msg in messages) {
      if (msg.role == 'tool') {
        wireMessages.add(<String, dynamic>{
          'role': 'tool',
          'tool_call_id': msg.toolCallId ?? '',
          'content': jsonEncode(msg.toolResponse ?? <String, dynamic>{}),
        });
      } else if (msg.role == 'assistant' && msg.toolCalls.isNotEmpty) {
        wireMessages.add(<String, dynamic>{
          'role': 'assistant',
          'content': msg.text,
          'tool_calls': msg.toolCalls
              .map(
                (call) => <String, dynamic>{
                  'id': call.id,
                  'type': 'function',
                  'function': <String, dynamic>{
                    'name': call.name,
                    'arguments': jsonEncode(call.arguments),
                  },
                },
              )
              .toList(),
        });
      } else {
        wireMessages.add(<String, dynamic>{
          'role': msg.role,
          'content': msg.text ?? '',
        });
      }
    }

    final payload = <String, dynamic>{
      'model': settings.modelId.trim(),
      'messages': wireMessages,
      if (tools.isNotEmpty)
        'tools': tools
            .map(
              (tool) => <String, dynamic>{
                'type': 'function',
                'function': <String, dynamic>{
                  'name': tool.name,
                  'description': tool.description,
                  'parameters': tool.parametersSchema,
                },
              },
            )
            .toList(),
    };

    final rawJson = await _postJson(
      uri: uri,
      headers: <String, String>{
        'Authorization': 'Bearer $apiKey',
      },
      body: payload,
      apiKeyToRedact: apiKey,
    );

    return _parseOpenAiResponse(rawJson);
  }

  Future<Map<String, dynamic>> _postJson({
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, dynamic> body,
    required String apiKeyToRedact,
  }) async {
    final client = _httpClientFactory();
    client.connectionTimeout = timeout;

    try {
      final responseText = await _performPost(
        client: client,
        uri: uri,
        headers: headers,
        encodedBody: jsonEncode(body),
        apiKeyToRedact: apiKeyToRedact,
      ).timeout(timeout);

      final decoded = jsonDecode(responseText);
      if (decoded is! Map<String, dynamic>) {
        throw const AiClientException(
          kind: AiErrorKind.invalidResponse,
          userMessage: 'Format balasan dari penyedia AI tidak valid.',
        );
      }
      return decoded;
    } on AiClientException {
      rethrow;
    } on TimeoutException {
      throw const AiClientException(
        kind: AiErrorKind.timeout,
        userMessage: 'Permintaan ke penyedia AI melewati batas waktu 30 detik.',
      );
    } on SocketException {
      throw const AiClientException(
        kind: AiErrorKind.network,
        userMessage: 'Tidak dapat terhubung ke internet atau server AI.',
      );
    } on HandshakeException {
      throw const AiClientException(
        kind: AiErrorKind.network,
        userMessage: 'Koneksi aman (TLS/SSL) ke server AI gagal.',
      );
    } on HttpException {
      throw const AiClientException(
        kind: AiErrorKind.network,
        userMessage: 'Terjadi gangguan jaringan saat menghubungi server AI.',
      );
    } on FormatException {
      throw const AiClientException(
        kind: AiErrorKind.invalidResponse,
        userMessage: 'Format balasan JSON dari penyedia AI rusak.',
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _performPost({
    required HttpClient client,
    required Uri uri,
    required Map<String, String> headers,
    required String encodedBody,
    required String apiKeyToRedact,
  }) async {
    final request = await client.postUrl(uri);
    request.headers.set(
      HttpHeaders.contentTypeHeader,
      'application/json; charset=utf-8',
    );
    for (final entry in headers.entries) {
      request.headers.set(entry.key, entry.value);
    }
    request.add(utf8.encode(encodedBody));

    final response = await request.close();
    final responseBody = await utf8.decoder.bind(response).join();
    final statusCode = response.statusCode;

    if (statusCode < 200 || statusCode >= 300) {
      throw _mapStatusException(
        statusCode,
        responseBody: responseBody,
        apiKeyToRedact: apiKeyToRedact,
      );
    }
    return responseBody;
  }

  AiClientException _mapStatusException(
    int statusCode, {
    required String responseBody,
    required String apiKeyToRedact,
  }) {
    if (statusCode == HttpStatus.unauthorized ||
        statusCode == HttpStatus.forbidden) {
      return AiClientException(
        kind: AiErrorKind.unauthorized,
        statusCode: statusCode,
        userMessage: 'API key tidak valid atau tidak memiliki izin akses.',
      );
    }
    if (statusCode == HttpStatus.notFound) {
      return AiClientException(
        kind: AiErrorKind.notFound,
        statusCode: statusCode,
        userMessage: 'Model atau endpoint AI tidak ditemukan (404).',
      );
    }
    if (statusCode == HttpStatus.tooManyRequests) {
      return AiClientException(
        kind: AiErrorKind.rateLimited,
        statusCode: statusCode,
        userMessage:
            'Batas permintaan AI tercapai (429). Coba lagi beberapa saat.',
      );
    }
    if (statusCode >= 500) {
      return AiClientException(
        kind: AiErrorKind.server,
        statusCode: statusCode,
        userMessage: 'Server penyedia AI sedang mengalami gangguan ($statusCode).',
      );
    }
    final detail = _extractProviderErrorMessage(responseBody, apiKeyToRedact);
    return AiClientException(
      kind: AiErrorKind.invalidResponse,
      statusCode: statusCode,
      userMessage: detail != null
          ? 'Permintaan ditolak oleh penyedia AI ($statusCode): $detail'
          : 'Permintaan ditolak oleh penyedia AI ($statusCode).',
    );
  }

  String? _extractProviderErrorMessage(
    String responseBody,
    String apiKeyToRedact,
  ) {
    final trimmedBody = responseBody.trim();
    if (trimmedBody.isEmpty) return null;

    String? rawMessage;
    try {
      final decoded = jsonDecode(trimmedBody);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map<String, dynamic> && error['message'] is String) {
          rawMessage = error['message'] as String;
        } else if (error is String) {
          rawMessage = error;
        } else if (decoded['message'] is String) {
          rawMessage = decoded['message'] as String;
        }
      }
    } on FormatException {
      return null;
    }

    if (rawMessage == null) return null;
    var sanitized = rawMessage.trim();
    if (sanitized.isEmpty) return null;

    final secret = apiKeyToRedact.trim();
    if (secret.isNotEmpty) {
      sanitized = sanitized.replaceAll(secret, '[REDACTED]');
    }
    sanitized = sanitized.replaceAll(RegExp(r'\s+'), ' ');
    if (sanitized.length > 240) {
      sanitized = '${sanitized.substring(0, 237)}...';
    }
    return sanitized;
  }

  static const Set<String> _geminiSchemaAllowedKeys = <String>{
    'type',
    'format',
    'description',
    'nullable',
    'enum',
    'items',
    'properties',
    'required',
    'example',
  };

  Map<String, dynamic> _buildGeminiFunctionDeclaration(AiToolDefinition tool) {
    final sanitized = _sanitizeGeminiSchema(tool.parametersSchema);
    final properties = sanitized['properties'];
    final hasProperties =
        properties is Map<String, dynamic> && properties.isNotEmpty;
    final includeParameters =
        sanitized.isNotEmpty && !(sanitized['type'] == 'OBJECT' && !hasProperties);

    return <String, dynamic>{
      'name': tool.name,
      'description': tool.description,
      if (includeParameters) 'parameters': sanitized,
    };
  }

  Map<String, dynamic> _sanitizeGeminiSchema(Map<String, dynamic> schema) {
    final result = <String, dynamic>{};

    final rawType = schema['type'];
    if (rawType is String && rawType.trim().isNotEmpty) {
      result['type'] = rawType.trim().toUpperCase();
    }

    for (final entry in schema.entries) {
      final key = entry.key;
      if (key == 'type' || key == 'required') continue;
      if (!_geminiSchemaAllowedKeys.contains(key)) continue;

      final value = entry.value;
      if (key == 'properties' && value is Map<String, dynamic>) {
        final sanitizedProps = <String, dynamic>{};
        for (final propEntry in value.entries) {
          final propVal = propEntry.value;
          if (propVal is Map<String, dynamic>) {
            sanitizedProps[propEntry.key] = _sanitizeGeminiSchema(propVal);
          }
        }
        if (sanitizedProps.isNotEmpty) {
          result['properties'] = sanitizedProps;
        }
      } else if (key == 'items' && value is Map<String, dynamic>) {
        result['items'] = _sanitizeGeminiSchema(value);
      } else if (key == 'enum' && value is List) {
        result['enum'] = List<dynamic>.from(value);
      } else {
        result[key] = value;
      }
    }

    final rawRequired = schema['required'];
    final sanitizedProps = result['properties'];
    if (rawRequired is List && sanitizedProps is Map<String, dynamic>) {
      final filteredRequired = rawRequired
          .whereType<String>()
          .where(sanitizedProps.containsKey)
          .toList();
      if (filteredRequired.isNotEmpty) {
        result['required'] = filteredRequired;
      }
    }

    return result;
  }

  AiTurnResponse _parseGeminiResponse(Map<String, dynamic> json) {
    final candidates = json['candidates'];
    if (candidates is! List || candidates.isEmpty) {
      throw const AiClientException(
        kind: AiErrorKind.invalidResponse,
        userMessage: 'Balasan Gemini tidak berisi kandidat jawaban.',
      );
    }
    final firstCandidate = candidates.first;
    if (firstCandidate is! Map<String, dynamic>) {
      throw const AiClientException(
        kind: AiErrorKind.invalidResponse,
        userMessage: 'Struktur kandidat Gemini tidak valid.',
      );
    }
    final content = firstCandidate['content'];
    if (content is! Map<String, dynamic>) {
      throw const AiClientException(
        kind: AiErrorKind.invalidResponse,
        userMessage: 'Konten balasan Gemini tidak ditemukan.',
      );
    }
    final parts = content['parts'];
    if (parts is! List) {
      throw const AiClientException(
        kind: AiErrorKind.invalidResponse,
        userMessage: 'Format bagian balasan Gemini tidak valid.',
      );
    }

    final textParts = <String>[];
    final toolCalls = <AiToolCall>[];

    for (var i = 0; i < parts.length; i++) {
      final part = parts[i];
      if (part is! Map<String, dynamic>) continue;

      final isThought = part['thought'] == true;
      final text = part['text'];
      if (!isThought && text is String && text.isNotEmpty) {
        textParts.add(text);
      }

      final functionCall = part['functionCall'];
      if (functionCall != null) {
        if (functionCall is! Map<String, dynamic>) {
          throw const AiClientException(
            kind: AiErrorKind.invalidResponse,
            userMessage: 'Format pemanggilan tool dari Gemini tidak valid.',
          );
        }
        final name = functionCall['name'];
        if (name is! String || name.trim().isEmpty) {
          throw const AiClientException(
            kind: AiErrorKind.invalidResponse,
            userMessage: 'Nama tool dari Gemini tidak valid.',
          );
        }
        final rawArgs = functionCall['args'];
        Map<String, dynamic> parsedArgs;
        if (rawArgs == null) {
          parsedArgs = <String, dynamic>{};
        } else if (rawArgs is Map<String, dynamic>) {
          parsedArgs = rawArgs;
        } else {
          throw const AiClientException(
            kind: AiErrorKind.invalidResponse,
            userMessage: 'Argumen tool dari Gemini tidak valid.',
          );
        }
        final rawId = functionCall['id'];
        final id = rawId is String && rawId.trim().isNotEmpty
            ? rawId
            : 'gemini_call_$i';
        final rawThoughtSignature = part['thoughtSignature'];
        final thoughtSignature =
            rawThoughtSignature is String && rawThoughtSignature.isNotEmpty
                ? rawThoughtSignature
                : null;
        toolCalls.add(
          AiToolCall(
            id: id,
            name: name,
            arguments: parsedArgs,
            thoughtSignature: thoughtSignature,
          ),
        );
      }
    }

    return AiTurnResponse(
      text: textParts.isEmpty ? null : textParts.join('\n'),
      toolCalls: toolCalls,
    );
  }

  AiTurnResponse _parseOpenAiResponse(Map<String, dynamic> json) {
    final choices = json['choices'];
    if (choices is! List || choices.isEmpty) {
      throw const AiClientException(
        kind: AiErrorKind.invalidResponse,
        userMessage: 'Balasan AI tidak berisi pilihan jawaban.',
      );
    }
    final firstChoice = choices.first;
    if (firstChoice is! Map<String, dynamic>) {
      throw const AiClientException(
        kind: AiErrorKind.invalidResponse,
        userMessage: 'Struktur pilihan jawaban AI tidak valid.',
      );
    }
    final message = firstChoice['message'];
    if (message is! Map<String, dynamic>) {
      throw const AiClientException(
        kind: AiErrorKind.invalidResponse,
        userMessage: 'Pesan balasan AI tidak ditemukan.',
      );
    }

    final rawContent = message['content'];
    final text = rawContent is String && rawContent.isNotEmpty
        ? rawContent
        : null;

    final rawToolCalls = message['tool_calls'];
    final toolCalls = <AiToolCall>[];
    if (rawToolCalls != null) {
      if (rawToolCalls is! List) {
        throw const AiClientException(
          kind: AiErrorKind.invalidResponse,
          userMessage: 'Format daftar tool dari server AI tidak valid.',
        );
      }
      for (var i = 0; i < rawToolCalls.length; i++) {
        final item = rawToolCalls[i];
        if (item is! Map<String, dynamic>) {
          throw const AiClientException(
            kind: AiErrorKind.invalidResponse,
            userMessage: 'Item tool_calls dari server AI tidak valid.',
          );
        }
        final function = item['function'];
        if (function is! Map<String, dynamic>) {
          throw const AiClientException(
            kind: AiErrorKind.invalidResponse,
            userMessage: 'Definisi fungsi tool dari server AI tidak valid.',
          );
        }
        final name = function['name'];
        if (name is! String || name.trim().isEmpty) {
          throw const AiClientException(
            kind: AiErrorKind.invalidResponse,
            userMessage: 'Nama fungsi tool dari server AI tidak valid.',
          );
        }
        final rawArgs = function['arguments'];
        final Map<String, dynamic> parsedArgs;
        if (rawArgs == null) {
          parsedArgs = <String, dynamic>{};
        } else if (rawArgs is Map<String, dynamic>) {
          parsedArgs = rawArgs;
        } else if (rawArgs is String) {
          if (rawArgs.trim().isEmpty) {
            parsedArgs = <String, dynamic>{};
          } else {
            final Object? decodedArgs;
            try {
              decodedArgs = jsonDecode(rawArgs);
            } on FormatException {
              throw const AiClientException(
                kind: AiErrorKind.invalidResponse,
                userMessage: 'Argumen JSON tool dari server AI rusak.',
              );
            }
            if (decodedArgs is! Map<String, dynamic>) {
              throw const AiClientException(
                kind: AiErrorKind.invalidResponse,
                userMessage: 'Argumen JSON tool dari server AI bukan objek.',
              );
            }
            parsedArgs = decodedArgs;
          }
        } else {
          throw const AiClientException(
            kind: AiErrorKind.invalidResponse,
            userMessage: 'Format argumen tool dari server AI tidak didukung.',
          );
        }

        final rawId = item['id'];
        final id = rawId is String && rawId.trim().isNotEmpty
            ? rawId
            : 'openai_call_$i';
        toolCalls.add(
          AiToolCall(id: id, name: name, arguments: parsedArgs),
        );
      }
    }

    return AiTurnResponse(text: text, toolCalls: toolCalls);
  }

  String _normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }
}
