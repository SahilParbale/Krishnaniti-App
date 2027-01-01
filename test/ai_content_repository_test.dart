import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/data/models/ai_content_model.dart';
import 'package:nagarsevak_mobile/data/repositories/ai_content_repository.dart';

void main() {
  test('buildHistoryInsertPayload matches public.ai_history schema', () {
    final payload = AiContentRepository.buildHistoryInsertPayload(
      title: '  Water Pipeline Launch ',
      type: AiContentType.pressRelease,
      tone: AiToneType.formal,
      language: AiLanguageType.marathi,
      generatedContent: 'Draft text',
      tenantId: 'tenant-123',
    );

    expect(payload['title'], 'Water Pipeline Launch');
    expect(payload['content_type'], 'Press Release');
    expect(payload['tone'], 'Formal');
    expect(payload['language'], 'Marathi');
    expect(payload['generated_content'], 'Draft text');
    expect(payload['messages'], isA<List>());
    expect(payload['tenant_id'], 'tenant-123');
    expect(payload.containsKey('created_at'), isFalse);
    expect(payload.containsKey('updated_at'), isFalse);
  });

  test('AiContentHistoryItem.fromJson handles Empathetic tone from desktop/web', () {
    final item = AiContentHistoryItem.fromJson({
      'id': 'h1',
      'title': 'Health Camp',
      'content_type': 'Speech',
      'tone': 'Empathetic',
      'language': 'Hindi',
      'generated_content': 'Sample',
      'created_at': '2026-12-18T08:00:00Z',
    });

    expect(item.contentType, AiContentType.speech);
    expect(item.tone, AiToneType.emotional);
    expect(item.language, AiLanguageType.hindi);
  });
}

