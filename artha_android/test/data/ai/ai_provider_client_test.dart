import 'dart:convert';
import 'dart:io';

import 'package:artha_android/core/utils/artha_error.dart';
import 'package:artha_android/data/ai/ai_client_models.dart';
import 'package:artha_android/data/ai/ai_config_models.dart';
import 'package:artha_android/data/ai/ai_provider_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HttpServer server;
  late String serverBaseUrl;
  late List<_CapturedRequest> capturedRequests;
  late Future<void> Function(HttpRequest request) handler;

  setUp(() async {
    capturedRequests = <_CapturedRequest>[];
    handler = (request) async {
      request.response.statusCode = HttpStatus.internalServerError;
      request.response.write('{"error":"unconfigured"}');
      await request.response.close();
    };

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    serverBaseUrl = 'http://127.0.0.1:${server.port}';
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      capturedRequests.add(
        _CapturedRequest(
          method: request.method,
          path: request.uri.path,
          headers: request.headers,
          body: body,
        ),
      );
      await handler(request);
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  const sampleTools = <AiToolDefinition>[
    AiToolDefinition(
      name: 'get_financial_insight',
      description: 'Ambil ringkasan insight bulanan.',
      parametersSchema: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'period_month': <String, dynamic>{'type': 'string'},
        },
        'required': <String>['period_month'],
      },
    ),
  ];

  group('HttpAiProviderClient', () {
    test(
      'Gemini mode sends systemInstruction, contents, functionDeclarations and parses functionCall and text',
      () async {
        var callCount = 0;
        handler = (request) async {
          callCount++;
          request.response.headers.contentType = ContentType.json;
          if (callCount == 1) {
            request.response.write(jsonEncode(<String, dynamic>{
              'candidates': <dynamic>[
                <String, dynamic>{
                  'content': <String, dynamic>{
                    'role': 'model',
                    'parts': <dynamic>[
                      <String, dynamic>{
                        'functionCall': <String, dynamic>{
                          'id': 'gc-1',
                          'name': 'get_financial_insight',
                          'args': <String, dynamic>{'period_month': '2026-12'},
                        },
                      },
                    ],
                  },
                },
              ],
            }));
          } else {
            request.response.write(jsonEncode(<String, dynamic>{
              'candidates': <dynamic>[
                <String, dynamic>{
                  'content': <String, dynamic>{
                    'role': 'model',
                    'parts': <dynamic>[
                      <String, dynamic>{'text': 'Kondisi keuanganmu sehat.'},
                    ],
                  },
                },
              ],
            }));
          }
          await request.response.close();
        };

        final client = HttpAiProviderClient(
          geminiBaseUrlOverride: serverBaseUrl,
        );
        const settings = AiSettings(
          protocol: AiProtocol.gemini,
          baseUrl: '',
          modelId: 'gemini-2.5-flash',
          privacyConsentAccepted: true,
          hasApiKey: true,
        );

        final firstTurn = await client.sendTurn(
          settings: settings,
          apiKey: 'gem-secret-key',
          systemPrompt: 'Kamu asisten Artha.',
          messages: const <AiMessagePayload>[
            AiMessagePayload(role: 'user', text: 'Cek bulan Desember'),
          ],
          tools: sampleTools,
        );

        expect(capturedRequests.length, 1);
        final req1 = capturedRequests.first;
        expect(req1.method, 'POST');
        expect(req1.path, '/v1beta/models/gemini-2.5-flash:generateContent');
        expect(req1.headers.value('x-goog-api-key'), 'gem-secret-key');

        final body1 = jsonDecode(req1.body) as Map<String, dynamic>;
        expect(
          (body1['systemInstruction'] as Map<String, dynamic>)['parts'],
          isNotEmpty,
        );
        expect(body1['contents'], isA<List<dynamic>>());
        final toolsList = body1['tools'] as List<dynamic>;
        final firstTool = toolsList.first as Map<String, dynamic>;
        expect(firstTool['functionDeclarations'], isA<List<dynamic>>());
        expect(
          ((firstTool['functionDeclarations'] as List<dynamic>).first
              as Map<String, dynamic>)['name'],
          'get_financial_insight',
        );

        expect(firstTurn.text, isNull);
        expect(firstTurn.toolCalls.length, 1);
        expect(firstTurn.toolCalls.first.id, 'gc-1');
        expect(firstTurn.toolCalls.first.name, 'get_financial_insight');
        expect(firstTurn.toolCalls.first.arguments['period_month'], '2026-12');

        final secondTurn = await client.sendTurn(
          settings: settings,
          apiKey: 'gem-secret-key',
          systemPrompt: 'Kamu asisten Artha.',
          messages: <AiMessagePayload>[
            const AiMessagePayload(role: 'user', text: 'Cek bulan Desember'),
            AiMessagePayload(
              role: 'assistant',
              toolCalls: firstTurn.toolCalls,
            ),
            const AiMessagePayload(
              role: 'tool',
              toolCallId: 'gc-1',
              toolName: 'get_financial_insight',
              toolResponse: <String, dynamic>{'status': 'hemat'},
            ),
          ],
          tools: sampleTools,
        );

        final body2 =
            jsonDecode(capturedRequests[1].body) as Map<String, dynamic>;
        final contents2 = body2['contents'] as List<dynamic>;
        expect(contents2.length, 3);
        expect((contents2[1] as Map<String, dynamic>)['role'], 'model');
        expect((contents2[2] as Map<String, dynamic>)['role'], 'user');
        final toolPart = ((contents2[2] as Map<String, dynamic>)['parts']
                as List<dynamic>)
            .first as Map<String, dynamic>;
        expect(toolPart['functionResponse'], isA<Map<String, dynamic>>());

        expect(secondTurn.text, 'Kondisi keuanganmu sehat.');
        expect(secondTurn.toolCalls, isEmpty);
      },
    );

    test(
      'OpenAI-compatible mode sends Bearer header, messages, tools and parses tool_calls and text',
      () async {
        var callCount = 0;
        handler = (request) async {
          callCount++;
          request.response.headers.contentType = ContentType.json;
          if (callCount == 1) {
            request.response.write(jsonEncode(<String, dynamic>{
              'choices': <dynamic>[
                <String, dynamic>{
                  'message': <String, dynamic>{
                    'role': 'assistant',
                    'content': null,
                    'tool_calls': <dynamic>[
                      <String, dynamic>{
                        'id': 'call_abc',
                        'type': 'function',
                        'function': <String, dynamic>{
                          'name': 'get_financial_insight',
                          'arguments': '{"period_month":"2026-12"}',
                        },
                      },
                    ],
                  },
                },
              ],
            }));
          } else {
            request.response.write(jsonEncode(<String, dynamic>{
              'choices': <dynamic>[
                <String, dynamic>{
                  'message': <String, dynamic>{
                    'role': 'assistant',
                    'content': 'Cashflow kamu surplus.',
                  },
                },
              ],
            }));
          }
          await request.response.close();
        };

        final client = HttpAiProviderClient();
        final settings = AiSettings(
          protocol: AiProtocol.openAiCompatible,
          baseUrl: '$serverBaseUrl/v1/',
          modelId: 'gpt-4o-mini',
          privacyConsentAccepted: true,
          hasApiKey: true,
        );

        final firstTurn = await client.sendTurn(
          settings: settings,
          apiKey: 'sk-test-secret',
          systemPrompt: 'Kamu asisten Artha.',
          messages: const <AiMessagePayload>[
            AiMessagePayload(role: 'user', text: 'Ringkas bulan ini'),
          ],
          tools: sampleTools,
        );

        final req1 = capturedRequests.first;
        expect(req1.method, 'POST');
        expect(req1.path, '/v1/chat/completions');
        expect(req1.headers.value('authorization'), 'Bearer sk-test-secret');

        final body1 = jsonDecode(req1.body) as Map<String, dynamic>;
        expect(body1['model'], 'gpt-4o-mini');
        expect(body1['messages'], isA<List<dynamic>>());
        expect(body1['tools'], isA<List<dynamic>>());

        expect(firstTurn.text, isNull);
        expect(firstTurn.toolCalls.length, 1);
        expect(firstTurn.toolCalls.first.id, 'call_abc');
        expect(firstTurn.toolCalls.first.name, 'get_financial_insight');
        expect(firstTurn.toolCalls.first.arguments['period_month'], '2026-12');

        final secondTurn = await client.sendTurn(
          settings: settings,
          apiKey: 'sk-test-secret',
          systemPrompt: 'Kamu asisten Artha.',
          messages: <AiMessagePayload>[
            const AiMessagePayload(role: 'user', text: 'Ringkas bulan ini'),
            AiMessagePayload(
              role: 'assistant',
              toolCalls: firstTurn.toolCalls,
            ),
            const AiMessagePayload(
              role: 'tool',
              toolCallId: 'call_abc',
              toolName: 'get_financial_insight',
              toolResponse: <String, dynamic>{'status': 'hemat'},
            ),
          ],
          tools: sampleTools,
        );

        final body2 =
            jsonDecode(capturedRequests[1].body) as Map<String, dynamic>;
        final msgs2 = body2['messages'] as List<dynamic>;
        expect((msgs2.first as Map<String, dynamic>)['role'], 'system');
        expect((msgs2.last as Map<String, dynamic>)['role'], 'tool');
        expect((msgs2.last as Map<String, dynamic>)['tool_call_id'], 'call_abc');
        expect(secondTurn.text, 'Cashflow kamu surplus.');
        expect(secondTurn.toolCalls, isEmpty);
      },
    );

    test(
      'HTTP 401 and 403 map to AiErrorKind.unauthorized without leaking API key',
      () async {
        const secretKey = 'sk-VERY-SECRET-KEY-999';
        final client = HttpAiProviderClient();
        final settings = AiSettings(
          protocol: AiProtocol.openAiCompatible,
          baseUrl: '$serverBaseUrl/v1',
          modelId: 'gpt-4o-mini',
          privacyConsentAccepted: true,
          hasApiKey: true,
        );

        for (final status in <int>[401, 403]) {
          handler = (request) async {
            request.response.statusCode = status;
            request.response.write('{"error":"invalid key $secretKey"}');
            await request.response.close();
          };

          await expectLater(
            () => client.sendTurn(
              settings: settings,
              apiKey: secretKey,
              systemPrompt: 'sys',
              messages: const <AiMessagePayload>[
                AiMessagePayload(role: 'user', text: 'hi'),
              ],
              tools: const <AiToolDefinition>[],
            ),
            throwsA(
              isA<AiClientException>()
                  .having((e) => e.kind, 'kind', AiErrorKind.unauthorized)
                  .having((e) => e.statusCode, 'statusCode', status)
                  .having(
                    (e) => e.userMessage.contains(secretKey),
                    'leaksApiKey',
                    isFalse,
                  ),
            ),
          );
        }
      },
    );

    test(
      'HTTP 404 maps to notFound and HTTP 429 maps to rateLimited',
      () async {
        final client = HttpAiProviderClient(
          geminiBaseUrlOverride: serverBaseUrl,
        );
        const settings = AiSettings(
          protocol: AiProtocol.gemini,
          baseUrl: '',
          modelId: 'model-x',
          privacyConsentAccepted: true,
          hasApiKey: true,
        );

        handler = (request) async {
          request.response.statusCode = 404;
          request.response.write('{"error":"model not found"}');
          await request.response.close();
        };
        await expectLater(
          () => client.sendTurn(
            settings: settings,
            apiKey: 'k',
            systemPrompt: 's',
            messages: const <AiMessagePayload>[
              AiMessagePayload(role: 'user', text: 'hi'),
            ],
            tools: const <AiToolDefinition>[],
          ),
          throwsA(
            isA<AiClientException>()
                .having((e) => e.kind, 'kind', AiErrorKind.notFound)
                .having((e) => e.statusCode, 'statusCode', 404),
          ),
        );

        handler = (request) async {
          request.response.statusCode = 429;
          request.response.write('{"error":"rate limit"}');
          await request.response.close();
        };
        await expectLater(
          () => client.sendTurn(
            settings: settings,
            apiKey: 'k',
            systemPrompt: 's',
            messages: const <AiMessagePayload>[
              AiMessagePayload(role: 'user', text: 'hi'),
            ],
            tools: const <AiToolDefinition>[],
          ),
          throwsA(
            isA<AiClientException>()
                .having((e) => e.kind, 'kind', AiErrorKind.rateLimited)
                .having((e) => e.statusCode, 'statusCode', 429),
          ),
        );
      },
    );

    test(
      'malformed tool arguments JSON maps to AiErrorKind.invalidResponse',
      () async {
        handler = (request) async {
          request.response.headers.contentType = ContentType.json;
          request.response.write(jsonEncode(<String, dynamic>{
            'choices': <dynamic>[
              <String, dynamic>{
                'message': <String, dynamic>{
                  'role': 'assistant',
                  'tool_calls': <dynamic>[
                    <String, dynamic>{
                      'id': 'call_bad',
                      'type': 'function',
                      'function': <String, dynamic>{
                        'name': 'get_financial_insight',
                        'arguments': '{broken-json',
                      },
                    },
                  ],
                },
              },
            ],
          }));
          await request.response.close();
        };

        final client = HttpAiProviderClient();
        final settings = AiSettings(
          protocol: AiProtocol.openAiCompatible,
          baseUrl: '$serverBaseUrl/v1',
          modelId: 'gpt-4o-mini',
          privacyConsentAccepted: true,
          hasApiKey: true,
        );

        await expectLater(
          () => client.sendTurn(
            settings: settings,
            apiKey: 'sk-test',
            systemPrompt: 's',
            messages: const <AiMessagePayload>[
              AiMessagePayload(role: 'user', text: 'hi'),
            ],
            tools: sampleTools,
          ),
          throwsA(
            isA<AiClientException>()
                .having((e) => e.kind, 'kind', AiErrorKind.invalidResponse),
          ),
        );
      },
    );

    test('testConnection returns concise success message on HTTP 200', () async {
      handler = (request) async {
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode(<String, dynamic>{
          'candidates': <dynamic>[
            <String, dynamic>{
              'content': <String, dynamic>{
                'role': 'model',
                'parts': <dynamic>[
                  <String, dynamic>{'text': 'OK'},
                ],
              },
            },
          ],
        }));
        await request.response.close();
      };

      final client = HttpAiProviderClient(
        geminiBaseUrlOverride: serverBaseUrl,
      );
      const settings = AiSettings(
        protocol: AiProtocol.gemini,
        baseUrl: '',
        modelId: 'gemini-2.5-flash',
        privacyConsentAccepted: true,
        hasApiKey: true,
      );

      final result = await client.testConnection(
        settings: settings,
        apiKey: 'gem-key',
      );
      expect(result, isNotEmpty);
      expect(result.toLowerCase(), contains('berhasil'));
    });

    test(
      'Gemini functionDeclarations strip unsupported JSON Schema keys and omit empty object parameters',
      () async {
        handler = (request) async {
          request.response.headers.contentType = ContentType.json;
          request.response.write(jsonEncode(<String, dynamic>{
            'candidates': <dynamic>[
              <String, dynamic>{
                'content': <String, dynamic>{
                  'role': 'model',
                  'parts': <dynamic>[
                    <String, dynamic>{'text': 'Siap.'},
                  ],
                },
              },
            ],
          }));
          await request.response.close();
        };

        final client = HttpAiProviderClient(
          geminiBaseUrlOverride: serverBaseUrl,
        );
        const settings = AiSettings(
          protocol: AiProtocol.gemini,
          baseUrl: '',
          modelId: 'gemini-2.5-flash',
          privacyConsentAccepted: true,
          hasApiKey: true,
        );

        await client.sendTurn(
          settings: settings,
          apiKey: 'gem-key',
          systemPrompt: 'sys',
          messages: const <AiMessagePayload>[
            AiMessagePayload(role: 'user', text: 'halo'),
          ],
          tools: const <AiToolDefinition>[
            AiToolDefinition(
              name: 'ping_empty',
              description: 'Tool tanpa parameter.',
              parametersSchema: <String, dynamic>{
                'type': 'object',
                'properties': <String, dynamic>{},
                'additionalProperties': false,
              },
            ),
            AiToolDefinition(
              name: 'query_limit',
              description: 'Tool dengan batas angka.',
              parametersSchema: <String, dynamic>{
                'type': 'object',
                'additionalProperties': false,
                'default': <String, dynamic>{},
                'properties': <String, dynamic>{
                  'limit': <String, dynamic>{
                    'type': 'integer',
                    'minimum': 1,
                    'maximum': 20,
                    'default': 10,
                    'additionalProperties': false,
                    'description': 'Jumlah baris.',
                  },
                },
                'required': <String>['limit', 'missing_key'],
              },
            ),
          ],
        );

        final body =
            jsonDecode(capturedRequests.first.body) as Map<String, dynamic>;
        final decls = ((body['tools'] as List<dynamic>).first
            as Map<String, dynamic>)['functionDeclarations'] as List<dynamic>;
        final emptyDecl = decls[0] as Map<String, dynamic>;
        expect(emptyDecl.containsKey('parameters'), isFalse);

        final limitDecl = decls[1] as Map<String, dynamic>;
        final params = limitDecl['parameters'] as Map<String, dynamic>;
        expect(params['type'], 'OBJECT');
        expect(params.containsKey('additionalProperties'), isFalse);
        expect(params.containsKey('default'), isFalse);
        expect(params['required'], <String>['limit']);

        final limitProp = (params['properties'] as Map<String, dynamic>)['limit']
            as Map<String, dynamic>;
        expect(limitProp['type'], 'INTEGER');
        expect(limitProp.containsKey('minimum'), isFalse);
        expect(limitProp.containsKey('maximum'), isFalse);
        expect(limitProp.containsKey('default'), isFalse);
        expect(limitProp.containsKey('additionalProperties'), isFalse);
      },
    );

    test(
      'Gemini ignores thought:true parts, preserves thoughtSignature, omits synthetic id, and groups parallel functionResponses',
      () async {
        var callCount = 0;
        handler = (request) async {
          callCount++;
          request.response.headers.contentType = ContentType.json;
          if (callCount == 1) {
            request.response.write(jsonEncode(<String, dynamic>{
              'candidates': <dynamic>[
                <String, dynamic>{
                  'content': <String, dynamic>{
                    'role': 'model',
                    'parts': <dynamic>[
                      <String, dynamic>{
                        'text': 'Internal reasoning hidden',
                        'thought': true,
                      },
                      <String, dynamic>{
                        'functionCall': <String, dynamic>{
                          'name': 'get_financial_insight',
                          'args': <String, dynamic>{'period_month': '2026-12'},
                        },
                        'thoughtSignature': 'sig_abc_123',
                      },
                      <String, dynamic>{
                        'functionCall': <String, dynamic>{
                          'name': 'list_wallets_and_categories',
                          'args': <String, dynamic>{},
                        },
                        'thoughtSignature': 'sig_def_456',
                      },
                    ],
                  },
                },
              ],
            }));
          } else {
            request.response.write(jsonEncode(<String, dynamic>{
              'candidates': <dynamic>[
                <String, dynamic>{
                  'content': <String, dynamic>{
                    'role': 'model',
                    'parts': <dynamic>[
                      <String, dynamic>{
                        'text': 'Thinking lagi...',
                        'thought': true,
                      },
                      <String, dynamic>{
                        'text': 'Ringkasan bersih.',
                      },
                    ],
                  },
                },
              ],
            }));
          }
          await request.response.close();
        };

        final client = HttpAiProviderClient(
          geminiBaseUrlOverride: serverBaseUrl,
        );
        const settings = AiSettings(
          protocol: AiProtocol.gemini,
          baseUrl: '',
          modelId: 'gemini-2.5-flash',
          privacyConsentAccepted: true,
          hasApiKey: true,
        );

        final turn1 = await client.sendTurn(
          settings: settings,
          apiKey: 'gem-key',
          systemPrompt: 'sys',
          messages: const <AiMessagePayload>[
            AiMessagePayload(role: 'user', text: 'Cek keuangan'),
          ],
          tools: sampleTools,
        );

        expect(turn1.text, isNull);
        expect(turn1.toolCalls.length, 2);
        expect(turn1.toolCalls[0].thoughtSignature, 'sig_abc_123');
        expect(turn1.toolCalls[1].thoughtSignature, 'sig_def_456');

        final turn2 = await client.sendTurn(
          settings: settings,
          apiKey: 'gem-key',
          systemPrompt: 'sys',
          messages: <AiMessagePayload>[
            const AiMessagePayload(role: 'user', text: 'Cek keuangan'),
            AiMessagePayload(
              role: 'assistant',
              toolCalls: turn1.toolCalls,
            ),
            AiMessagePayload(
              role: 'tool',
              toolCallId: turn1.toolCalls[0].id,
              toolName: 'get_financial_insight',
              toolResponse: const <String, dynamic>{'status': 'hemat'},
            ),
            AiMessagePayload(
              role: 'tool',
              toolCallId: turn1.toolCalls[1].id,
              toolName: 'list_wallets_and_categories',
              toolResponse: const <String, dynamic>{'wallets': <dynamic>[]},
            ),
          ],
          tools: sampleTools,
        );

        final body2 =
            jsonDecode(capturedRequests[1].body) as Map<String, dynamic>;
        final contents2 = body2['contents'] as List<dynamic>;
        expect(contents2.length, 3);

        final modelTurn = contents2[1] as Map<String, dynamic>;
        final modelParts = modelTurn['parts'] as List<dynamic>;
        expect(modelParts.length, 2);
        final firstPart = modelParts[0] as Map<String, dynamic>;
        expect(firstPart['thoughtSignature'], 'sig_abc_123');
        expect(
          (firstPart['functionCall'] as Map<String, dynamic>).containsKey('id'),
          isFalse,
        );
        final secondPart = modelParts[1] as Map<String, dynamic>;
        expect(secondPart['thoughtSignature'], 'sig_def_456');

        final toolTurn = contents2[2] as Map<String, dynamic>;
        expect(toolTurn['role'], 'user');
        final toolParts = toolTurn['parts'] as List<dynamic>;
        expect(toolParts.length, 2);
        final fnResp0 = (toolParts[0] as Map<String, dynamic>)['functionResponse']
            as Map<String, dynamic>;
        expect(fnResp0.containsKey('id'), isFalse);
        expect(fnResp0['name'], 'get_financial_insight');
        expect(fnResp0['response'], <String, dynamic>{'status': 'hemat'});

        expect(turn2.text, 'Ringkasan bersih.');
      },
    );

    test(
      'HTTP 400 extracts Gemini error.message without API key and formatUserError strips AiClientException prefix',
      () async {
        const secretKey = 'gem-SUPER-SECRET-42';
        handler = (request) async {
          request.response.statusCode = 400;
          request.response.headers.contentType = ContentType.json;
          request.response.write(jsonEncode(<String, dynamic>{
            'error': <String, dynamic>{
              'code': 400,
              'message':
                  'Invalid JSON payload received for key $secretKey.',
              'status': 'INVALID_ARGUMENT',
            },
          }));
          await request.response.close();
        };

        final client = HttpAiProviderClient(
          geminiBaseUrlOverride: serverBaseUrl,
        );
        const settings = AiSettings(
          protocol: AiProtocol.gemini,
          baseUrl: '',
          modelId: 'gemini-2.5-flash',
          privacyConsentAccepted: true,
          hasApiKey: true,
        );

        AiClientException? caught;
        try {
          await client.sendTurn(
            settings: settings,
            apiKey: secretKey,
            systemPrompt: 'sys',
            messages: const <AiMessagePayload>[
              AiMessagePayload(role: 'user', text: 'hi'),
            ],
            tools: const <AiToolDefinition>[],
          );
        } on AiClientException catch (e) {
          caught = e;
        }

        expect(caught, isNotNull);
        expect(caught!.kind, AiErrorKind.invalidResponse);
        expect(caught.statusCode, 400);
        expect(caught.userMessage, contains('Invalid JSON payload received'));
        expect(caught.userMessage, isNot(contains(secretKey)));

        final formatted = formatUserError(caught);
        expect(formatted, caught.userMessage);
        expect(formatted, isNot(contains('AiClientException(')));
      },
    );
  });
}

class _CapturedRequest {
  _CapturedRequest({
    required this.method,
    required this.path,
    required this.headers,
    required this.body,
  });

  final String method;
  final String path;
  final HttpHeaders headers;
  final String body;
}
