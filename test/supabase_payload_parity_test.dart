import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/core/utils/db_payload_utils.dart';
import 'package:nagarsevak_mobile/data/models/complaint_model.dart';
import 'package:nagarsevak_mobile/data/models/diary_task_model.dart';
import 'package:nagarsevak_mobile/data/models/event_model.dart';
import 'package:nagarsevak_mobile/data/models/gb_register_entry_model.dart';
import 'package:nagarsevak_mobile/data/models/government_office_model.dart';
import 'package:nagarsevak_mobile/data/models/improvement_model.dart';
import 'package:nagarsevak_mobile/data/models/opposition_model.dart';
import 'package:nagarsevak_mobile/data/models/sadasya_model.dart';
import 'package:nagarsevak_mobile/data/models/sms_campaign_model.dart';
import 'package:nagarsevak_mobile/data/models/social_organization_model.dart';
import 'package:nagarsevak_mobile/data/models/survey_model.dart';
import 'package:nagarsevak_mobile/data/models/team_model.dart';
import 'package:nagarsevak_mobile/data/models/voter_application_model.dart';
import 'package:nagarsevak_mobile/data/models/voter_model.dart';
import 'package:nagarsevak_mobile/data/models/whatsapp_broadcast_model.dart';
import 'package:nagarsevak_mobile/data/repositories/complaints_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/letters_repository.dart';

