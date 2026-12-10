import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/core/services/supabase_service.dart';
import 'package:nagarsevak_mobile/data/models/complaint_model.dart';
import 'package:nagarsevak_mobile/data/models/diary_entry_model.dart';
import 'package:nagarsevak_mobile/data/models/diary_task_model.dart';
import 'package:nagarsevak_mobile/data/models/event_model.dart';
import 'package:nagarsevak_mobile/data/models/gallery_model.dart';
import 'package:nagarsevak_mobile/data/models/gb_register_entry_model.dart';
import 'package:nagarsevak_mobile/data/models/government_office_model.dart';
import 'package:nagarsevak_mobile/data/models/housing_society_model.dart';
import 'package:nagarsevak_mobile/data/models/improvement_model.dart';
import 'package:nagarsevak_mobile/data/models/newspaper_clipping_model.dart';
import 'package:nagarsevak_mobile/data/models/opposition_model.dart';
import 'package:nagarsevak_mobile/data/models/sadasya_model.dart';
import 'package:nagarsevak_mobile/data/models/scheme_model.dart';
import 'package:nagarsevak_mobile/data/models/social_organization_model.dart';
import 'package:nagarsevak_mobile/data/models/survey_model.dart';
import 'package:nagarsevak_mobile/data/models/team_model.dart';
import 'package:nagarsevak_mobile/data/models/voter_application_model.dart';
import 'package:nagarsevak_mobile/data/models/ward_budget_model.dart';
import 'package:nagarsevak_mobile/data/models/ward_provision_model.dart';
import 'package:nagarsevak_mobile/data/models/work_history_model.dart';
import 'package:nagarsevak_mobile/data/repositories/complaints_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/conference_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/diary_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/diary_tasks_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/events_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/gallery_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/gb_register_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/government_office_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/housing_society_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/improvements_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/letters_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/newspaper_clippings_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/opposition_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/sadasya_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/schemes_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/social_organization_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/surveys_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/team_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/voter_applications_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/voters_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/ward_budget_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/ward_provisions_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/work_history_repository.dart';
import 'package:nagarsevak_mobile/presentation/screens/letters/new_letter_bottom_sheet.dart';

