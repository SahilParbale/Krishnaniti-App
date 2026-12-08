import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nagarsevak_mobile/core/services/translation_service.dart';
import 'package:nagarsevak_mobile/presentation/providers/language_provider.dart';

http.Response _buildGtxResponse(String translatedText) {
  final json = jsonEncode([
    [
      [translatedText, 'src', null, null, 1],
    ],
    null,
    'en',
  ]);
  return http.Response.bytes(
    utf8.encode(json),
    200,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    DynamicTranslationService.resetForTest();
  });

  tearDown(() {
    DynamicTranslationService.resetForTest();
  });

  test('Coalesces concurrent frame translateText calls into a single HTTP request', () async {
    int httpCallCount = 0;
    final itemRegex = RegExp(r'\[\[_B(\d+)_\]\]\s*([^\[]+)');

    DynamicTranslationService.testHttpGet = (uri) async {
      httpCallCount++;
      final q = uri.queryParameters['q'] ?? '';
      final matches = itemRegex.allMatches(q).toList();
      expect(matches.length, 6, reason: 'Expected all 6 items packed in 1 batch request');
      final sb = StringBuffer();
      for (final m in matches) {
        final idx = m.group(1)!;
        final src = m.group(2)!.trim();
        sb.writeln('[[_B${idx}_]]');
        sb.writeln('MR:$src');
      }
      return _buildGtxResponse(sb.toString());
    };

    final inputs = [
      'Broken pipeline near entrance gate',
      'Streetlight pole wiring repair',
      'Garbage truck delayed on Tuesday',
      'Stormwater chamber cleaning required',
      'Tree branch trimming near transformer',
      'Footpath paver blocks loose here',
    ];

    final results = await Future.wait(
      inputs.map((text) => DynamicTranslationService.translateText(text, 'mr')),
    );

    expect(httpCallCount, 1);
    for (int i = 0; i < inputs.length; i++) {
      expect(results[i], 'MR:${inputs[i]}');
      expect(
        DynamicTranslationService.getCachedTranslation(inputs[i], 'mr'),
        'MR:${inputs[i]}',
      );
    }
  });

  test('Preserves custom domain overrides and digit localization inside batched translations', () async {
    int httpCallCount = 0;
    DynamicTranslationService.testHttpGet = (uri) async {
      httpCallCount++;
      final q = uri.queryParameters['q'] ?? '';
      final out = q
          .replaceAll('[[_0_]]', '[[ _ 0 _ ]]')
          .replaceAll('Road issue near', 'रस्ता समस्या जवळ')
          .replaceAll('Zone 22 work update', 'झोन 22 काम अद्यतन');
      return _buildGtxResponse(out);
    };

    final res = await Future.wait([
      DynamicTranslationService.translateText('Road issue near Dhankawadi', 'mr'),
      DynamicTranslationService.translateText('Zone 22 work update', 'mr'),
    ]);

    expect(httpCallCount, 1);
    expect(res[0], contains('धनकवडी'));
    expect(res[1], contains('२२'));
  });

  test('Falls back safely per-item if GTX drops batch markers', () async {
    int httpCallCount = 0;
    DynamicTranslationService.testHttpGet = (uri) async {
      httpCallCount++;
      final q = uri.queryParameters['q'] ?? '';
      if (q.contains('[[_B0_]]')) {
        // Return corrupted text missing markers so parser triggers individual fallback
        return _buildGtxResponse('corrupted joined payload');
      }
      return _buildGtxResponse('OK:${q.trim()}');
    };

    final res = await Future.wait([
      DynamicTranslationService.translateText('Unique notice alpha', 'hi'),
      DynamicTranslationService.translateText('Unique notice beta', 'hi'),
    ]);

    expect(httpCallCount, 3); // 1 failed batch + 2 fallback single calls
    expect(res[0], 'OK:Unique notice alpha');
    expect(res[1], 'OK:Unique notice beta');
  });

  test('warmUpLanguage pre-populates cache for rapid synchronous lookup', () async {
    int httpCallCount = 0;
    final itemRegex = RegExp(r'\[\[_B(\d+)_\]\]\s*([^\[]+)');

    DynamicTranslationService.testHttpGet = (uri) async {
      httpCallCount++;
      final q = uri.queryParameters['q'] ?? '';
      final sb = StringBuffer();
      for (final m in itemRegex.allMatches(q)) {
        sb.writeln('[[_B${m.group(1)}_]]');
        sb.writeln('HI:${m.group(2)!.trim()}');
      }
      return _buildGtxResponse(sb.toString());
    };

    // Simulate strings previously seen in English mode
    expect(DynamicTranslationService.getCachedTranslation('First dynamic issue', 'en'), 'First dynamic issue');
    expect(DynamicTranslationService.getCachedTranslation('Second dynamic issue', 'en'), 'Second dynamic issue');

    await DynamicTranslationService.warmUpLanguage('hi');

    expect(httpCallCount, 1);
    expect(DynamicTranslationService.getCachedTranslation('First dynamic issue', 'hi'), 'HI:First dynamic issue');
    expect(DynamicTranslationService.getCachedTranslation('Second dynamic issue', 'hi'), 'HI:Second dynamic issue');
  });

  testWidgets('AppTranslatedText respects targetLanguage in initState and updates together on language switch', (tester) async {
    int httpCallCount = 0;
    final itemRegex = RegExp(r'\[\[_B(\d+)_\]\]\s*([^\[]+)');

    DynamicTranslationService.testHttpGet = (uri) async {
      httpCallCount++;
      final q = uri.queryParameters['q'] ?? '';
      final matches = itemRegex.allMatches(q).toList();
      if (matches.isEmpty) {
        return _buildGtxResponse('MR:${q.trim()}');
      }
      final sb = StringBuffer();
      for (final m in matches) {
        sb.writeln('[[_B${m.group(1)}_]]');
        sb.writeln('MR:${m.group(2)!.trim()}');
      }
      return _buildGtxResponse(sb.toString());
    };

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                AppTranslatedText('Alpha civic string'),
                AppTranslatedText('Beta civic string'),
                AppTranslatedText('Gamma civic string'),
                AppTranslatedText('Delta civic string', targetLanguage: 'mr'),
              ],
            ),
          ),
        ),
      ),
    );

    // Allow the 12ms coalescing batch timer + resolution microtasks to finish
    await tester.pump(const Duration(milliseconds: 30));
    await tester.pumpAndSettle();

    // Only Delta had targetLanguage: 'mr' initially; initState must honor targetLanguage
    expect(find.text('MR:Delta civic string'), findsOneWidget);
    expect(find.text('Alpha civic string'), findsOneWidget);
    expect(httpCallCount, 1);

    // Switch global language to Marathi: all 3 remaining widgets coalesce into 1 HTTP batch
    final element = tester.element(find.text('Alpha civic string'));
    final container = ProviderScope.containerOf(element);
    await container.read(appLanguageProvider.notifier).setLanguage('mr');

    await tester.pump(const Duration(milliseconds: 30));
    await tester.pumpAndSettle();

    expect(find.text('MR:Alpha civic string'), findsOneWidget);
    expect(find.text('MR:Beta civic string'), findsOneWidget);
    expect(find.text('MR:Gamma civic string'), findsOneWidget);
    expect(httpCallCount, 2);
  });
}

