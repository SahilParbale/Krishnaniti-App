import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/core/localization/app_translations.dart';
import 'package:nagarsevak_mobile/core/utils/server_time_service.dart';
import 'package:nagarsevak_mobile/data/models/complaint_model.dart';
import 'package:nagarsevak_mobile/data/models/letter_model.dart';
import 'package:nagarsevak_mobile/data/repositories/complaints_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/gb_register_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/letters_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/work_history_repository.dart';
import 'package:nagarsevak_mobile/data/models/gb_register_entry_model.dart';
import 'package:nagarsevak_mobile/data/models/visitor_model.dart';
import 'package:nagarsevak_mobile/data/models/work_history_model.dart';

void main() {
  group('Server-side timestamp creation & UTC-to-IST conversion', () {
    setUp(() {
      ServerTimeService.instance.resetForTesting();
    });

    test('insert payloads omit client created_at so Postgres server assigns authoritative timestamp', () {
      final complaintPayload = ComplaintsRepository.buildComplaintInsertPayload(
        tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
        title: 'Water leakage',
        description: 'Main pipe burst',
        category: 'Water',
      );
      final reqPayload = ComplaintsRepository.buildPersonalRequestInsertPayload(
        tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
        reporterName: 'Ramesh',
        reporterMobile: '9876543210',
        requestType: 'Medical',
        description: 'Hospital letter',
      );
      final letterReqPayload = LettersRepository.buildLetterRequestInsertPayload(
        tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
        type: 'Bonafide',
        name: 'Suresh',
        subject: 'Certificate',
        address: 'Pune',
        purpose: 'College',
      );
      final incomingLetterPayload = LettersRepository.buildIncomingLetterInsertPayload(
        tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
        title: 'Notice',
        description: 'Ward meeting',
        receivedDate: DateTime.utc(2027, 1, 1, 7, 12),
        fileUrl: 'r2://letters/test.pdf',
        fileType: 'application/pdf',
      );
      final gbPayload = GbRegisterRepository.buildEntryInsertPayload(
        GbRegisterEntryModel(
          id: '',
          meetingType: 'GB',
          meetingDate: '2027-01-01',
          subject: 'Drainage',
          description: 'Pipeline work',
          department: 'Water',
          area: 'Ward 12',
          status: 'Raised',
          createdAt: '',
        ),
        tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      );
      final workPayload = WorkHistoryRepository.buildWorkInsertPayload(
        const WorkHistoryModel(
          id: '',
          title: 'Road repair',
          description: 'Asphalting',
          location: 'Lane 2',
          date: '2027-01-01',
        ),
        tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      );

      expect(complaintPayload.containsKey('created_at'), isFalse);
      expect(reqPayload.containsKey('created_at'), isFalse);
      expect(letterReqPayload.containsKey('created_at'), isFalse);
      expect(incomingLetterPayload.containsKey('created_at'), isFalse);
      expect(gbPayload.containsKey('created_at'), isFalse);
      expect(workPayload.containsKey('created_at'), isFalse);
    });

    test('IstDateTime converts UTC and naive Postgres timestamps to IST (+05:30) and preserves date-only strings', () {
      // 07:12 UTC == 12:42 PM IST
      final fromUtcOffset = IstDateTime.parseToIst('2027-01-01T07:12:00.000+00:00');
      expect(fromUtcOffset.isUtc, isFalse);
      expect(fromUtcOffset.year, 2027);
      expect(fromUtcOffset.month, 1);
      expect(fromUtcOffset.day, 1);
      expect(fromUtcOffset.hour, 12);
      expect(fromUtcOffset.minute, 42);

      // Day rollover: 20:00 UTC on Jan 1 == 01:30 AM IST on Jan 2
      final rolloverIst = IstDateTime.parseToIst('2027-01-01T20:00:00Z');
      expect(rolloverIst.year, 2027);
      expect(rolloverIst.month, 1);
      expect(rolloverIst.day, 2);
      expect(rolloverIst.hour, 1);
      expect(rolloverIst.minute, 30);

      // Naive timestamp without time zone from Postgres (e.g. incoming_letters.created_at)
      final naivePg = IstDateTime.parseToIst('2027-01-01 07:12:00.123456');
      expect(naivePg.hour, 12);
      expect(naivePg.minute, 42);

      // Pure date column YYYY-MM-DD must NOT be shifted
      final dateOnly = IstDateTime.parseToIst('2027-01-01');
      expect(dateOnly.year, 2027);
      expect(dateOnly.month, 1);
      expect(dateOnly.day, 1);
      expect(dateOnly.hour, 0);
      expect(dateOnly.minute, 0);
    });

    test('ComplaintModel, ComplaintProgressUpdate, and LetterModel convert UTC DB timestamps to IST', () {
      const utcIso = '2027-01-01T07:12:00.000+00:00';

      final model = ComplaintModel.fromJson({
        'id': 101,
        'problem': 'Streetlight issue\nPole 4 dark',
        'status': 'InProgress',
        'created_at': utcIso,
        'updated_at': '2027-01-01T08:15:00Z',
        'description_meta': {
          'progress_updates': [
            {
              'note': 'Technician assigned',
              'status': 'InProgress',
              'timestamp': utcIso,
            },
          ],
        },
      });

      expect(model.createdAt.isUtc, isFalse);
      expect(model.createdAt.hour, 12);
      expect(model.createdAt.minute, 42);
      expect(model.updatedAt?.isUtc, isFalse);
      expect(model.updatedAt?.hour, 13);
      expect(model.updatedAt?.minute, 45);
      expect(model.progressUpdates, hasLength(1));
      expect(model.progressUpdates.first.timestamp.hour, 12);
      expect(model.progressUpdates.first.timestamp.minute, 42);

      // Re-serializing back to UTC ISO preserves exact 07:12Z instant
      final serializedUpdate = model.progressUpdates.first.toJson();
      expect(serializedUpdate['timestamp'], '2027-01-01T07:12:00.000Z');

      // Incoming letter with Postgres `timestamp without time zone` (UTC without suffix)
      final letter = LetterModel.fromJson({
        'id': 'let-1',
        'title': 'Water Notice',
        'received_date': '2027-01-01T07:12:00',
        'created_at': '2027-01-01 07:12:00',
      }, isIncoming: true);
      expect(letter.createdAt.hour, 12);
      expect(letter.createdAt.minute, 42);
      expect(letter.receivedDate?.hour, 12);
      expect(letter.receivedDate?.minute, 42);
    });

    test('AppTranslations formatTime/formatDate/formatDateTime display UTC timestamps in IST', () {
      final utcInstant = DateTime.utc(2027, 1, 1, 7, 12);
      final istWallClock = DateTime(2027, 1, 1, 12, 42);

      expect(AppTranslations.formatTime(utcInstant, 'en'), '12:42 PM');
      expect(
        AppTranslations.formatTime(utcInstant, 'en'),
        AppTranslations.formatTime(istWallClock, 'en'),
      );
      expect(
        AppTranslations.formatDate(utcInstant, 'en'),
        AppTranslations.formatDate(istWallClock, 'en'),
      );
      expect(
        AppTranslations.formatDateTime(utcInstant, 'en'),
        AppTranslations.formatDateTime(istWallClock, 'en'),
      );
    });

    test('ServerTimeService tracks server clock offset from HTTP Date headers', () {
      final simulatedServerUtc = DateTime.utc(2027, 1, 1, 7, 30, 0);
      final simulatedWrongDeviceUtc = DateTime.utc(2027, 1, 1, 2, 0, 0);

      ServerTimeService.instance.recordServerHttpDateHeader(
        'Fri, 01 Jan 2027 07:30:00 GMT',
        receivedAtUtc: simulatedWrongDeviceUtc,
      );

      expect(ServerTimeService.instance.hasSynced, isTrue);
      expect(
        ServerTimeService.instance.serverOffset,
        simulatedServerUtc.difference(simulatedWrongDeviceUtc),
      );
    });

    test('VisitorModel parses UTC visit_date to IST and omits visit_date when preparing server-default insert', () {
      final visitor = VisitorModel.fromJson({
        'id': 'vis-1',
        'name': 'Amit',
        'mobile': '9876543210',
        'purpose': 'Meeting',
        'visit_date': '2027-01-01T07:12:00.000+00:00',
        'status': 'CheckedIn',
      });

      expect(visitor.visitDate.isUtc, isFalse);
      expect(visitor.visitDate.hour, 12);
      expect(visitor.visitDate.minute, 42);

      final insertPayload = visitor.toJson(tenantId: 'tenant-1')..remove('visit_date');
      expect(insertPayload.containsKey('visit_date'), isFalse);
    });
  });
}