void main() {
  test('buildComplaintInsertPayload matches Postgres complaints schema with no invalid columns', () {
    final payload = ComplaintsRepository.buildComplaintInsertPayload(
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      title: 'Water leakage near gate',
      description: 'Main pipeline leaking since morning',
      category: 'Water',
      ward: '12',
      society: 'Excel Residency',
      area: 'Katraj',
      citizenName: 'Ramesh Patil',
      citizenMobile: '+91 9876543210',
      voterId: '4512',
      addedByStaffId: '11111111-2222-3333-4444-555555555555',
      priority: 'High',
      peopleAffected: '25',
      source: 'Mobile App',
      photos: const ['tenant/files/complaints/img1.jpg'],
      attachments: [
        ComplaintAttachment(
          url: 'tenant/files/complaints/img1.jpg',
          type: 'image/jpeg',
          name: 'img1.jpg',
          size: 1024,
        ),
      ],
    );

    // Must never send non-existent DB columns that break PostgREST inserts
    expect(payload.containsKey('ward'), isFalse);
    expect(payload.containsKey('citizen_name'), isFalse);
    expect(payload.containsKey('citizen_mobile'), isFalse);
    expect(payload.containsKey('title'), isFalse);
    expect(payload.containsKey('description'), isFalse);
    expect(payload.containsKey('photos'), isFalse);

    expect(payload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');
    expect(payload['problem'], 'Water leakage near gate\nMain pipeline leaking since morning');
    expect(payload['category'], 'Water');
    expect(payload['status'], 'Pending');
    expect(payload['priority'], 'High');
    expect(payload['location'], 'Ward 12');
    expect(payload['area'], 'Excel Residency, Katraj');
    expect(payload['user_name'], 'Ramesh Patil');
    expect(payload['voter_id'], '4512');
    expect(payload['added_by_staff_id'], '11111111-2222-3333-4444-555555555555');
    expect(payload['image_url'], 'tenant/files/complaints/img1.jpg');
    expect(payload['attachments'], hasLength(1));

    final meta = payload['description_meta'] as Map<String, dynamic>;
    expect(meta['submitter_name'], 'Ramesh Patil');
    expect(meta['submitter_mobile'], '+91 9876543210');
    expect(meta['people_affected'], '25');
    expect(meta['original_title'], 'Water leakage near gate');
    expect(meta['original_description'], 'Main pipeline leaking since morning');
    expect(meta['society'], 'Excel Residency');
  });

  test('buildComplaintInsertPayload preserves Sector prefix and skips non-UUID staff IDs', () {
    final payload = ComplaintsRepository.buildComplaintInsertPayload(
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      title: 'Streetlight out',
      description: 'Pole 4 dark',
      category: 'StreetLight',
      ward: 'Sector 5',
      addedByStaffId: 'demo-staff-1',
    );

    expect(payload['location'], 'Sector 5');
    expect(payload.containsKey('added_by_staff_id'), isFalse);
    expect(payload.containsKey('attachments'), isFalse);
  });

  test('buildPersonalRequestInsertPayload matches personal_requests schema cleanly', () {
    final validPayload = ComplaintsRepository.buildPersonalRequestInsertPayload(
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      reporterName: 'Suresh Deshmukh',
      reporterMobile: '+91 9822001122',
      requestType: 'Medical',
      description: 'Hospital assistance required',
      voterId: '9087',
      attachments: [
        ComplaintAttachment(
          url: 'tenant/files/complaints/doc.pdf',
          type: 'application/pdf',
          name: 'doc.pdf',
          size: 4096,
        ),
      ],
    );

    expect(validPayload.containsKey('problem'), isFalse);
    expect(validPayload.containsKey('priority'), isFalse);
    expect(validPayload.containsKey('photos'), isFalse);
    expect(validPayload.containsKey('added_by_staff_id'), isFalse);
    expect(validPayload['voter_id'], 9087);
    expect(validPayload['reporter_name'], 'Suresh Deshmukh');
    expect(validPayload['request_type'], 'Medical');
    expect(validPayload['attachments'], hasLength(1));

    final nonNumericVoterPayload = ComplaintsRepository.buildPersonalRequestInsertPayload(
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      reporterName: 'Anita Joshi',
      reporterMobile: '9822001123',
      requestType: 'Admission',
      description: 'School admission help',
      voterId: 'not-a-number',
    );
    expect(nonNumericVoterPayload.containsKey('voter_id'), isFalse);
  });

  test('SupabaseService.sanitizeStorageFileName normalizes spaces and special characters', () {
    expect(
      SupabaseService.sanitizeStorageFileName('WhatsApp Image 2026-11-07 (1).jpeg'),
      'WhatsApp_Image_2026-11-07__1_.jpeg',
    );
    expect(
      SupabaseService.sanitizeStorageFileName('   '),
      'file.bin',
    );
  });

  test('LettersRepository payload builders match Postgres schemas cleanly', () {
    final reqPayload = LettersRepository.buildLetterRequestInsertPayload(
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      type: 'Residence Certificate',
      name: 'Ramesh Patil',
      subject: 'Residence Proof',
      address: 'Sector 5, Dhankawadi',
      purpose: 'Bank KYC',
      area: 'Dhankawadi',
      mobile: '+91 9876543210',
      voterId: '321',
      addedByStaffId: 'staff-1',
      attachments: const ['bf4c7152/files/letters/doc.pdf'],
    );
    expect(reqPayload.containsKey('added_by_staff_id'), isFalse);
    expect(reqPayload.containsKey('updated_at'), isFalse);
    expect(reqPayload['voter_id'], 321);
    expect((reqPayload['details'] as Map)['attachments'], ['bf4c7152/files/letters/doc.pdf']);

    final incomingPayload = LettersRepository.buildIncomingLetterInsertPayload(
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      title: 'PMC Road Work Notice',
      description: 'Official circular',
      area: 'Katraj',
      receivedDate: DateTime(2026, 12, 10),
      fileUrl: 'bf4c7152/files/letters/notice.pdf',
      fileType: 'application/pdf',
      bearerName: 'Suresh More',
    );
    expect(incomingPayload.containsKey('added_by_staff_id'), isFalse);
    expect(incomingPayload.containsKey('voter_id'), isFalse);
    expect(incomingPayload.containsKey('updated_at'), isFalse);
    expect(incomingPayload['scanned_file_url'], 'bf4c7152/files/letters/notice.pdf');
  });

  test('NewLetterBottomSheet.extractTemplateFieldTokens mirrors web template placeholder parsing', () {
    final tokens = NewLetterBottomSheet.extractTemplateFieldTokens(
      'To {{ name }}, resident of {{address}}, {{ text }} regarding {{ subject }} and {{ annual_income }} / {{ years_of_residency }} ({{address}}).',
    );
    expect(tokens, ['name', 'address', 'text', 'subject', 'annual_income', 'years_of_residency']);
    expect(NewLetterBottomSheet.extractTemplateFieldTokens(null), isEmpty);
    expect(NewLetterBottomSheet.extractTemplateFieldTokens(''), isEmpty);
  });

  test('DiaryTasksRepository.buildTaskPayload sanitizes time, UUID staff ID, and sets tenant_id', () {
    final emptyFieldsTask = DiaryTaskModel(
      id: 'local-1',
      title: 'Ward Inspection',
      description: 'Inspect water pipeline repair',
      priority: 'High',
      status: 'Pending',
      dueDate: DateTime(2026, 12, 12),
      dueTime: '',
      address: 'Main Road, Ward 12',
      officeName: 'PMC Water Dept',
      meetPersonName: 'R. Deshmukh',
      assignedStaffId: 'not-a-uuid',
      assignedStaffName: 'Prashant',
    );
    final sanitizedPayload = DiaryTasksRepository.buildTaskPayload(
      emptyFieldsTask,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
    );
    expect(sanitizedPayload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');
    expect(sanitizedPayload['title'], 'Ward Inspection');
    expect(sanitizedPayload['description'], 'Inspect water pipeline repair');
    expect(sanitizedPayload['priority'], 'High');
    expect(sanitizedPayload['due_date'], '2026-12-12');
    expect(sanitizedPayload['due_time'], isNull);
    expect(sanitizedPayload['assigned_staff_id'], isNull);
    expect(sanitizedPayload['office_name'], 'PMC Water Dept');
    expect(sanitizedPayload['meet_person_name'], 'R. Deshmukh');

    final uuidStaffTask = DiaryTaskModel(
      id: 'local-2',
      title: 'Public Meeting',
      description: 'Discuss road resurfacing schedule',
      priority: 'Medium',
      status: 'Pending',
      dueTime: '14:30',
      assignedStaffId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      assignedStaffName: 'Amit Kale',
    );
    final uuidPayload = DiaryTasksRepository.buildTaskPayload(
      uuidStaffTask,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
    );
    expect(uuidPayload['due_time'], '14:30');
    expect(uuidPayload['assigned_staff_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');
  });

  test('SchemesRepository.buildApplicationInsertPayload matches SchemeApplicationModal.tsx and Postgres schema', () {
    final app = SchemeApplicationModel(
      id: 0,
      schemeId: 12,
      voterId: 4512,
      applicantName: 'Sunita Deshmukh',
      mobile: '+91 9876543210',
      address: 'Ward 12, Katraj',
      status: 'Pending',
      notes: 'Aadhaar & ration card attached',
      benefit: '₹1,500 monthly assistance',
      rejectionReason: '',
      createdAt: DateTime(2026, 12, 10),
    );
    final payload = SchemesRepository.buildApplicationInsertPayload(
      app,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
    );
    expect(payload['scheme_id'], 12);
    expect(payload['voter_id'], 4512);
    expect(payload['applicant_name'], 'Sunita Deshmukh');
    expect(payload['mobile'], '+91 9876543210');
    expect(payload['address'], 'Ward 12, Katraj');
    expect(payload['status'], 'Pending');
    expect(payload['notes'], 'Aadhaar & ration card attached');
    expect(payload['benefit'], '₹1,500 monthly assistance');
    expect(payload['rejection_reason'], '');
    expect(payload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');
  });

  test('WorkHistoryRepository.buildWorkInsertPayload matches WorkHistory.tsx and Postgres works schema', () {
    const work = WorkHistoryModel(
      id: 'work-1',
      source: 'Manual',
      title: 'Concrete Road Asphalting',
      description: 'Main road resurfacing in Prabhag 12',
      location: 'Shivaji Chowk',
      area: 'Sector 5',
      status: 'Planned',
      date: '',
      amount: null,
      peopleBenefited: 1200,
    );
    final payload = WorkHistoryRepository.buildWorkInsertPayload(
      work,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
    );
    expect(payload.containsKey('updated_at'), isFalse);
    expect(payload['title'], 'Concrete Road Asphalting');
    expect(payload['description'], 'Main road resurfacing in Prabhag 12');
    expect(payload['location'], 'Shivaji Chowk');
    expect(payload['area'], 'Sector 5');
    expect(payload['status'], 'Planned');
    expect(payload['amount'], 0);
    expect(payload['completion_date'], isNull);
    expect((payload['metadata'] as Map)['people_benefited'], '1200');
    expect(payload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');
  });

  test('ImprovementsRepository.buildImprovementInsertPayload matches PossibleImprovements.tsx and Postgres schema', () {
    const imp = ImprovementModel(
      id: 'imp-1',
      title: 'Open Gym in Park',
      description: 'Install outdoor exercise equipment for residents',
      location: 'Central Park',
      area: 'Sector 5',
      status: 'Pending',
      votes: 0,
      completionDate: '',
      peopleBenefited: 800,
      createdAt: '2026-12-10T10:00:00Z',
    );
    final payload = ImprovementsRepository.buildImprovementInsertPayload(
      imp,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
    );
    expect(payload.containsKey('updated_at'), isFalse);
    expect(payload['title'], 'Open Gym in Park');
    expect(payload['description'], 'Install outdoor exercise equipment for residents');
    expect(payload['location'], 'Central Park');
    expect(payload['area'], 'Sector 5');
    expect(payload['status'], 'Pending');
    expect(payload['votes'], 0);
    expect(payload['completion_date'], isNull);
    expect((payload['metadata'] as Map)['people_benefited'], '800');
    expect(payload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');
  });

  test('WardProvisionsRepository insert and update payloads match WardProvisions.tsx and Postgres schema', () {
    const prov = WardProvisionModel(
      id: 'prov-1',
      title: 'Drainage Pipeline Upgrade',
      description: 'Replace damaged stormwater line',
      requestedAmount: 1500000,
      requestedDate: '2026-12-10',
      status: 'Pending',
      financialYear: '2024-2025',
      category: 'Drainage',
      area: 'Katraj Sector 2',
      letterReference: 'PMC/DRN/412',
    );

    final insertPayload = WardProvisionsRepository.buildProvisionInsertPayload(
      prov,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
    );
    expect(insertPayload.containsKey('updated_at'), isFalse);
    expect(insertPayload['title'], 'Drainage Pipeline Upgrade');
    expect(insertPayload['requested_amount'], 1500000);
    expect(insertPayload['requested_date'], '2026-12-10');
    expect(insertPayload['sanctioned_date'], isNull);
    expect(insertPayload['financial_year'], '2024-2025');
    expect(insertPayload['category'], 'Drainage');
    expect(insertPayload['area'], 'Katraj Sector 2');
    expect(insertPayload['letter_reference'], 'PMC/DRN/412');
    expect(insertPayload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');

    final updated = prov.copyWith(
      sanctionedAmount: 1200000,
      sanctionedDate: '2026-12-15',
      status: 'Partially Approved',
      area: 'Katraj Sector 2',
    );
    final updatePayload = WardProvisionsRepository.buildProvisionUpdatePayload(updated);
    expect(updatePayload.containsKey('updated_at'), isFalse);
    expect(updatePayload['sanctioned_amount'], 1200000);
    expect(updatePayload['sanctioned_date'], '2026-12-15');
    expect(updatePayload['status'], 'Partially Approved');
    expect(updatePayload['area'], 'Katraj Sector 2');
  });

  test('GB Register repositories match DiaryList.tsx and Postgres gb_diary schema', () {
    const gbEntry = GbRegisterEntryModel(
      id: 'gb-1',
      meetingType: 'GB',
      meetingDate: '2026-12-10',
      subject: 'Water Supply Augmentation',
      description: 'Requested higher overhead tank capacity',
      department: 'Water Supply',
      area: 'Sector 4',
      status: 'Raised',
      beneficiaries: '12000+ residents',
      response: 'Survey approved',
      resolutionNo: 'RES-99',
      tags: ['Water'],
      createdAt: '2026-12-10T10:00:00Z',
    );
    final gbPayload = GbRegisterRepository.buildEntryInsertPayload(
      gbEntry,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
    );
    expect(gbPayload.containsKey('resolution_no'), isFalse);
    expect(gbPayload['meeting_date'], '2026-12-10');
    expect(gbPayload['meeting_type'], 'GB');
    expect(gbPayload['subject'], 'Water Supply Augmentation');
    expect(gbPayload['area'], 'Sector 4');
    expect(gbPayload['beneficiaries'], '12000+ residents');
    expect(gbPayload['department'], 'Water Supply');
    expect(gbPayload['status'], 'Raised');
    expect(gbPayload['response'], 'Survey approved');
    expect(gbPayload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');

    final diaryEntry = DiaryEntryModel(
      id: 'diary-1',
      meetingDate: DateTime(2026, 12, 10),
      meetingType: 'Standing Committee',
      subject: 'Road Concretization',
      description: 'Approved tender discussion',
      department: 'Civil',
      area: 'Katraj',
      status: 'In Discussion',
      beneficiaries: '500 families',
      response: 'Deferred to next session',
    );
    final diaryPayload = DiaryRepository.buildDiaryInsertPayload(
      diaryEntry,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
    );
    expect(diaryPayload['meeting_date'], '2026-12-10');
    expect(diaryPayload['meeting_type'], 'Standing Committee');
    expect(diaryPayload['subject'], 'Road Concretization');
    expect(diaryPayload['beneficiaries'], '500 families');
    expect(diaryPayload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');
  });

  test('WardBudgetRepository.buildBudgetInsertPayload matches BudgetService and Postgres ward_provisions schema', () {
    const budget = WardBudgetModel(
      id: 'bdg-1',
      financialYear: '2024-2025',
      category: 'Road Maintenance',
      totalAllocation: 2500000,
      utilizedAmount: 500000,
      area: 'Shivaji Nagar',
      status: 'Active',
      createdAt: '2026-12-10T10:00:00Z',
      updatedAt: '2026-12-10T10:00:00Z',
    );
    final payload = WardBudgetRepository.buildBudgetInsertPayload(
      budget,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
    );
    expect(payload.containsKey('updated_at'), isFalse);
    expect(payload['title'], 'Road Maintenance');
    expect(payload['financial_year'], '2024-2025');
    expect(payload['category'], 'Road Maintenance');
    expect(payload['sanctioned_amount'], 2500000);
    expect(payload['requested_amount'], 500000);
    expect(payload['area'], 'Shivaji Nagar');
    expect(payload['status'], 'Active');
    expect(payload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');
  });

  test('GovernmentOffice & Cooperative Staff payloads match Web GovernmentService and public.staff schema', () {
    const office = GovernmentOfficeModel(
      id: '',
      name: 'Municipal Ward Office A',
      officerName: 'Mr. Deshmukh',
      contactNumber: '020-25501000',
      address: 'Near Main Chowk',
      area: 'Ward 12, Kothrud',
      createdAt: '2026-12-10T10:00:00Z',
    );
    final officePayload = GovernmentOfficeRepository.buildOfficeInsertPayload(
      office,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
    );
    expect(officePayload.containsKey('id'), isFalse);
    expect(officePayload.containsKey('updated_at'), isFalse);
    expect(officePayload.containsKey('category'), isFalse);
    expect(officePayload.containsKey('timing'), isFalse);
    expect(officePayload.containsKey('is_emergency'), isFalse);
    expect(officePayload.containsKey('email'), isFalse);
    expect(officePayload.containsKey('secondary_contact'), isFalse);
    expect(officePayload['name'], 'Municipal Ward Office A');
    expect(officePayload['address'], 'Near Main Chowk');
    expect(officePayload['officer_name'], 'Mr. Deshmukh');
    expect(officePayload['contact_number'], '020-25501000');
    expect(officePayload['area'], 'Ward 12, Kothrud');
    expect(officePayload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');

    final staffPayload = TeamRepository.buildCooperativeStaffPayload(
      name: 'Ramesh Patil',
      mobile: '+919876543210',
      role: 'Plumber',
      area: 'Shaniwar Peth',
      keywords: const ['water', 'pipeline'],
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
    );
    expect(staffPayload.containsKey('id'), isFalse);
    expect(staffPayload.containsKey('society_name'), isFalse);
    expect(staffPayload['name'], 'Ramesh Patil');
    expect(staffPayload['mobile'], '+919876543210');
    expect(staffPayload['role'], 'Plumber');
    expect(staffPayload['area'], 'Shaniwar Peth');
    expect(staffPayload['keywords'], ['water', 'pipeline']);
    expect(staffPayload['category'], 'Cooperative');
    expect(staffPayload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');
  });

  test('NewspaperClippingsRepository.buildClippingPayload matches Web GalleryService and Postgres gallery schema', () {
    const clip = NewspaperClippingModel(
      id: '',
      title: 'Clean Water Initiative Praised',
      titleMarathi: 'Clean Water Initiative Praised',
      newspaper: 'Sakal',
      date: '2026-12-10',
      sentiment: 'positive',
      imageUrl: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4/files/gallery/clip.jpg',
      description: 'Positive coverage in local press',
      descriptionMarathi: 'Positive coverage in local press',
    );
    final insertPayload = NewspaperClippingsRepository.buildClippingPayload(
      clip,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      includeTenantId: true,
    );
    expect(insertPayload.containsKey('id'), isFalse);
    expect(insertPayload.containsKey('updated_at'), isFalse);
    expect(insertPayload.containsKey('newspaper'), isFalse);
    expect(insertPayload['title'], 'Clean Water Initiative Praised');
    expect(insertPayload['category'], 'Newspaper');
    expect(insertPayload['date'], '2026-12-10');
    expect(insertPayload['sentiment'], 'positive');
    expect(insertPayload['image_url'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4/files/gallery/clip.jpg');
    expect(insertPayload['description'], 'Positive coverage in local press');
    expect(insertPayload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');

    final updatePayload = NewspaperClippingsRepository.buildClippingPayload(
      clip,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      includeTenantId: false,
    );
    expect(updatePayload.containsKey('tenant_id'), isFalse);
    expect(updatePayload.containsKey('updated_at'), isFalse);
  });

  test('EventsRepository.buildEventPayload matches Web EventManagement and Postgres events schema', () {
    expect(EventsRepository.formatTime24h(14, 5), '14:05');
    expect(EventsRepository.normalizeEventTimeForDb('10:00 AM'), '10:00');
    expect(EventsRepository.normalizeEventTimeForDb('02:30 PM'), '14:30');
    expect(EventsRepository.normalizeEventTimeForDb('१०:१५'), '10:15');

    final evt = EventModel(
      id: '',
      title: 'Citizen Grievance Sabha',
      titleMr: 'Citizen Grievance Sabha',
      description: 'Open discussion on water & road projects',
      eventDate: DateTime(2026, 12, 15),
      eventTime: '04:30 PM',
      location: 'Community Hall',
      locationMr: 'Community Hall',
      type: EventType.publicMeeting,
      status: 'Planned',
      area: 'Kothrud',
      targetAudience: 'OBC',
      createdAt: DateTime(2026, 12, 10),
    );
    final payload = EventsRepository.buildEventPayload(
      evt,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      includeTenantId: true,
    );
    expect(payload.containsKey('id'), isFalse);
    expect(payload.containsKey('updated_at'), isFalse);
    expect(payload['title'], 'Citizen Grievance Sabha');
    expect(payload['description'], 'Open discussion on water & road projects');
    expect(payload['event_date'], '2026-12-15');
    expect(payload['event_time'], '16:30');
    expect(payload['location'], 'Community Hall');
    expect(payload['area'], 'Kothrud');
    expect(payload['type'], 'Public Meeting');
    expect(payload['target_audience'], 'OBC');
    expect(payload['status'], 'Planned');
    expect(payload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');

    final updatePayload = EventsRepository.buildEventPayload(
      evt,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      includeTenantId: false,
    );
    expect(updatePayload.containsKey('tenant_id'), isFalse);
  });

  test('GalleryRepository.buildGalleryPayload matches Web GalleryService and Postgres gallery schema', () {
    final item = GalleryItemModel(
      id: '',
      title: 'Community Hall Inauguration',
      titleMr: 'Community Hall Inauguration',
      category: GalleryCategory.work,
      imageUrl: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4/files/gallery/photo.jpg',
      description: 'New hall opened for public use',
      descriptionMr: 'New hall opened for public use',
      date: DateTime(2026, 12, 10),
      location: '',
      createdAt: DateTime(2026, 12, 10),
    );
    final insertPayload = GalleryRepository.buildGalleryPayload(
      item,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      includeTenantId: true,
    );
    expect(insertPayload.containsKey('id'), isFalse);
    expect(insertPayload.containsKey('updated_at'), isFalse);
    expect(insertPayload.containsKey('location'), isFalse);
    expect(insertPayload['title'], 'Community Hall Inauguration');
    expect(insertPayload['category'], 'Work');
    expect(insertPayload['image_url'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4/files/gallery/photo.jpg');
    expect(insertPayload['description'], 'New hall opened for public use');
    expect(insertPayload['date'], '2026-12-10');
    expect(insertPayload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');

    final updatePayload = GalleryRepository.buildGalleryPayload(
      item,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      includeTenantId: false,
    );
    expect(updatePayload.containsKey('tenant_id'), isFalse);
  });

  test('SadasyaRepository.buildSadasyaPayload matches Web SadasyaList and Postgres sadasya schema', () {
    expect(SadasyaRepository.extractLocalMobileDigits('+91 9876543210'), '9876543210');
    expect(SadasyaRepository.formatMobileForDb('९८७६५४३२१०'), '+91 9876543210');

    final member = SadasyaModel(
      id: '',
      name: 'Rahul Shinde',
      nameMarathi: 'Rahul Shinde',
      nameEnglish: 'Rahul Shinde',
      mobile: '9876543210',
      age: 32,
      gender: 'M',
      ward: '12',
      area: 'Kothrud',
      address: 'Near Karve Statue',
      addressMarathi: 'Near Karve Statue',
      addressEnglish: 'Near Karve Statue',
      isVoter: true,
      voterId: 'MH/12/345/678901',
      linkedVoterId: '42',
      role: 'Booth Head',
      registeredAt: DateTime(2026, 12, 10),
    );

    final insertPayload = SadasyaRepository.buildSadasyaPayload(
      member,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      includeTenantId: true,
    );
    expect(insertPayload.containsKey('id'), isFalse);
    expect(insertPayload.containsKey('role'), isFalse);
    expect(insertPayload['name'], 'Rahul Shinde');
    expect(insertPayload['mobile'], '+91 9876543210');
    expect(insertPayload['age'], 32);
    expect(insertPayload['gender'], 'M');
    expect(insertPayload['ward'], '12');
    expect(insertPayload['area'], 'Kothrud');
    expect(insertPayload['address'], 'Near Karve Statue');
    expect(insertPayload['is_voter'], isTrue);
    expect(insertPayload['voter_id'], 'MH/12/345/678901');
    expect(insertPayload['linked_voter_id'], 42);
    expect(insertPayload['status'], 'Active');
    expect(insertPayload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');

    final updatePayload = SadasyaRepository.buildSadasyaPayload(
      member,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      includeTenantId: false,
    );
    expect(updatePayload.containsKey('tenant_id'), isFalse);
    expect(updatePayload.containsKey('role'), isFalse);
    expect(updatePayload.containsKey('updated_at'), isTrue);
  });

  test('SurveysRepository payloads match Web CreateSurvey and Postgres surveys/survey_responses schema', () {
    final survey = SurveyModel(
      id: '',
      title: 'Water Supply Feedback',
      description: '',
      area: 'Kothrud',
      questions: const [
        SurveyQuestionModel(
          id: 'q1',
          text: 'Is morning water pressure adequate?',
          type: SurveyQuestionType.yesNo,
        ),
        SurveyQuestionModel(
          id: 'q2',
          text: 'Preferred timing?',
          type: SurveyQuestionType.mcq,
          options: ['Morning', 'Evening'],
        ),
      ],
      targetSampleSize: 100,
      status: 'Active',
      createdAt: DateTime(2026, 12, 10),
    );

    final insertPayload = SurveysRepository.buildSurveyPayload(
      survey,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      includeTenantId: true,
    );
    expect(insertPayload.containsKey('id'), isFalse);
    expect(insertPayload.containsKey('created_at'), isFalse);
    expect(insertPayload['title'], 'Water Supply Feedback');
    expect(insertPayload['description'], '');
    expect(insertPayload['area'], 'Kothrud');
    expect((insertPayload['questions'] as List).length, 2);
    expect(insertPayload['target_sample_size'], 100);
    expect(insertPayload['status'], 'Active');
    expect(insertPayload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');

    final updatePayload = SurveysRepository.buildSurveyPayload(
      survey,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      includeTenantId: false,
    );
    expect(updatePayload.containsKey('tenant_id'), isFalse);
    expect(updatePayload.containsKey('updated_at'), isTrue);

    final respPayload = SurveysRepository.buildResponsePayload(
      SurveyResponseModel(
        id: 'resp-1',
        surveyId: 'srv-uuid',
        voterId: '77',
        answers: const {'q1': 'Yes'},
        submittedAt: DateTime(2026, 12, 10),
      ),
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
    );
    expect(respPayload.containsKey('id'), isFalse);
    expect(respPayload['survey_id'], 'srv-uuid');
    expect(respPayload['voter_id'], 77);
    expect(respPayload['answers'], {'q1': 'Yes'});
    expect(respPayload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');
  });

  test(
      'VotersRepository.buildVoterInsertPayload matches Web AddVoter and Postgres voters schema',
      () {
    final payload = VotersRepository.buildVoterInsertPayload(
      epicNo: 'ABC1234567',
      nameEnglish: 'Ramesh Kulkarni',
      nameMarathi: 'रमेश कुलकर्णी',
      age: 42,
      gender: 'M',
      mobile: '9876543210',
      caste: 'Open',
      addressEnglish: 'Shaniwar Peth, Pune',
      addressMarathi: 'शनिवार पेठ, पुणे',
      houseNo: '12A',
      wardNo: '28',
      acNo: 214,
      partNo: 15,
      serialNo: '108',
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
    );

    expect(payload['epic_no'], 'ABC1234567');
    expect(payload['name_english'], 'Ramesh Kulkarni');
    expect(payload['name_marathi'], 'रमेश कुलकर्णी');
    expect(payload['age'], 42);
    expect(payload['gender'], 'M');
    expect(payload['mobile'], '9876543210');
    expect(payload['caste'], 'Open');
    expect(payload['address_english'], 'Shaniwar Peth, Pune');
    expect(payload['address_marathi'], 'शनिवार पेठ, पुणे');
    expect(payload['house_no'], '12A');
    expect(payload['ward_no'], '28');
    expect(payload['ac_no'], 214);
    expect(payload['part_no'], 15);
    expect(payload['serial_no'], '108');
    expect(payload['new_serial_no'], 108);
    expect(payload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');
    expect(payload.containsKey('booth'), isFalse);
    expect(payload.containsKey('polling_station'), isFalse);

    final minimalPayload = VotersRepository.buildVoterInsertPayload(
      epicNo: 'XYZ0001112',
      nameEnglish: 'Anita Deshmukh',
      age: 30,
      gender: 'F',
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
    );
    expect(minimalPayload['epic_no'], 'XYZ0001112');
    expect(minimalPayload['name_english'], 'Anita Deshmukh');
    expect(minimalPayload['age'], 30);
    expect(minimalPayload['gender'], 'F');
    expect(minimalPayload['ac_no'], isNull);
    expect(minimalPayload['part_no'], isNull);
    expect(minimalPayload['new_serial_no'], isNull);
    expect(minimalPayload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');
  });

  test(
      'TeamRepository.buildStaffUpsertPayload and buildStaffUpdatePayload match Web StaffList Office and Party tabs',
      () {
    final partyMember = TeamMemberModel(
      id: 'staff-uuid-1',
      name: 'Sagar Shinde',
      mobile: '+919876543210',
      role: 'Ward President',
      area: 'Shaniwar Peth',
      category: 'Party',
      keywords: const ['water', 'Water', 'Drainage'],
      permissions: const ['complaints', 'voters'],
      partyWing: 'युवक आघाडी',
      paksh: 'BJP',
      pad: 'President',
      societyName: 'Royal Heights',
      canAssignWork: true,
    );

    final upsertPayload = TeamRepository.buildStaffUpsertPayload(
      staffId: 'staff-uuid-1',
      member: partyMember,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
    );

    expect(upsertPayload['id'], 'staff-uuid-1');
    expect(upsertPayload['name'], 'Sagar Shinde');
    expect(upsertPayload['mobile'], '+919876543210');
    expect(upsertPayload['role'], 'Ward President');
    expect(upsertPayload['area'], 'Shaniwar Peth');
    expect(upsertPayload['category'], 'Party');
    expect(upsertPayload['keywords'], ['water', 'Water', 'Drainage']);
    expect(upsertPayload['permissions'], ['complaints', 'voters']);
    expect(upsertPayload['party_wing'], 'युवक आघाडी');
    expect(upsertPayload['paksh'], 'BJP');
    expect(upsertPayload['pad'], 'President');
    expect(upsertPayload['society_name'], 'Royal Heights');
    expect(upsertPayload['can_assign_work'], isTrue);
    expect(upsertPayload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');

    final officeMemberUpdate = TeamMemberModel(
      id: 'staff-uuid-2',
      name: 'Ramesh Kadam',
      mobile: '+919822001122',
      role: 'Office Admin',
      area: '',
      category: 'Office',
      keywords: const ['Road'],
      permissions: const ['complaints', 'letters'],
      canAssignWork: false,
    );

    final updatePayload = TeamRepository.buildStaffUpdatePayload(officeMemberUpdate);
    expect(updatePayload.containsKey('id'), isFalse);
    expect(updatePayload.containsKey('tenant_id'), isFalse);
    expect(updatePayload['category'], 'Office');
    expect(updatePayload['role'], 'Office Admin');
    expect(updatePayload['party_wing'], isNull);
    expect(updatePayload['paksh'], isNull);
    expect(updatePayload['pad'], isNull);
    expect(updatePayload['society_name'], isNull);
    expect(updatePayload['can_assign_work'], isFalse);
  });

  test(
      'OppositionRepository.buildMemberPayload matches Web OppositionManagement and Postgres schema',
      () {
    final candidate = OppositionMemberModel(
      id: '',
      name: 'Anand Shinde',
      mobile: '9876543210',
      party: 'INC',
      role: 'MLA Candidate',
      area: 'Ganesh Nagar',
      strongholds: const ['Ward 12 Lane 3', 'Shivaji Park'],
      notes: 'Active in booth 12',
      isCandidate: true,
      constituency: 'Ward 12',
      opposingCandidate: 'Rajesh Patil',
      candidacyStatus: 'Contesting',
      candidateId: 'should-clear-on-candidate',
      createdAt: DateTime(2026, 12, 10),
    );

    final insertPayload = OppositionRepository.buildMemberPayload(
      candidate,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      forUpdate: false,
    );

    expect(insertPayload.containsKey('id'), isFalse);
    expect(insertPayload['name'], 'Anand Shinde');
    expect(insertPayload['mobile'], '9876543210');
    expect(insertPayload['party'], 'INC');
    expect(insertPayload['role'], 'MLA Candidate');
    expect(insertPayload['area'], 'Ganesh Nagar');
    expect(insertPayload['strongholds'], ['Ward 12 Lane 3', 'Shivaji Park']);
    expect(insertPayload['notes'], 'Active in booth 12');
    expect(insertPayload['is_candidate'], isTrue);
    expect(insertPayload['constituency'], 'Ward 12');
    expect(insertPayload['opposing_candidate'], 'Rajesh Patil');
    expect(insertPayload['candidacy_status'], 'Contesting');
    expect(insertPayload['candidate_id'], isNull);
    expect(insertPayload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');

    final workerUpdate = OppositionMemberModel(
      id: 'opp-uuid-1',
      name: 'Rahul Patil',
      party: 'NCP',
      isCandidate: false,
      constituency: 'Ignored',
      opposingCandidate: 'Ignored',
      candidacyStatus: 'Contesting',
      candidateId: 'cand-uuid-1',
      createdAt: DateTime(2026, 12, 10),
    );

    final updatePayload = OppositionRepository.buildMemberPayload(
      workerUpdate,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      forUpdate: true,
    );

    expect(updatePayload['is_candidate'], isFalse);
    expect(updatePayload['constituency'], isNull);
    expect(updatePayload['opposing_candidate'], isNull);
    expect(updatePayload['candidacy_status'], isNull);
    expect(updatePayload['candidate_id'], 'cand-uuid-1');
    expect(updatePayload.containsKey('activities'), isFalse);
    expect(updatePayload.containsKey('negative_stories'), isFalse);
  });

  test(
      'SocialOrganizationRepository.buildOrganizationPayload matches Web SocialOrganizations and Postgres schema',
      () {
    final org = SocialOrganizationModel(
      id: '',
      name: 'शिवतेज क्रीडा मंडळ',
      nameMarathi: 'शिवतेज क्रीडा मंडळ',
      nameEnglish: 'Shivtej Sports Club',
      type: 'sports_cricket',
      presidentName: 'Sachin Kadam',
      presidentMobile: '9876543210',
      membersCount: 50,
      area: 'Nehru Chowk',
      establishedYear: '2020',
      supportReceived: 'Distributed cricket kits',
      eventsConducted: const [
        SocialOrgEventModel(
          id: 'evt-1',
          title: 'Cricket League 2026',
          titleMr: 'भव्य क्रिकेट लीग २०२६',
          year: 2026,
          description: '50 teams participated',
          descriptionMr: '५० संघांचा सहभाग',
        ),
      ],
      description: 'Youth sports organization',
      status: 'Active',
      createdAt: DateTime(2026, 12, 10),
    );

    final insertPayload = SocialOrganizationRepository.buildOrganizationPayload(
      org,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      forUpdate: false,
    );

    expect(insertPayload.containsKey('id'), isFalse);
    expect(insertPayload['name'], 'शिवतेज क्रीडा मंडळ');
    expect(insertPayload['name_marathi'], 'शिवतेज क्रीडा मंडळ');
    expect(insertPayload['name_english'], 'Shivtej Sports Club');
    expect(insertPayload['type'], 'sports_cricket');
    expect(insertPayload['president_name'], 'Sachin Kadam');
    expect(insertPayload['president_mobile'], '9876543210');
    expect(insertPayload['members_count'], 50);
    expect(insertPayload['area'], 'Nehru Chowk');
    expect(insertPayload['established_year'], 2020);
    expect(insertPayload['support_received'], 'Distributed cricket kits');
    expect(insertPayload['description'], 'Youth sports organization');
    expect(insertPayload['status'], 'Active');
    expect(insertPayload['tenant_id'], 'bf4c7152-6006-41b5-9c7d-84c76ea67da4');
    expect((insertPayload['events_conducted'] as List).length, 1);

    final blankYearUpdate = SocialOrganizationModel(
      id: 'org-uuid-1',
      name: 'Seva Trust',
      type: 'ngo',
      presidentName: 'Anita Joshi',
      presidentMobile: '',
      membersCount: 0,
      area: '',
      establishedYear: '',
      status: 'Inactive',
      createdAt: DateTime(2026, 12, 10),
    );

    final updatePayload = SocialOrganizationRepository.buildOrganizationPayload(
      blankYearUpdate,
      tenantId: 'bf4c7152-6006-41b5-9c7d-84c76ea67da4',
      forUpdate: true,
    );

    expect(updatePayload.containsKey('id'), isFalse);
    expect(updatePayload.containsKey('tenant_id'), isFalse);
    expect(updatePayload['established_year'], isNull);
    expect(updatePayload['status'], 'Inactive');
    expect(updatePayload['events_conducted'], isEmpty);
  });

  test('HousingSocietyRepository.buildSocietyPayload matches Web HousingSocieties and Postgres schema', () {
    final model = HousingSocietyModel(
      id: 'soc-123',
      name: '',
      nameMarathi: 'गोकुळधाम सोसायटी',
      nameEnglish: 'Gokuldham Society',
      chairmanName: 'Aatmaram Bhide',
      chairmanMobile: '9876543210',
      secretaryName: 'Popatlal Pandey',
      secretaryMobile: '9123456789',
      voterCount: 350,
      favourableVoterCount: 210,
      area: 'Powder Gali',
      address: 'Goregaon East, Near Station',
      notes: 'Parking & streetlight issue',
      status: 'Active',
      createdAt: DateTime(2026, 4, 10),
    );

    final insertPayload = HousingSocietyRepository.buildSocietyPayload(
      model,
      tenantId: 'tenant-12',
      forUpdate: false,
    );

    expect(insertPayload.containsKey('id'), isFalse);
    expect(insertPayload['tenant_id'], 'tenant-12');
    expect(insertPayload['name'], 'गोकुळधाम सोसायटी');
    expect(insertPayload['name_marathi'], 'गोकुळधाम सोसायटी');
    expect(insertPayload['name_english'], 'Gokuldham Society');
    expect(insertPayload['chairman_name'], 'Aatmaram Bhide');
    expect(insertPayload['chairman_mobile'], '9876543210');
    expect(insertPayload['secretary_name'], 'Popatlal Pandey');
    expect(insertPayload['secretary_mobile'], '9123456789');
    expect(insertPayload['voter_count'], 350);
    expect(insertPayload['favourable_voter_count'], 210);
    expect(insertPayload['area'], 'Powder Gali');
    expect(insertPayload['address'], 'Goregaon East, Near Station');
    expect(insertPayload['notes'], 'Parking & streetlight issue');
    expect(insertPayload['status'], 'Active');

    final updatePayload = HousingSocietyRepository.buildSocietyPayload(
      HousingSocietyModel(
        id: 'soc-123',
        name: 'Updated Society',
        nameMarathi: '',
        nameEnglish: 'Updated Society',
        chairmanName: 'Chairman',
        chairmanMobile: '',
        secretaryName: '',
        secretaryMobile: '',
        voterCount: 100,
        favourableVoterCount: 50,
        area: 'Ward Area',
        address: '',
        notes: '',
        status: '',
        createdAt: DateTime(2026, 4, 10),
      ),
      tenantId: 'tenant-12',
      forUpdate: true,
    );

    expect(updatePayload.containsKey('id'), isFalse);
    expect(updatePayload.containsKey('tenant_id'), isFalse);
    expect(updatePayload['name_marathi'], 'Updated Society');
    expect(updatePayload['status'], 'Active');
  });

  test('VoterApplicationsRepository.buildApplicationPayload matches Web VoterForms and Postgres schema', () {
    final insertModel = VoterApplicationModel(
      id: '',
      voterId: '45219',
      applicantName: 'Sagar R. Shinde',
      applicantMobile: '+91 98220-12345',
      formType: 'Form 6 (New Voter)',
      status: 'Pending',
      notes: 'ECI Ref: ECI-2026-01',
      createdAt: DateTime(2026, 4, 15),
    );

    final insertPayload = VoterApplicationsRepository.buildApplicationPayload(
      insertModel,
      tenantId: 'tenant-12',
      userId: 'user-99',
      forUpdate: false,
    );

    expect(insertPayload.containsKey('id'), isFalse);
    expect(insertPayload.containsKey('created_at'), isFalse);
    expect(insertPayload['tenant_id'], 'tenant-12');
    expect(insertPayload['created_by'], 'user-99');
    expect(insertPayload['voter_id'], 45219);
    expect(insertPayload['applicant_name'], 'Sagar R. Shinde');
    expect(insertPayload['applicant_mobile'], '919822012345');
    expect(insertPayload['form_type'], 'Form 6');
    expect(insertPayload['status'], 'Pending');
    expect(insertPayload['notes'], 'ECI Ref: ECI-2026-01');

    final updateModel = VoterApplicationModel(
      id: 'app-uuid-1',
      voterId: '',
      applicantName: 'Updated Applicant',
      applicantMobile: '',
      formType: 'Search',
      status: 'Approved',
      notes: '',
      createdAt: DateTime(2026, 4, 15),
    );

    final updatePayload = VoterApplicationsRepository.buildApplicationPayload(
      updateModel,
      tenantId: 'tenant-12',
      userId: 'user-99',
      forUpdate: true,
    );

    expect(updatePayload.containsKey('id'), isFalse);
    expect(updatePayload.containsKey('tenant_id'), isFalse);
    expect(updatePayload.containsKey('created_by'), isFalse);
    expect(updatePayload['voter_id'], isNull);
    expect(updatePayload['applicant_mobile'], isNull);
    expect(updatePayload['notes'], isNull);
    expect(updatePayload['form_type'], 'Search');
    expect(updatePayload['status'], 'Approved');
    expect(VoterApplicationsRepository.normalizeFormType('Form 7 (Deletion)'), 'Form 7');
    expect(VoterApplicationsRepository.normalizeFormType('Form 8 (Correction)'), 'Form 8');
  });

  test('ConferenceRepository.buildCreatePayload matches Web ConferenceRoom and Postgres schema', () {
    final link = ConferenceRepository.generateMeetLink('Ward Citizen Interaction');
    expect(link.startsWith('https://meet.jit.si/nagarsevak-ward-citizen-interaction-'), isTrue);

    final scheduledAt = DateTime.utc(2026, 5, 20, 14, 30);
    final payload = ConferenceRepository.buildCreatePayload(
      title: '  Ward Citizen Interaction  ',
      meetLink: link,
      scheduledAt: scheduledAt,
      notes: '  Discuss water supply  ',
      tenantId: 'tenant-12',
      userId: 'user-77',
    );

    expect(payload.containsKey('id'), isFalse);
    expect(payload['tenant_id'], 'tenant-12');
    expect(payload['created_by'], 'user-77');
    expect(payload['title'], 'Ward Citizen Interaction');
    expect(payload['meet_link'], link);
    expect(payload['scheduled_at'], scheduledAt.toIso8601String());
    expect(payload['notes'], 'Discuss water supply');
    expect(payload['status'], 'scheduled');
    expect(payload['invited_count'], 0);

    final emptyNotesPayload = ConferenceRepository.buildCreatePayload(
      title: 'Quick Sync',
      meetLink: link,
      scheduledAt: scheduledAt,
      notes: '   ',
      status: 'ACTIVE',
      invitedCount: 12,
      tenantId: 'tenant-12',
    );

    expect(emptyNotesPayload['notes'], isNull);
    expect(emptyNotesPayload['status'], 'active');
    expect(emptyNotesPayload['invited_count'], 12);
    expect(emptyNotesPayload.containsKey('created_by'), isFalse);
  });
}

