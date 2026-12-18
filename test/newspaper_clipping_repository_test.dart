import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/data/models/newspaper_clipping_model.dart';
import 'package:nagarsevak_mobile/data/repositories/newspaper_clippings_repository.dart';

void main() {
  test('normalizeStoragePathForDb strips Supabase signed and public URLs', () {
    const signed =
        'https://qdvciisgxvupvrjygedr.supabase.co/storage/v1/object/sign/app-assets/tenant-1/files/gallery/179_photo.jpg?token=abc123';
    const publicUrl =
        'https://qdvciisgxvupvrjygedr.supabase.co/storage/v1/object/public/app-assets/tenant-1/files/gallery/179_photo.jpg';
    const externalUrl = 'https://example.com/news.jpg';

    expect(
      NewspaperClippingsRepository.normalizeStoragePathForDb(signed),
      'tenant-1/files/gallery/179_photo.jpg',
    );
    expect(
      NewspaperClippingsRepository.normalizeStoragePathForDb(publicUrl),
      'tenant-1/files/gallery/179_photo.jpg',
    );
    expect(
      NewspaperClippingsRepository.normalizeStoragePathForDb(externalUrl),
      externalUrl,
    );
  });

  test('buildClippingPayload stores normalized path for Supabase signed URL', () {
    const clipping = NewspaperClippingModel(
      id: '1',
      title: 'Road Inauguration',
      titleMarathi: 'रस्ता उद्घाटन',
      newspaper: 'Sakal',
      date: '2026-12-18',
      sentiment: 'positive',
      imageUrl:
          'https://qdvciisgxvupvrjygedr.supabase.co/storage/v1/object/sign/app-assets/t1/files/gallery/clip.png?token=xyz',
      description: 'Desc',
      descriptionMarathi: 'Desc',
    );

    final payload = NewspaperClippingsRepository.buildClippingPayload(
      clipping,
      tenantId: 't1',
    );

    expect(payload['image_url'], 't1/files/gallery/clip.png');
    expect(payload['category'], 'Newspaper');
    expect(payload['tenant_id'], 't1');
  });
}

