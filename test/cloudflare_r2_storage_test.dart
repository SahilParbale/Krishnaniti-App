import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:nagarsevak_mobile/core/services/cloudflare_r2_storage_transport.dart';
import 'package:nagarsevak_mobile/core/services/media_storage_service.dart';
import 'package:nagarsevak_mobile/data/repositories/complaints_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/newspaper_clippings_repository.dart';

Uint8List _sampleBmp(int w, int h) {
  final image = img.Image(width: w, height: h);
  img.fill(image, color: img.ColorRgb8(24, 118, 210));
  return img.encodeBmp(image);
}

void main() {
  group('CloudflareR2MediaStorageTransport', () {
    test('compresses image, requests presign_upload, PUTs to R2, and confirms', () async {
      final calls = <Map<String, dynamic>>[];
      Uint8List? uploadedBytes;
      Map<String, String>? uploadedHeaders;
      Uri? uploadedUri;

      final mockHttp = MockClient((request) async {
        uploadedUri = request.url;
        uploadedHeaders = request.headers;
        uploadedBytes = request.bodyBytes;
        return http.Response('', 200);
      });

      final transport = CloudflareR2MediaStorageTransport(
        httpClient: mockHttp,
        functionInvoker: (body) async {
          calls.add(body);
          final action = body['action'];
          if (action == 'presign_upload') {
            return {
              'uploadUrl': 'https://acct.r2.cloudflarestorage.com/bucket/t1/complaints/photo.jpg?X-Amz-Signature=abc',
              'storageKey': 'r2://t1/complaints/photo.jpg',
              'objectKey': 't1/complaints/photo.jpg',
              'headers': {'Content-Type': body['content_type']},
            };
          }
          if (action == 'confirm_upload') {
            return {'ok': true, 'storageKey': body['storage_key']};
          }
          if (action == 'presign_download') {
            return {
              'signedUrl': 'https://acct.r2.cloudflarestorage.com/bucket/t1/complaints/photo.jpg?X-Amz-Signature=get123',
              'expiresIn': 3600,
            };
          }
          throw StateError('Unexpected action: $action');
        },
      );

      final storage = MediaStorageService(transport: transport);
      final rawBmp = _sampleBmp(2400, 1200);

      final ref = await storage.uploadBytes(
        bytes: rawBmp,
        fileName: 'ward_road.bmp',
        module: 'complaints',
        tenantId: 't1',
        returnSignedUrl: true,
      );

      expect(ref.provider, StorageProvider.cloudflareR2);
      expect(ref.storageKey, 'r2://t1/complaints/photo.jpg');
      expect(ref.url, contains('X-Amz-Signature=get123'));

      expect(calls.length, 3);
      expect(calls[0]['action'], 'presign_upload');
      expect(calls[0]['content_type'], 'image/jpeg');
      expect(calls[0]['size_bytes'], lessThan(rawBmp.length));
      expect(calls[1]['action'], 'confirm_upload');
      expect(calls[1]['compressed_size_bytes'], ref.compression.compressedSizeBytes);
      expect(calls[2]['action'], 'presign_download');

      expect(uploadedUri.toString(), contains('X-Amz-Signature=abc'));
      expect(uploadedHeaders?['Content-Type'], 'image/jpeg');
      expect(uploadedBytes, isNotNull);
      expect(uploadedBytes!.length, ref.compression.compressedSizeBytes);
    });

    test('sets Content-Encoding: gzip when uploading compressible text docs to R2', () async {
      Map<String, String>? uploadedHeaders;
      final mockHttp = MockClient((request) async {
        uploadedHeaders = request.headers;
        return http.Response('', 200);
      });

      final transport = CloudflareR2MediaStorageTransport(
        httpClient: mockHttp,
        functionInvoker: (body) async {
          if (body['action'] == 'presign_upload') {
            return {
              'uploadUrl': 'https://acct.r2.cloudflarestorage.com/bucket/t1/letters/notes.txt?X-Amz-Signature=xyz',
              'storageKey': 'r2://t1/letters/notes.txt',
              'objectKey': 't1/letters/notes.txt',
              'headers': {
                'Content-Type': body['content_type'],
                if (body['content_encoding'] != null)
                  'Content-Encoding': body['content_encoding'],
              },
            };
          }
          return {'ok': true};
        },
      );

      final storage = MediaStorageService(transport: transport);
      final textBytes = Uint8List.fromList(
        utf8.encode(List.filled(120, 'Citizen grievance text line\n').join()),
      );

      final ref = await storage.uploadBytes(
        bytes: textBytes,
        fileName: 'notes.txt',
        module: 'letters',
        tenantId: 't1',
      );

      expect(ref.compression.contentEncoding, 'gzip');
      expect(uploadedHeaders?['Content-Encoding'], 'gzip');
      expect(ref.url, 'r2://t1/letters/notes.txt');
    });

    test('caches presigned download URLs and clears cache on deleteObject', () async {
      int downloadCalls = 0;
      int deleteCalls = 0;
      final transport = CloudflareR2MediaStorageTransport(
        httpClient: MockClient((_) async => http.Response('', 200)),
        functionInvoker: (body) async {
          if (body['action'] == 'presign_download') {
            downloadCalls++;
            return {'signedUrl': 'https://r2.test/signed-$downloadCalls'};
          }
          if (body['action'] == 'delete_object') {
            deleteCalls++;
            return {'ok': true};
          }
          return {};
        },
      );

      final url1 = await transport.getSignedUrl('r2://t1/complaints/a.jpg');
      final url2 = await transport.getSignedUrl('r2://t1/complaints/a.jpg');
      expect(url1, 'https://r2.test/signed-1');
      expect(url2, 'https://r2.test/signed-1');
      expect(downloadCalls, 1);

      await transport.deleteObject('r2://t1/complaints/a.jpg');
      expect(deleteCalls, 1);

      final url3 = await transport.getSignedUrl('r2://t1/complaints/a.jpg');
      expect(url3, 'https://r2.test/signed-2');
      expect(downloadCalls, 2);
    });

    test('surfaces R2 HTTP upload failure as CloudflareR2Exception', () async {
      final transport = CloudflareR2MediaStorageTransport(
        httpClient: MockClient((_) async => http.Response('AccessDenied', 403)),
        functionInvoker: (body) async {
          if (body['action'] == 'presign_upload') {
            return {
              'uploadUrl': 'https://acct.r2.cloudflarestorage.com/bucket/t1/complaints/a.jpg',
              'storageKey': 'r2://t1/complaints/a.jpg',
              'objectKey': 't1/complaints/a.jpg',
            };
          }
          return {'ok': true};
        },
      );

      final storage = MediaStorageService(transport: transport);
      await expectLater(
        () => storage.uploadBytes(
          bytes: _sampleBmp(100, 100),
          fileName: 'a.bmp',
          module: 'complaints',
          tenantId: 't1',
        ),
        throwsA(isA<CloudflareR2Exception>()),
      );
    });

    test('extracts canonical r2:// key from presigned R2 URLs for DB & delete', () {
      const signed =
          'https://acct123.r2.cloudflarestorage.com/krishnaniti-media/tenant-1/gallery/123_photo.jpg?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Signature=deadbeef';
      const rawR2 = 'r2://tenant-1/gallery/123_photo.jpg';

      expect(CloudflareR2MediaStorageTransport.tryExtractR2Key(rawR2), rawR2);
      expect(CloudflareR2MediaStorageTransport.tryExtractR2Key(signed), rawR2);
      expect(NewspaperClippingsRepository.normalizeStoragePathForDb(signed), rawR2);
      expect(ComplaintsRepository.canonicalMediaKey(signed), rawR2);
      expect(ComplaintsRepository.canonicalMediaKey(rawR2), rawR2);
    });
  });
}
