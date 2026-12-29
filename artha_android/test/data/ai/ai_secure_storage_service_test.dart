import 'package:artha_android/data/ai/ai_config_models.dart';
import 'package:artha_android/data/ai/ai_secure_storage_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(AiSecureStorageService.channelName);

  group('AiSecureStorageService', () {
    String? storedSecret;
    late List<MethodCall> recordedCalls;

    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      storedSecret = null;
      recordedCalls = <MethodCall>[];

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        switch (call.method) {
          case 'writeApiKey':
            final args = call.arguments as Map<Object?, Object?>?;
            storedSecret = args?['key'] as String?;
            return true;
          case 'readApiKey':
            return storedSecret;
          case 'deleteApiKey':
            storedSecret = null;
            return true;
          case 'hasApiKey':
            return storedSecret != null && storedSecret!.isNotEmpty;
          default:
            return null;
        }
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test(
      'saveSettings stores metadata in SharedPreferences and keeps API key only in MethodChannel',
      () async {
        const secretKey = 'AIzaSy-TEST-SECRET-DO-NOT-LEAK';
        final service = AiSecureStorageService();

        await service.saveSettings(
          protocol: AiProtocol.gemini,
          baseUrl: 'https://example.invalid/v1',
          modelId: 'gemini-2.5-flash',
          privacyConsentAccepted: true,
          newApiKey: secretKey,
        );

        final prefs = await SharedPreferences.getInstance();
        for (final key in prefs.getKeys()) {
          final value = prefs.get(key);
          expect(
            value?.toString().contains(secretKey) ?? false,
            isFalse,
            reason: 'SharedPreferences key "$key" must never contain API key',
          );
        }

        expect(
          recordedCalls.any((c) => c.method == 'writeApiKey'),
          isTrue,
        );
        expect(await service.readApiKey(), secretKey);
        expect(storedSecret, secretKey);

        final loaded = await service.loadSettings();
        expect(loaded.protocol, AiProtocol.gemini);
        expect(loaded.modelId, 'gemini-2.5-flash');
        expect(loaded.privacyConsentAccepted, isTrue);
        expect(loaded.hasApiKey, isTrue);
        expect(loaded.providerLabel, 'Google Gemini');
      },
    );

    test(
      'loadSettings marks isReady true only when key, consent, model, and valid OpenAI baseUrl are set',
      () async {
        final service = AiSecureStorageService();

        // Empty defaults -> not ready
        final initial = await service.loadSettings();
        expect(initial.isReady, isFalse);

        // Missing consent -> not ready
        await service.saveSettings(
          protocol: AiProtocol.gemini,
          baseUrl: '',
          modelId: 'gemini-2.5-flash',
          privacyConsentAccepted: false,
          newApiKey: 'secret-1',
        );
        expect((await service.loadSettings()).isReady, isFalse);

        // Missing model -> not ready
        await service.saveSettings(
          protocol: AiProtocol.gemini,
          baseUrl: '',
          modelId: '   ',
          privacyConsentAccepted: true,
        );
        expect((await service.loadSettings()).isReady, isFalse);

        // Gemini ready without baseUrl
        await service.saveSettings(
          protocol: AiProtocol.gemini,
          baseUrl: '',
          modelId: 'gemini-2.5-flash',
          privacyConsentAccepted: true,
        );
        expect((await service.loadSettings()).isReady, isTrue);

        // OpenAI-compatible with invalid baseUrl -> not ready
        await service.saveSettings(
          protocol: AiProtocol.openAiCompatible,
          baseUrl: 'ftp://invalid.local/v1',
          modelId: 'gpt-4o-mini',
          privacyConsentAccepted: true,
        );
        expect((await service.loadSettings()).isReady, isFalse);

        // OpenAI-compatible with valid https baseUrl -> ready
        await service.saveSettings(
          protocol: AiProtocol.openAiCompatible,
          baseUrl: 'https://api.openai.com/v1',
          modelId: 'gpt-4o-mini',
          privacyConsentAccepted: true,
        );
        final openAiSettings = await service.loadSettings();
        expect(openAiSettings.isReady, isTrue);
        expect(openAiSettings.providerLabel, 'OpenAI-Compatible');

        // OpenAI-compatible with http:// loopback -> ready
        await service.saveSettings(
          protocol: AiProtocol.openAiCompatible,
          baseUrl: 'http://127.0.0.1:11434/v1',
          modelId: 'llama3.2',
          privacyConsentAccepted: true,
        );
        expect((await service.loadSettings()).isReady, isTrue);
      },
    );

    test(
      'deleteApiKey removes key via channel and updates loadSettings hasApiKey to false',
      () async {
        final service = AiSecureStorageService();

        await service.saveSettings(
          protocol: AiProtocol.gemini,
          baseUrl: '',
          modelId: 'gemini-2.5-flash',
          privacyConsentAccepted: true,
          newApiKey: 'secret-to-delete',
        );
        expect((await service.loadSettings()).hasApiKey, isTrue);

        await service.deleteApiKey();

        expect(
          recordedCalls.any((c) => c.method == 'deleteApiKey'),
          isTrue,
        );
        expect(await service.readApiKey(), isNull);
        final afterDelete = await service.loadSettings();
        expect(afterDelete.hasApiKey, isFalse);
        expect(afterDelete.isReady, isFalse);
      },
    );

    test(
      'fails safely on MissingPluginException without throwing',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
          throw MissingPluginException('Not implemented on this platform');
        });

        final service = AiSecureStorageService();
        final settings = await service.loadSettings();
        expect(settings.hasApiKey, isFalse);
        expect(settings.isReady, isFalse);
        expect(await service.readApiKey(), isNull);
        await expectLater(service.deleteApiKey(), completes);
      },
    );
  });
}