void main() {
  const sampleUuid = '11111111-2222-3333-4444-555555555555';

  group('DbPayloadUtils', () {
    test('normalizes UUIDs, ints, dates, and 24-hour times safely', () {
      expect(DbPayloadUtils.nullableUuid(''), isNull);
      expect(DbPayloadUtils.nullableUuid('tsk-123'), isNull);
      expect(DbPayloadUtils.nullableUuid(' $sampleUuid '), sampleUuid);

      expect(DbPayloadUtils.nullableInt(''), isNull);
      expect(DbPayloadUtils.nullableInt('abc'), isNull);
      expect(DbPayloadUtils.nullableInt('१२३'), 123);

      expect(DbPayloadUtils.nullableDate(''), isNull);
      expect(DbPayloadUtils.nullableDate('25/08/2026'), '2026-08-25');
      expect(DbPayloadUtils.nullableDate('2026-08-25T10:20:30Z'), '2026-08-25');

      expect(DbPayloadUtils.nullableTime24(''), isNull);
      expect(DbPayloadUtils.nullableTime24('सकाळी १०:०० वा.'), isNull);
      expect(DbPayloadUtils.nullableTime24('2:30 PM'), '14:30:00');
      expect(DbPayloadUtils.nullableTime24('09:15'), '09:15:00');
    });
  });

  group('Complaints & Personal Requests Payloads', () {
    test('complaint insert payload uses only valid production columns', () {
      final payload = ComplaintsRepository.buildComplaintInsertPayload(
        title: 'Water leakage',
        description: 'Main pipeline leaking',
        category: 'Water',
        ward: 'Sector 5',
        area: 'Lane 2',
        society: 'Rose Residency',
        citizenName: 'Rahul Patil',
        citizenMobile: '+919876543210',
        voterId: '991',
        addedByStaffId: sampleUuid,
        priority: 'High',
        peopleAffected: '250',
        photos: const ['tenant/complaints/img1.jpg'],
        attachments: [
          ComplaintAttachment(url: 'tenant/complaints/img1.jpg', type: 'image/jpeg', name: 'img1.jpg', size: 1024),
          ComplaintAttachment(url: 'tenant/complaints/vid1.mp4', type: 'video/mp4', name: 'vid1.mp4', size: 4096),
        ],
        tenantId: sampleUuid,
      );

      expect(payload.containsKey('ward'), isFalse);
      expect(payload.containsKey('citizen_name'), isFalse);
      expect(payload.containsKey('citizen_mobile'), isFalse);
      expect(payload.containsKey('title'), isFalse);
      expect(payload.containsKey('description'), isFalse);
      expect(payload.containsKey('photos'), isFalse);
      expect(payload.containsKey('updated_at'), isFalse);

      expect(payload['problem'], 'Water leakage\nMain pipeline leaking');
      expect(payload['location'], 'Sector 5');
      expect(payload['area'], 'Rose Residency, Lane 2');
      expect(payload['user_name'], 'Rahul Patil');
      expect(payload['user_id'], '+919876543210');
      expect(payload['image_url'], 'tenant/complaints/img1.jpg');
      expect(payload['video_url'], 'tenant/complaints/vid1.mp4');
      expect(payload['added_by_staff_id'], sampleUuid);
      expect(payload['tenant_id'], sampleUuid);
    });

    test('personal_requests insert payload uses only valid columns and int voter_id', () {
      final payload = ComplaintsRepository.buildPersonalRequestInsertPayload(
        reporterName: 'Asha Kulkarni',
        reporterMobile: '9988776655',
        requestType: 'Medical Help',
        description: 'Need hospital letter',
        voterId: '1234',
        tenantId: sampleUuid,
      );

      expect(payload.containsKey('problem'), isFalse);
      expect(payload.containsKey('priority'), isFalse);
      expect(payload.containsKey('photos'), isFalse);
      expect(payload.containsKey('added_by_staff_id'), isFalse);
      expect(payload['voter_id'], 1234);
      expect(payload['user_id'], 'Manual');
      expect(payload['reporter_name'], 'Asha Kulkarni');
    });
  });

  group('Letters Payloads', () {
    test('letter_requests and incoming_letters exclude non-schema columns', () {
      final reqPayload = LettersRepository.buildLetterRequestPayload(
        type: 'Bonafide',
        name: 'Suresh',
        subject: 'School Bonafide',
        address: 'Ward 12',
        purpose: 'Admission',
        voterId: '777',
        addedByStaffId: sampleUuid,
        tenantId: sampleUuid,
      );
      expect(reqPayload.containsKey('added_by_staff_id'), isFalse);
      expect(reqPayload['voter_id'], 777);
      expect(reqPayload['details']['added_by_staff_id'], sampleUuid);

      final incPayload = LettersRepository.buildIncomingLetterPayload(
        title: 'PMC Notice',
        description: 'Road work notice',
        receivedDate: DateTime(2026, 8, 25),
        fileUrl: 'tenant/letters/notice.pdf',
        fileType: 'application/pdf',
        addedByStaffId: 'not-a-uuid',
        tenantId: sampleUuid,
      );
      expect(incPayload.containsKey('added_by_staff_id'), isFalse);
      expect(incPayload.containsKey('voter_id'), isFalse);
      expect(incPayload.containsKey('uploaded_by'), isFalse);
      expect(incPayload['received_date'], '2026-08-25');
    });
  });

  group('Model toJson DB Schema Parity', () {
    test('GbRegisterEntryModel excludes resolution_no and formats date', () {
      final json = GbRegisterEntryModel(
        id: 'fake-id',
        meetingDate: '25/08/2026',
        subject: 'Water tank',
        description: 'Approve new tank',
        department: 'Water',
        resolutionNo: 'RES-9',
        createdAt: '2026-08-25T10:00:00Z',
      ).toJson(tenantId: sampleUuid);

      expect(json.containsKey('resolution_no'), isFalse);
      expect(json['meeting_date'], '2026-08-25');
      expect(json['tenant_id'], sampleUuid);
    });

    test('DiaryTaskModel & TeamTaskModel map to valid tasks columns', () {
      final diaryJson = DiaryTaskModel(
        id: 'TASK-1',
        title: 'Inspect road',
        status: 'InProgress',
        dueDate: DateTime(2026, 8, 25),
        dueTime: '2:15 PM',
        assignedStaffId: 'invalid-uuid',
        createdAt: DateTime(2026, 8, 24),
      ).toJson(tenantId: sampleUuid);
      expect(diaryJson['status'], 'In Progress');
      expect(diaryJson['due_time'], '14:15:00');
      expect(diaryJson['assigned_staff_id'], isNull);

      final teamTaskJson = TeamTaskModel(
        id: 'tsk-123',
        staffId: sampleUuid,
        title: 'Visit office',
        status: 'InProgress',
        dueDate: DateTime(2026, 8, 25),
        location: 'Ward Office',
        createdAt: DateTime(2026, 8, 24),
      ).toJson();
      expect(teamTaskJson.containsKey('id'), isFalse);
      expect(teamTaskJson.containsKey('staff_id'), isFalse);
      expect(teamTaskJson.containsKey('location'), isFalse);
      expect(teamTaskJson['assigned_staff_id'], sampleUuid);
      expect(teamTaskJson['address'], 'Ward Office');
      expect(teamTaskJson['status'], 'In Progress');
      expect(teamTaskJson['due_date'], '2026-08-25');
    });

    test('EventModel & EventRsvpModel match events and event_rsvps constraints', () {
      final eventJson = EventModel(
        id: '10',
        title: 'Health Camp',
        titleMr: 'आरोग्य शिबिर',
        description: 'Free checkup',
        eventDate: DateTime(2026, 8, 25),
        eventTime: 'सकाळी १०:०० वा.',
        location: 'School Ground',
        locationMr: 'शाळेचे मैदान',
        type: EventType.healthCamp,
        area: 'Sector 2',
        createdAt: DateTime(2026, 8, 20),
      ).toJson(tenantId: sampleUuid);
      expect(eventJson['event_time'], isNull);

      final rsvpJson = EventRsvpModel(
        id: 'rsvp-1',
        voterId: '456',
        voterName: 'Amit',
        voterNameMr: 'अमित',
        mobile: '9999999999',
        address: 'Sector 2',
        status: RsvpStatus.going,
        responseSource: 'WhatsApp Broadcast',
        respondedAt: DateTime(2026, 8, 20),
      ).toJson(tenantId: sampleUuid, eventId: '10');
      expect(rsvpJson.containsKey('voter_name'), isFalse);
      expect(rsvpJson.containsKey('mobile'), isFalse);
      expect(rsvpJson.containsKey('address'), isFalse);
      expect(rsvpJson['event_id'], 10);
      expect(rsvpJson['voter_id'], 456);
      expect(rsvpJson['status'], 'Yes');
    });

    test('SadasyaModel, VoterModel, VoterApplicationModel, SocialOrgModel, GovernmentOfficeModel, ImprovementModel, OppositionMemberModel, SurveyResponseModel match DB schema', () {
      final sadasyaJson = SadasyaModel(
        id: 'non-uuid',
        name: 'Meena',
        mobile: '9876543210',
        age: 30,
        gender: 'F',
        address: 'Pune',
        linkedVoterId: '500',
        role: 'Coordinator',
        registeredAt: DateTime(2026, 8, 1),
        tenantId: sampleUuid,
      ).toJson();
      expect(sadasyaJson.containsKey('id'), isFalse);
      expect(sadasyaJson.containsKey('role'), isFalse);
      expect(sadasyaJson['linked_voter_id'], 500);

      final voterJson = VoterModel(
        id: 'vtr-1',
        nameMarathi: 'सुनील',
        nameEnglish: 'Sunil',
        epicNo: 'ABC1234567',
        booth: '14',
        serialNo: 42,
        address: 'Ward 12',
        age: 35,
        gender: 'M',
        pollingStation: 'School No 1',
        tenantId: sampleUuid,
      ).toJson();
      expect(voterJson.containsKey('booth'), isFalse);
      expect(voterJson.containsKey('polling_station'), isFalse);
      expect(voterJson['part_no'], 14);
      expect(voterJson['serial_no'], '42');

      final voterAppJson = VoterApplicationModel(
        id: 'temp-id',
        tenantId: sampleUuid,
        voterId: '888',
        applicantName: 'Neha',
        formType: 'Form 6',
        createdAt: DateTime(2026, 8, 1),
      ).toJson();
      expect(voterAppJson.containsKey('id'), isFalse);
      expect(voterAppJson['voter_id'], 888);

      final officeJson = GovernmentOfficeModel(
        id: 'gov-1',
        name: 'PMC Ward Office',
        officerName: 'Officer A',
        contactNumber: '020-25501100',
        address: 'Shivajinagar',
        secondaryContact: '020-25501101',
        email: 'pmc@gov.in',
        isEmergency: true,
        createdAt: '',
      ).toJson();
      expect(officeJson.containsKey('secondary_contact'), isFalse);
      expect(officeJson.containsKey('category'), isFalse);
      expect(officeJson.containsKey('timing'), isFalse);
      expect(officeJson.containsKey('email'), isFalse);
      expect(officeJson.containsKey('is_emergency'), isFalse);
      expect(officeJson.containsKey('created_at'), isFalse);

      final orgJson = SocialOrganizationModel(
        id: 'org-1',
        name: 'Youth Mandal',
        type: 'ngo',
        presidentName: 'Raj',
        presidentMobile: '9876543210',
        area: 'Ward 12',
        establishedYear: '',
        createdAt: DateTime(2026, 8, 1),
      ).toJson();
      expect(orgJson.containsKey('id'), isFalse);
      expect(orgJson['established_year'], isNull);

      final impJson = ImprovementModel(
        id: 'imp-1',
        title: 'LED Streetlights',
        description: 'Install 20 LED poles',
        location: 'Main Road',
        completionDate: '',
        peopleBenefited: 120,
        estimatedBudget: 50000,
        proposedBy: 'Citizens',
        createdAt: '',
      ).toJson(tenantId: sampleUuid);
      expect(impJson.containsKey('people_benefited'), isFalse);
      expect(impJson.containsKey('estimated_budget'), isFalse);
      expect(impJson.containsKey('proposed_by'), isFalse);
      expect(impJson['completion_date'], isNull);
      expect(impJson['metadata']['people_benefited'], 120);
      expect(impJson['metadata']['estimated_budget'], 50000);
      expect(impJson['metadata']['proposed_by'], 'Citizens');

      final oppJson = OppositionMemberModel(
        id: 'opp-1',
        name: 'Opponent',
        party: 'Other',
        isCandidate: false,
        candidateId: '',
        createdAt: DateTime(2026, 8, 1),
      ).toJson();
      expect(oppJson.containsKey('id'), isFalse);
      expect(oppJson['candidate_id'], isNull);

      final surveyRespJson = SurveyResponseModel(
        id: 'resp-1',
        surveyId: sampleUuid,
        voterId: '321',
        answers: const {'q1': 'Yes'},
        submittedAt: DateTime(2026, 8, 1),
      ).toJson(tenantId: sampleUuid);
      expect(surveyRespJson.containsKey('id'), isFalse);
      expect(surveyRespJson['voter_id'], 321);
      expect(surveyRespJson['tenant_id'], sampleUuid);
    });

    test('WhatsAppBroadcastModel & SmsCampaignModel map to message_logs & sms_campaigns columns', () {
      final waJson = WhatsAppBroadcastModel(
        id: 'wa-1',
        title: 'Ward Alert',
        message: 'Water cut tomorrow',
        sentAt: DateTime(2026, 8, 25),
        recipients: 10,
        sentCount: 10,
        deliveredCount: 10,
        failedCount: 0,
      ).toJson(tenantId: sampleUuid);
      expect(waJson.containsKey('id'), isFalse);
      expect(waJson.containsKey('title'), isFalse);
      expect(waJson.containsKey('delivered_count'), isFalse);
      expect(waJson.containsKey('status'), isFalse);
      expect(waJson['channel'], 'whatsapp');
      expect(waJson['message'], '[Ward Alert] Water cut tomorrow');

      final smsJson = SmsCampaignModel(
        id: 'sms-1',
        name: 'Camp',
        message: 'Hello voters',
        totalRecipients: 5,
        createdAt: DateTime(2026, 8, 25),
        stats: const SmsCampaignStats(sent: 5, failed: 0),
      ).toJson(
        tenantId: sampleUuid,
        connectionId: sampleUuid,
        idempotencyKey: 'sms_1',
        createdByUserId: sampleUuid,
      );
      expect(smsJson.containsKey('id'), isFalse);
      expect(smsJson.containsKey('message'), isFalse);
      expect(smsJson.containsKey('stats'), isFalse);
      expect(smsJson['message_body'], 'Hello voters');
      expect(smsJson['connection_id'], sampleUuid);
      expect(smsJson['created_by'], sampleUuid);
    });
  });
}

