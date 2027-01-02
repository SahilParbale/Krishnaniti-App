import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/localization/app_translations.dart';
import '../../../core/services/cloudflare_r2_storage_transport.dart';
import '../../../core/services/form_draft_service.dart';
import '../../widgets/draft_status_banner.dart';
import '../../../core/services/realtime_sync_service.dart';
import '../../../core/services/storage_cap_guard.dart';
import '../../../core/services/translation_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../providers/language_provider.dart';
import '../../../data/models/complaint_model.dart';
import '../../../data/models/staff_model.dart';
import '../../../data/repositories/complaints_repository.dart';
import '../../../data/repositories/team_repository.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/app_modal_sheet.dart';
import '../../widgets/app_required_fields_dialog.dart';
import '../../widgets/app_image_picker.dart';
import '../../widgets/app_dropdown.dart';
import '../../widgets/app_pdf_button.dart';
import '../../widgets/app_pagination_bar.dart';
import '../../widgets/complaint_video_player.dart';
import 'complaint_report_generator.dart';

class ComplaintDetailScreen extends ConsumerStatefulWidget {
  final ComplaintModel complaint;
  final VoidCallback? onBack;

  const ComplaintDetailScreen({
    super.key,
    required this.complaint,
    this.onBack,
  });

  @override
  ConsumerState<ComplaintDetailScreen> createState() => _ComplaintDetailScreenState();
}

class _ComplaintDetailScreenState extends ConsumerState<ComplaintDetailScreen> {
  late ComplaintModel _complaint;
  List<StaffModel> _staffList = [];
  bool _isLoadingStaff = true;
  String? _assignedStaffId;
  int _updatePage = 1;
  static const int _updatePageSize = 5;
  final Set<String> _deletingAttachmentKeys = {};
  StreamSubscription<String>? _realtimeSub;

  int get _totalUpdatePages {
    final count = _complaint.progressUpdates.length;
    return (count / _updatePageSize).ceil() < 1 ? 1 : (count / _updatePageSize).ceil();
  }

  List<ComplaintProgressUpdate> get _pagedUpdates {
    final list = _complaint.progressUpdates;
    final startIndex = (_updatePage - 1) * _updatePageSize;
    if (startIndex >= list.length) return [];
    final endIndex = min(startIndex + _updatePageSize, list.length);
    return list.sublist(startIndex, endIndex);
  }

  @override
  void initState() {
    super.initState();
    _complaint = widget.complaint;
    _assignedStaffId = _complaint.assignedTo;
    _resolveInitialAttachments();
    _loadInitialData();
    _realtimeSub = RealtimeSyncService.instance.listen(
      const ['complaints', 'personal_requests', 'area_problems'],
      () {
        if (mounted) _refreshComplaint();
      },
    );
  }

  @override
  void dispose() {
    _realtimeSub?.cancel();
    super.dispose();
  }

  Future<void> _resolveInitialAttachments() async {
    try {
      final resolved = await _resolveComplaintAttachments(_complaint);
      if (mounted) {
        setState(() {
          _complaint = resolved;
        });
      }
    } catch (_) {}
  }

  String _canonicalAttachmentKey(String url) {
    final r2Key = CloudflareR2MediaStorageTransport.tryExtractR2Key(url);
    if (r2Key != null) return r2Key;
    final noQuery = url.trim().split('#').first.split('?').first.trim();
    if (noQuery.isEmpty) return '';
    for (final marker in const ['/object/sign/documents/', '/object/public/documents/']) {
      final idx = noQuery.indexOf(marker);
      if (idx != -1) {
        return noQuery.substring(idx + marker.length);
      }
    }
    return noQuery;
  }

  Future<ComplaintModel> _resolveComplaintAttachments(ComplaintModel complaint) async {
    final service = SupabaseService.instance;
    final resolvedCache = <String, String>{};

    Future<String> signIfNeeded(String raw) async {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return '';
      if (trimmed.startsWith('http://') ||
          trimmed.startsWith('https://') ||
          trimmed.startsWith('data:') ||
          trimmed.startsWith('blob:')) {
        return trimmed;
      }
      return resolvedCache[trimmed] ??=
          await service.getSignedStorageUrl(trimmed, bucket: 'documents');
    }

    final resolvedAttachments = <ComplaintAttachment>[];

    for (final att in complaint.attachments) {
      if (att.url.trim().isEmpty) continue;
      final url = await signIfNeeded(att.url);
      resolvedAttachments.add(ComplaintAttachment(
        url: url,
        type: att.type,
        name: att.name,
        size: att.size,
        originalSize: att.originalSize,
      ));
    }

    String? resolvedImageUrl = complaint.imageUrl;
    if (resolvedImageUrl != null && resolvedImageUrl.trim().isNotEmpty) {
      resolvedImageUrl = await signIfNeeded(resolvedImageUrl);
    }

    final resolvedPhotos = <String>[];
    for (final p in complaint.photos) {
      if (p.trim().isEmpty) continue;
      resolvedPhotos.add(await signIfNeeded(p));
    }

    return complaint.copyWith(
      attachments: resolvedAttachments,
      imageUrl: resolvedImageUrl,
      photos: resolvedPhotos,
    );
  }

  Future<void> _loadInitialData() async {
    // 1. Fetch Staff list first & independently (matching Staff screen / TeamRepository)
    try {
      final repo = ref.read(complaintsRepoProvider);
      var staff = await repo.getStaffList(forceRefresh: true);

      if (staff.isEmpty) {
        // Fallback to TeamRepository (powers the My Team / Staff screen)
        final teamMembers = await ref.read(teamRepoProvider).getTeamMembers();
        if (teamMembers.isNotEmpty) {
          staff = teamMembers
              .map((m) => StaffModel(
                    id: m.id,
                    name: m.displayName,
                    role: m.role,
                    mobile: m.mobile,
                    email: m.email,
                    tenantId: m.tenantId,
                  ))
              .toList();
        }
      }

      if (mounted) {
        setState(() {
          _staffList = staff;
          _isLoadingStaff = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingStaff = false);
      }
    }

    // 2. Fetch fresh complaint details & attachments
    try {
      final repo = ref.read(complaintsRepoProvider);
      final fresh = await repo.getComplaintById(_complaint.id);
      if (mounted) {
        final complaintToUse = fresh ?? _complaint;
        final resolvedComplaint = await _resolveComplaintAttachments(complaintToUse);

        setState(() {
          _complaint = resolvedComplaint;
          _assignedStaffId = resolvedComplaint.assignedTo ?? _assignedStaffId;
        });
      }
    } catch (_) {}
  }

  Future<void> _refreshComplaint() async {
    try {
      final repo = ref.read(complaintsRepoProvider);
      final freshFuture = repo.getComplaintById(_complaint.id);
      final staffFuture = repo.getStaffList(forceRefresh: true);

      final results = await Future.wait([freshFuture, staffFuture]);
      final fresh = results[0] as ComplaintModel?;
      final staff = results[1] as List<StaffModel>;

      if (mounted) {
        final resolvedComplaint = fresh != null ? await _resolveComplaintAttachments(fresh) : _complaint;
        setState(() {
          if (staff.isNotEmpty) _staffList = staff;
          _complaint = resolvedComplaint;
          _assignedStaffId = resolvedComplaint.assignedTo ?? _assignedStaffId;
        });
      }
    } catch (_) {}
  }

  // Helper to resolve staff name
  String get _currentAssignedStaffName {
    if (_complaint.assignedStaffName != null && _complaint.assignedStaffName!.isNotEmpty) {
      return _complaint.assignedStaffName!;
    }
    if (_assignedStaffId != null) {
      final found = _staffList.where((s) => s.id == _assignedStaffId);
      if (found.isNotEmpty) return found.first.name;
    }
    return '';
  }

  String get _currentAssignedStaffMobile {
    if (_complaint.assignedStaffMobile != null && _complaint.assignedStaffMobile!.isNotEmpty) {
      return _complaint.assignedStaffMobile!;
    }
    if (_assignedStaffId != null) {
      final found = _staffList.where((s) => s.id == _assignedStaffId);
      if (found.isNotEmpty && found.first.mobile != null) return found.first.mobile!;
    }
    return '';
  }

  String _currentAddedByStaffName(String lang) {
    if (_complaint.addedByStaffName != null && _complaint.addedByStaffName!.trim().isNotEmpty) {
      return _complaint.addedByStaffName!.trim();
    }
    final staffId = _complaint.addedByStaffId?.trim() ?? '';
    if (staffId.isNotEmpty) {
      final found = _staffList.where((s) => s.id == staffId);
      if (found.isNotEmpty && found.first.name.trim().isNotEmpty) {
        return found.first.name.trim();
      }
      return AppTranslations.pick(lang, en: 'Unknown Staff', mr: 'अज्ञात कर्मचारी', hi: 'अज्ञात कर्मचारी');
    }
    return '';
  }

  // 1. Assign Staff Action
  Future<void> _assignStaff(StaffModel staff) async {
    setState(() {
      _assignedStaffId = staff.id;
      _complaint = _complaint.copyWith(
        assignedTo: staff.id,
        assignedStaffName: staff.name,
        assignedStaffMobile: staff.mobile,
        status: 'Assigned',
      );
    });

    try {
      await ref.read(complaintsRepoProvider).assignStaff(
            _complaint.id,
            staff.id,
            staffMobile: staff.mobile,
            staffName: staff.name,
          );
    } catch (_) {}

    if (mounted) {
      final lang = ref.read(appLanguageProvider);
      final localizedStaffName = await DynamicTranslationService.translateOrRaw(
        staff.name,
        lang,
        isName: true,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppTranslations.pick(
              lang,
              en: 'Staff "$localizedStaffName" assigned successfully',
              mr: 'कर्मचारी "$localizedStaffName" यशस्वीरित्या नियुक्त केले',
              hi: 'कर्मचारी "$localizedStaffName" सफलतापूर्वक सौंपा गया',
            ),
          ),
          backgroundColor: const Color(0xFF0284C7),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  // 2. Add / Update Status Modal (Responsive: Dialog on Desktop matching StatusUpdateModal.tsx, Sheet on Mobile)
  void _openStatusModal({required String mode, bool showStatusSelector = false}) {
    final isDesktop = MediaQuery.of(context).size.width >= 768;
    final lang = ref.read(appLanguageProvider);
    if (isDesktop) {
      showDialog(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.45),
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
          child: Container(
            width: 520,
            constraints: const BoxConstraints(maxHeight: 740),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 36,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: _StatusUpdateBottomSheet(
              complaintId: _complaint.id,
              tenantId: _complaint.tenantId,
              initialMode: mode,
              showStatusSelector: showStatusSelector,
              complaintTitle: _complaint.title,
              isDesktop: true,
              lang: lang,
              onSubmit: (note, status, images) async {
                Navigator.pop(ctx);
                await _handleSaveProgressLog(note, status, images);
              },
            ),
          ),
        ),
      );
    } else {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => _StatusUpdateBottomSheet(
          complaintId: _complaint.id,
          tenantId: _complaint.tenantId,
          initialMode: mode,
          showStatusSelector: showStatusSelector,
          complaintTitle: _complaint.title,
          isDesktop: false,
          lang: lang,
          onSubmit: (note, status, images) async {
            Navigator.pop(ctx);
            await _handleSaveProgressLog(note, status, images);
          },
        ),
      );
    }
  }

  Future<void> _handleSaveProgressLog(String note, String status, List<ComplaintAttachment> images) async {
    final user = ref.read(currentUserProvider);
    final updaterName = user?.name ?? user?.email ?? 'Staff Member';
    final timestamp = DateTime.now();

    final newLog = ComplaintProgressUpdate(
      note: note,
      status: status,
      timestamp: timestamp,
      updatedBy: updaterName,
      images: images,
    );

    setState(() {
      final currentUpdates = List<ComplaintProgressUpdate>.from(_complaint.progressUpdates)..add(newLog);
      _complaint = _complaint.copyWith(
        status: status,
        progressUpdates: currentUpdates,
        workInProgress: status == 'InProgress' ? newLog : _complaint.workInProgress,
        resolutionDetails: status == 'Resolved' ? newLog : _complaint.resolutionDetails,
      );
    });

    try {
      await ref.read(complaintsRepoProvider).addProgressLog(
            complaintId: _complaint.id,
            note: note,
            status: status,
            updatedBy: updaterName,
            images: images,
          );
    } catch (_) {}

    if (mounted) {
      final lang = ref.read(appLanguageProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status == 'InProgress'
                ? AppTranslations.pick(
                    lang,
                    en: 'Work marked in progress with notes & photos!',
                    mr: 'कामाची प्रगती यशस्वीरित्या नोंदवली!',
                    hi: 'कार्य प्रगति सफलतापूर्वक दर्ज की गई!',
                  )
                : AppTranslations.pick(
                    lang,
                    en: 'Complaint marked as resolved with completion notes & photos!',
                    mr: 'तक्रार यशस्वीरित्या निवारण म्हणून नोंदवली!',
                    hi: 'शिकायत सफलतापूर्वक हल के रूप में दर्ज की गई!',
                  ),
          ),
          backgroundColor: status == 'Resolved' ? const Color(0xFF16A34A) : const Color(0xFF0284C7),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  // 3. Edit Existing Progress Log (Responsive: Dialog on Desktop matching EditLogModal.tsx, Sheet on Mobile)
  void _openEditLogModal(int index, ComplaintProgressUpdate update) {
    final isDesktop = MediaQuery.of(context).size.width >= 768;
    final lang = ref.read(appLanguageProvider);
    if (isDesktop) {
      showDialog(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.45),
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
          child: Container(
            width: 520,
            constraints: const BoxConstraints(maxHeight: 740),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 36,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: _EditLogBottomSheet(
              complaintId: _complaint.id,
              tenantId: _complaint.tenantId,
              logIndex: index,
              initialStatus: update.status,
              initialNote: update.note,
              initialImages: update.images,
              isDesktop: true,
              lang: lang,
              onSubmit: (note, status, images) async {
                Navigator.pop(ctx);
                final user = ref.read(currentUserProvider);
                final updaterName = user?.name ?? user?.email ?? update.updatedBy ?? 'Staff';

                setState(() {
                  final list = List<ComplaintProgressUpdate>.from(_complaint.progressUpdates);
                  if (index >= 0 && index < list.length) {
                    list[index] = ComplaintProgressUpdate(
                      note: note,
                      status: status,
                      timestamp: list[index].timestamp,
                      updatedBy: updaterName,
                      images: images,
                    );
                  }
                  _complaint = _complaint.copyWith(progressUpdates: list);
                });

                try {
                  await ref.read(complaintsRepoProvider).editProgressLog(
                        complaintId: _complaint.id,
                        logIndex: index,
                        note: note,
                        status: status,
                        updatedBy: updaterName,
                        images: images,
                      );
                } catch (_) {}
              },
            ),
          ),
        ),
      );
    } else {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => _EditLogBottomSheet(
          complaintId: _complaint.id,
          tenantId: _complaint.tenantId,
          logIndex: index,
          initialStatus: update.status,
          initialNote: update.note,
          initialImages: update.images,
          isDesktop: false,
          lang: lang,
          onSubmit: (note, status, images) async {
            Navigator.pop(ctx);
            final user = ref.read(currentUserProvider);
            final updaterName = user?.name ?? user?.email ?? update.updatedBy ?? 'Staff';

            setState(() {
              final list = List<ComplaintProgressUpdate>.from(_complaint.progressUpdates);
              if (index >= 0 && index < list.length) {
                list[index] = ComplaintProgressUpdate(
                  note: note,
                  status: status,
                  timestamp: list[index].timestamp,
                  updatedBy: updaterName,
                  images: images,
                );
              }
              _complaint = _complaint.copyWith(progressUpdates: list);
            });

            try {
              await ref.read(complaintsRepoProvider).editProgressLog(
                    complaintId: _complaint.id,
                    logIndex: index,
                    note: note,
                    status: status,
                    updatedBy: updaterName,
                    images: images,
                  );
            } catch (_) {}
          },
        ),
      );
    }
  }

  // 4. Delete Log Confirmation (Desktop Dialog matching web vs Mobile AlertDialog)
  void _openDeleteLogDialog(int index) {
    final lang = ref.read(appLanguageProvider);
    final isDesktop = MediaQuery.of(context).size.width >= 768;
    final deleteTitle = AppTranslations.pick(
      lang,
      en: 'Delete Progress Log?',
      mr: 'प्रगती नोंद हटवायची का?',
      hi: 'प्रगति विवरण हटाएं?',
    );
    final deleteDesc = AppTranslations.pick(
      lang,
      en: 'Are you sure you want to delete this progress log? This action cannot be undone.',
      mr: 'तुम्हाला ही प्रगती नोंद कायमची हटवायची आहे का? ही क्रिया पूर्ववत करता येणार नाही.',
      hi: 'क्या आप इस प्रगति विवरण को हटाना चाहते हैं? यह क्रिया पूर्ववत नहीं की जा सकती।',
    );
    final cancelText = AppTranslations.pick(lang, en: 'Cancel', mr: 'रद्द करा', hi: 'रद्द करें');
    final deleteText = AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'हटाएं');

    if (isDesktop) {
      showDialog(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.45),
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: Container(
            width: 380,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFEE2E2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626), size: 26),
                ),
                const SizedBox(height: 14),
                Text(
                  deleteTitle,
                  style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                ),
                const SizedBox(height: 8),
                Text(
                  deleteDesc,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B), height: 1.4),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                        child: Text(cancelText, style: const TextStyle(color: Color(0xFF475569))),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFDC2626),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          elevation: 0,
                        ),
                        onPressed: () async {
                          Navigator.pop(ctx);
                          setState(() {
                            final list = List<ComplaintProgressUpdate>.from(_complaint.progressUpdates);
                            if (index >= 0 && index < list.length) {
                              list.removeAt(index);
                            }
                            _complaint = _complaint.copyWith(progressUpdates: list);
                          });
                          try {
                            await ref.read(complaintsRepoProvider).deleteProgressLog(
                                  complaintId: _complaint.id,
                                  logIndex: index,
                                );
                          } catch (_) {}
                        },
                        child: Text(deleteText, style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      return;
    }

    // Mobile fallback
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                color: Color(0xFFFEF2F2),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626), size: 20),
            ),
            const SizedBox(width: 10),
            Text(
              deleteTitle,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: Text(
          deleteDesc,
          style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(cancelText),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              setState(() {
                final list = List<ComplaintProgressUpdate>.from(_complaint.progressUpdates);
                if (index >= 0 && index < list.length) {
                  list.removeAt(index);
                }
                _complaint = _complaint.copyWith(progressUpdates: list);
              });
              try {
                await ref.read(complaintsRepoProvider).deleteProgressLog(
                      complaintId: _complaint.id,
                      logIndex: index,
                    );
              } catch (_) {}
            },
            child: Text(deleteText),
          ),
        ],
      ),
    );
  }

  // 5. Edit Ticket Modal (Desktop modal dialog matching web vs Mobile AlertDialog)
  void _openEditTicketModal() {
    final lang = ref.read(appLanguageProvider);
    final isDesktop = MediaQuery.of(context).size.width >= 768;
    final descController = TextEditingController(text: _complaint.description.isNotEmpty ? _complaint.description : _complaint.title);
    String selectedCategory = _complaint.category;

    final categories = ['Complaint', 'Help', 'Suggestion', 'Other', 'Personal Help', 'StreetLight', 'Cleaning', 'Water', 'Road', 'Drainage'];
    if (!categories.contains(selectedCategory)) {
      categories.insert(0, selectedCategory);
    }

    final initialCategory = selectedCategory;
    final draft = FormDraftBinding(
      draftKey: 'complaint_edit_${_complaint.id}',
      tenantId: _complaint.tenantId,
      controllers: {'desc': descController},
      extraValues: () => {'category': selectedCategory},
      restoreExtra: (extra) {
        if (extra['category'] is String && extra['category'].toString().isNotEmpty) {
          selectedCategory = extra['category'].toString();
        }
      },
      hasExtraChanges: () => selectedCategory != initialCategory,
      resetExtra: () => selectedCategory = initialCategory,
    );
    draft.attachAndRestore();
    var modalAlive = true;

    final modalTitle = AppTranslations.pick(
      lang,
      en: 'Edit Ticket Details',
      mr: 'तिकीट तपशील संपादित करा',
      hi: 'शिकायत विवरण संपादित करें',
    );
    final descLabel = AppTranslations.pick(
      lang,
      en: 'Problem / Request Description',
      mr: 'समस्या / विनंती तपशील',
      hi: 'समस्या का विवरण',
    );
    final descHint = AppTranslations.pick(
      lang,
      en: 'Enter complaint description...',
      mr: 'तक्रारीचे सविस्तर वर्णन प्रविष्ट करा...',
      hi: 'शिकायत का विस्तृत विवरण दर्ज करें...',
    );
    final catLabel = AppTranslations.pick(lang, en: 'Category', mr: 'वर्ग / प्रकार', hi: 'श्रेणी');
    final catTitle = AppTranslations.pick(lang, en: 'Select Category', mr: 'वर्गवारी निवडा', hi: 'श्रेणी चुनें');
    final cancelText = AppTranslations.pick(lang, en: 'Cancel', mr: 'रद्द करा', hi: 'रद्द करें');
    final saveText = AppTranslations.pick(lang, en: 'Save Changes', mr: 'बदल जतन करा', hi: 'परिवर्तन सहेजें');

    if (isDesktop) {
      showDialog(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.45),
        builder: (dialogCtx) => StatefulBuilder(
          builder: (ctx, setModalState) {
            draft.onChanged = () {
              if (modalAlive && ctx.mounted) setModalState(() {});
            };
            return Dialog(
            backgroundColor: Colors.transparent,
            elevation: 0,
            insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
            child: Container(
              width: 540,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.16),
                    blurRadius: 36,
                    offset: const Offset(0, 16),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
                    decoration: const BoxDecoration(
                      color: Color(0xFFF8FAFC),
                      border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE0F2FE),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.edit_outlined, color: Color(0xFF0284C7), size: 18),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              modalTitle,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 20, color: Color(0xFF64748B)),
                          onPressed: () => Navigator.pop(dialogCtx),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DraftStatusBanner(
                          visible: draft.hasDraft,
                          lang: lang,
                          onClear: () => draft.clearDraft(),
                        ),
                        Text(
                          descLabel,
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: descController,
                          maxLines: 4,
                          style: const TextStyle(fontSize: 13),
                          decoration: InputDecoration(
                            hintText: descHint,
                            hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            contentPadding: const EdgeInsets.all(12),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF0284C7), width: 1.5)),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          catLabel,
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                        ),
                        const SizedBox(height: 6),
                        AppDropdown<String>(
                          title: catTitle,
                          value: selectedCategory,
                          items: categories
                              .map((c) => DropdownMenuItem(value: c, child: Text(AppTranslations.getComplaintType(c, lang), style: const TextStyle(fontSize: 13))))
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setModalState(() => selectedCategory = val);
                              draft.notifyChanged();
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                    decoration: const BoxDecoration(
                      color: Color(0xFFF8FAFC),
                      border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton(
                          onPressed: () => Navigator.pop(dialogCtx),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                          ),
                          child: Text(cancelText, style: const TextStyle(fontSize: 13, color: Color(0xFF475569))),
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0284C7),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                            elevation: 0,
                          ),
                          onPressed: () async {
                            final newText = descController.text.trim();
                            await draft.markSubmitted();
                            Navigator.pop(dialogCtx);
                            if (newText.isNotEmpty) {
                              setState(() {
                                _complaint = _complaint.copyWith(
                                  description: newText,
                                  title: newText.split('\n').first,
                                  category: selectedCategory,
                                );
                              });
                              try {
                                await ref.read(complaintsRepoProvider).updateComplaint(
                                      complaintId: _complaint.id,
                                      problem: newText,
                                      category: selectedCategory,
                                    );
                              } catch (_) {}
                            }
                          },
                          child: Text(saveText, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
          },
        ),
      ).whenComplete(() {
        modalAlive = false;
        draft.dispose();
      });
      return;
    }

    // Mobile view AlertDialog
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          draft.onChanged = () {
            if (modalAlive && ctx.mounted) setModalState(() {});
          };
          return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            modalTitle,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DraftStatusBanner(
                  visible: draft.hasDraft,
                  lang: lang,
                  onClear: () => draft.clearDraft(),
                ),
                Text(
                  descLabel,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: descController,
                  maxLines: 4,
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    hintText: descHint,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                    ),
                    contentPadding: const EdgeInsets.all(12),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  catLabel,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
                ),
                const SizedBox(height: 6),
                AppDropdown<String>(
                  title: catTitle,
                  value: selectedCategory,
                  items: categories
                      .map((c) => DropdownMenuItem(value: c, child: Text(AppTranslations.getComplaintType(c, lang), style: const TextStyle(fontSize: 13))))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setModalState(() => selectedCategory = val);
                      draft.notifyChanged();
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(cancelText),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () async {
                final newText = descController.text.trim();
                await draft.markSubmitted();
                Navigator.pop(ctx);
                if (newText.isNotEmpty) {
                  setState(() {
                    _complaint = _complaint.copyWith(
                      description: newText,
                      title: newText.split('\n').first,
                      category: selectedCategory,
                    );
                  });
                  try {
                    await ref.read(complaintsRepoProvider).updateComplaint(
                          complaintId: _complaint.id,
                          problem: newText,
                          category: selectedCategory,
                        );
                  } catch (_) {}
                }
              },
              child: Text(saveText),
            ),
          ],
        );
        },
      ),
    ).whenComplete(() {
      modalAlive = false;
      draft.dispose();
    });
  }

  // 6. Delete Ticket Confirmation (Desktop Dialog matching web vs Mobile AlertDialog)
  void _openDeleteTicketDialog() {
    final lang = ref.read(appLanguageProvider);
    final isDesktop = MediaQuery.of(context).size.width >= 768;
    final deleteTitle = AppTranslations.pick(
      lang,
      en: 'Delete Complaint?',
      mr: 'तक्रार हटवायची का?',
      hi: 'शिकायत हटाएं?',
    );
    final deleteDesc = AppTranslations.pick(
      lang,
      en: 'Are you sure you want to delete this complaint? This action cannot be undone.',
      mr: 'तुम्हाला ही तक्रार कायमची हटवायची आहे का? ही क्रिया पूर्ववत करता येणार नाही.',
      hi: 'क्या आप निश्चित रूप से इस शिकायत को हटाना चाहते हैं? यह क्रिया पूर्ववत नहीं की जा सकती।',
    );
    final cancelText = AppTranslations.pick(lang, en: 'Cancel', mr: 'रद्द करा', hi: 'रद्द करें');
    final deleteText = AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'शिकायत हटाएं');

    if (isDesktop) {
      showDialog(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.45),
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: Container(
            width: 380,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFEE2E2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626), size: 26),
                ),
                const SizedBox(height: 14),
                Text(
                  deleteTitle,
                  style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                ),
                const SizedBox(height: 8),
                Text(
                  deleteDesc,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B), height: 1.4),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                        child: Text(cancelText, style: const TextStyle(color: Color(0xFF475569))),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFDC2626),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          elevation: 0,
                        ),
                        onPressed: () async {
                          Navigator.pop(ctx);
                          try {
                            await ref.read(complaintsRepoProvider).deleteComplaint(_complaint.id);
                          } catch (_) {}
                          if (mounted) {
                            if (widget.onBack != null) {
                              widget.onBack!();
                            } else {
                              Navigator.pop(context, true);
                            }
                          }
                        },
                        child: Text(deleteText, style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      return;
    }

    // Mobile view AlertDialog
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                color: Color(0xFFFEF2F2),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626), size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                deleteTitle,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: Text(
          deleteDesc,
          style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(cancelText),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ref.read(complaintsRepoProvider).deleteComplaint(_complaint.id);
              } catch (_) {}
              if (mounted) {
                if (widget.onBack != null) {
                  widget.onBack!();
                } else {
                  Navigator.pop(context, true); // Pop back to list with refresh signal
                }
              }
            },
            child: Text(deleteText),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteComplaintAttachment(ComplaintAttachment att, String lang) async {
    final targetKey = _canonicalAttachmentKey(att.url);
    if (targetKey.isEmpty || _deletingAttachmentKeys.contains(targetKey)) return;

    final previous = _complaint;
    setState(() {
      _deletingAttachmentKeys.add(targetKey);
      final nextAttachments = _complaint.attachments
          .where((a) => _canonicalAttachmentKey(a.url) != targetKey)
          .toList();
      final nextPhotos = _complaint.photos
          .where((p) => _canonicalAttachmentKey(p) != targetKey)
          .toList();
      final currentImgKey = _complaint.imageUrl != null
          ? _canonicalAttachmentKey(_complaint.imageUrl!)
          : '';
      String? nextImageUrl = _complaint.imageUrl;
      var clearImageUrl = false;
      if (currentImgKey == targetKey) {
        final fallbackAtt = nextAttachments.where((a) => a.isImage).map((a) => a.url).firstOrNull;
        nextImageUrl = fallbackAtt ?? nextPhotos.firstOrNull;
        clearImageUrl = nextImageUrl == null;
      }
      final currentVidKey = _complaint.videoUrl != null
          ? _canonicalAttachmentKey(_complaint.videoUrl!)
          : '';
      final clearVideoUrl = currentVidKey == targetKey;

      _complaint = _complaint.copyWith(
        attachments: nextAttachments,
        photos: nextPhotos,
        imageUrl: nextImageUrl,
        clearImageUrl: clearImageUrl,
        clearVideoUrl: clearVideoUrl,
      );
    });

    try {
      final updated = await ref.read(complaintsRepoProvider).removeAttachmentFromComplaint(
            complaintId: _complaint.id,
            targetUrl: att.url,
          );
      if (updated != null && mounted) {
        final resolved = await _resolveComplaintAttachments(updated);
        if (mounted) {
          setState(() => _complaint = resolved);
        }
      }
      ref.read(complaintsRefreshProvider.notifier).bump();
      HapticFeedback.lightImpact();
    } catch (_) {
      if (mounted) {
        setState(() => _complaint = previous);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppTranslations.pick(
                lang,
                en: 'Failed to delete photo',
                mr: 'फोटो हटवताना त्रुटी आली',
                hi: 'फ़ोटो हटाने में त्रुटि हुई',
              ),
            ),
            backgroundColor: const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _deletingAttachmentKeys.remove(targetKey));
      }
    }
  }

  Future<void> _deleteProgressLogImage(
    int actualLogIndex,
    ComplaintProgressUpdate item,
    int imgIndex,
    String lang,
  ) async {
    if (actualLogIndex < 0 || actualLogIndex >= _complaint.progressUpdates.length) return;
    if (imgIndex < 0 || imgIndex >= item.images.length) return;

    final previous = _complaint;
    final nextImages = List<ComplaintAttachment>.from(item.images)..removeAt(imgIndex);
    final updatedItem = ComplaintProgressUpdate(
      note: item.note,
      status: item.status,
      images: nextImages,
      timestamp: item.timestamp,
      updatedBy: item.updatedBy,
    );
    final nextUpdates = List<ComplaintProgressUpdate>.from(_complaint.progressUpdates);
    nextUpdates[actualLogIndex] = updatedItem;

    setState(() {
      _complaint = _complaint.copyWith(progressUpdates: nextUpdates);
    });

    try {
      await ref.read(complaintsRepoProvider).editProgressLog(
            complaintId: _complaint.id,
            logIndex: actualLogIndex,
            note: item.note,
            status: item.status,
            updatedBy: item.updatedBy ?? '',
            images: nextImages,
          );
      ref.read(complaintsRefreshProvider.notifier).bump();
      HapticFeedback.lightImpact();
    } catch (_) {
      if (mounted) {
        setState(() => _complaint = previous);
      }
    }
  }

  // 7. Fullscreen Lightbox Image Viewer
  Future<void> _openLightbox(
    String rawUrl,
    String title, {
    Future<void> Function()? onDelete,
  }) async {
    final trimmedUrl = rawUrl.trim();
    if (trimmedUrl.isEmpty || !mounted) return;

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.92),
      builder: (ctx) {
        final size = MediaQuery.of(ctx).size;

        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Zoomable / Pannable Image (opens immediately and buffers inline while loading)
              SizedBox(
                width: size.width,
                height: size.height * 0.82,
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 5.0,
                  clipBehavior: Clip.none,
                  child: Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: _buildNetworkOrFileImage(
                        trimmedUrl,
                        fit: BoxFit.contain,
                        isLightbox: true,
                      ),
                    ),
                  ),
                ),
              ),

              // Delete & Close Buttons (top-right)
              Positioned(
                top: 8,
                right: 8,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onDelete != null) ...[
                      Material(
                        color: const Color(0xFFDC2626),
                        shape: const CircleBorder(),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(24),
                          onTap: () {
                            Navigator.pop(ctx);
                            onDelete();
                          },
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(Icons.delete_outline_rounded, color: Colors.white, size: 24),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Material(
                      color: Colors.black54,
                      shape: const CircleBorder(),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(24),
                        onTap: () => Navigator.pop(ctx),
                        child: const Padding(
                          padding: EdgeInsets.all(8),
                          child: Icon(Icons.close_rounded, color: Colors.white, size: 26),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Caption Badge (bottom)
              Positioned(
                bottom: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // Color theme generator based on Complaint Status (matching ComplaintDetail.tsx clsx logic)
  Color get _cardBgColor {
    final s = _complaint.status.toLowerCase();
    if (s == 'resolved' || s == 'closed') return const Color(0xFFF0FDF4); // bg-green-50
    if (s == 'inprogress' || s == 'assigned') return const Color(0xFFFEFCE8); // bg-yellow-50
    if (s == 'pending') return const Color(0xFFFEF2F2); // bg-red-50
    return Colors.white;
  }

  Color get _cardBorderColor {
    final s = _complaint.status.toLowerCase();
    if (s == 'resolved' || s == 'closed') return const Color(0xFF86EFAC); // border-green-300
    if (s == 'inprogress' || s == 'assigned') return const Color(0xFFFDE047); // border-yellow-300
    if (s == 'pending') return const Color(0xFFFCA5A5); // border-red-300
    return const Color(0xFFE2E8F0);
  }

  String _backButtonText(String lang) {
    if (_complaint.id.startsWith('ap-')) {
      return AppTranslations.pick(
        lang,
        en: 'Back to Ward Problems',
        mr: 'प्रभाग समस्यांकडे परत',
        hi: 'वार्ड समस्याओं पर वापस जाएं',
      );
    } else if (_complaint.id.startsWith('pr-')) {
      return AppTranslations.pick(
        lang,
        en: 'Back to Personal Requests',
        mr: 'वैयक्तिक विनंत्यांकडे परत',
        hi: 'व्यक्तिगत अनुरोधों पर वापस जाएं',
      );
    } else {
      return AppTranslations.pick(
        lang,
        en: 'Back to Complaints',
        mr: 'मागे जा',
        hi: 'शिकायतों पर वापस जाएं',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final user = ref.watch(currentUserProvider);
    final isAdminOrStaff = user?.role == 'admin' || user?.role == 'staff' || true; // Full access for nagarsevak app

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0xFFF8FAFC),
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: SafeArea(
          child: Column(
            children: [
              // Enhanced Header Bar with Back, Edit, and Delete (Responsive, matching web)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8FAFC),
                  border: Border(
                    bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1),
                  ),
                ),
                child: LayoutBuilder(
                  builder: (context, headerConstraints) {
                    final isWide = headerConstraints.maxWidth >= 600;

                    return Row(
                      children: [
                        // Back Button with circular icon
                        InkWell(
                          onTap: () {
                            if (widget.onBack != null) {
                              widget.onBack!();
                            } else {
                              Navigator.maybePop(context);
                            }
                          },
                          borderRadius: BorderRadius.circular(20),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: const Color(0xFFCBD5E1)),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x0A000000),
                                        blurRadius: 4,
                                        offset: Offset(0, 1),
                                      ),
                                    ],
                                  ),
                                  child: const Icon(Icons.arrow_back_rounded, size: 16, color: Color(0xFF475569)),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _backButtonText(lang),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        const Spacer(),

                        // Edit, PDF Docket & Delete Actions
                        if (isAdminOrStaff)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isWide)
                                AppPdfButton.outlined(
                                  label: AppTranslations.getDownloadReport(lang),
                                  tooltip: AppTranslations.getDownloadReport(lang),
                                  onPressed: () => ComplaintReportGenerator.generateAndPrintSingleComplaintDocket(_complaint, lang: lang),
                                )
                              else
                                AppPdfButton.icon(
                                  tooltip: AppTranslations.getDownloadReport(lang),
                                  onPressed: () => ComplaintReportGenerator.generateAndPrintSingleComplaintDocket(_complaint, lang: lang),
                                ),
                              const SizedBox(width: 8),
                              if (isWide) ...[
                                OutlinedButton.icon(
                                  onPressed: _openEditTicketModal,
                                  icon: const Icon(Icons.edit_outlined, size: 15, color: Color(0xFF475569)),
                                  label: Text(
                                    AppTranslations.pick(lang, en: 'Edit', mr: 'संपादित करा', hi: 'संपादित करें'),
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: _openDeleteTicketDialog,
                                  icon: const Icon(Icons.delete_outline_rounded, size: 15, color: Color(0xFFDC2626)),
                                  label: Text(
                                    AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'हटाएं'),
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFFDC2626)),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: const Color(0xFFFEF2F2),
                                    side: const BorderSide(color: Color(0xFFFECACA)),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                ),
                              ] else ...[
                                IconButton(
                                  onPressed: _openEditTicketModal,
                                  icon: const Icon(Icons.edit_outlined, size: 16, color: Color(0xFF475569)),
                                  tooltip: AppTranslations.pick(lang, en: 'Edit', mr: 'संपादित करा', hi: 'संपादित करें'),
                                  style: IconButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    padding: const EdgeInsets.all(7),
                                    minimumSize: const Size(32, 32),
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                IconButton(
                                  onPressed: _openDeleteTicketDialog,
                                  icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Color(0xFFDC2626)),
                                  tooltip: AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'हटाएं'),
                                  style: IconButton.styleFrom(
                                    backgroundColor: const Color(0xFFFEF2F2),
                                    side: const BorderSide(color: Color(0xFFFECACA)),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    padding: const EdgeInsets.all(7),
                                    minimumSize: const Size(32, 32),
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                ),
                              ],
                            ],
                          ),
                      ],
                    );
                  },
                ),
              ),

              // Main Scrollable Content (Matching ComplaintDetail.tsx responsive 2-column layout)
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _refreshComplaint,
                  color: const Color(0xFF0284C7),
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1200),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final isDesktop = constraints.maxWidth >= 850;

                            if (isDesktop) {
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Left Column (2/3 width): Ticket Overview + Progress History
                                  Expanded(
                                    flex: 2,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        _buildTicketOverviewCard(lang, isAdminOrStaff),
                                        const SizedBox(height: 20),
                                        _buildProgressHistorySection(lang, isAdminOrStaff),
                                        const SizedBox(height: 32),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 24),
                                  // Right Column (1/3 width): Manage Ticket Actions + Ticket Details
                                  Expanded(
                                    flex: 1,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        if (isAdminOrStaff) ...[
                                          _buildManageTicketCard(lang),
                                          const SizedBox(height: 20),
                                        ],
                                        _buildTicketDetailsCard(lang),
                                        const SizedBox(height: 32),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            }

                            // Mobile / Compact Layout: Single column stacked
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildTicketOverviewCard(lang, isAdminOrStaff),
                                const SizedBox(height: 16),
                                _buildProgressHistorySection(lang, isAdminOrStaff),
                                const SizedBox(height: 16),
                                if (isAdminOrStaff) ...[
                                  _buildManageTicketCard(lang),
                                  const SizedBox(height: 16),
                                ],
                                _buildTicketDetailsCard(lang),
                                const SizedBox(height: 32),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 1. Top Ticket Overview Card
  Widget _buildTicketOverviewCard(String lang, bool isAdminOrStaff) {
    final categoryText = _complaint.category;
    final isPr = _complaint.id.startsWith('pr-');
    final isAp = _complaint.id.startsWith('ap-');
    final isHelp = isPr || categoryText.toLowerCase().contains('help') || categoryText.toLowerCase().contains('personal');

    String typeLabel = categoryText;
    if (isPr || isHelp) {
      typeLabel = AppTranslations.pick(lang, en: 'Personal Help', mr: 'वैयक्तिक मदत', hi: 'व्यक्तिगत सहायता');
    } else if (isAp) {
      typeLabel = AppTranslations.pick(lang, en: 'Ward Problem', mr: 'प्रभाग समस्या', hi: 'वार्ड समस्या');
    } else if (categoryText.toLowerCase() == 'complaint') {
      typeLabel = AppTranslations.pick(lang, en: 'Complaint', mr: 'तक्रार', hi: 'शिकायत');
    } else {
      typeLabel = AppTranslations.getComplaintType(categoryText, lang);
    }

    return Container(
      decoration: BoxDecoration(
        color: _cardBgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _cardBorderColor, width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row: Category Pill & Status Badge
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        color: isHelp
                            ? const Color(0xFFF3E8FF)
                            : isAp
                                ? const Color(0xFFFEF3C7)
                                : const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        typeLabel,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isHelp
                              ? const Color(0xFF7E22CE)
                              : isAp
                                  ? const Color(0xFFD97706)
                                  : const Color(0xFF0369A1),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _buildStatusBadge(_complaint.status, lang),
            ],
          ),

          const SizedBox(height: 14),

          // Title with dynamic on-the-fly translation
          AppTranslatedText(
            _complaint.title,
            targetLanguage: lang,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
              height: 1.3,
            ),
          ),

          const SizedBox(height: 14),

          // Description Box with dynamic on-the-fly translation
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.6)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x05000000),
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: AppTranslatedText(
              _complaint.description.isNotEmpty ? _complaint.description : _complaint.title,
              targetLanguage: lang,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Color(0xFF334155),
                height: 1.5,
              ),
            ),
          ),

          // Attachments Section
          if (_complaint.attachments.isNotEmpty ||
              _complaint.photos.isNotEmpty ||
              _complaint.imageUrl != null ||
              _complaint.videoUrl != null) ...[
            const SizedBox(height: 16),
            _buildAttachmentsSection(lang, isAdminOrStaff),
          ],

          const SizedBox(height: 16),

          // Location & Date Footer (matching ComplaintDetail.tsx)
          Container(
            padding: const EdgeInsets.only(top: 14),
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: Color(0x18000000), width: 1),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Icon(Icons.location_on_outlined, size: 16, color: Color(0xFF64748B)),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Builder(
                          builder: (_) {
                            final rawLoc = (_complaint.location ?? _complaint.area ?? _complaint.ward)?.trim();
                            if (rawLoc == null || rawLoc.isEmpty) {
                              return Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'Prabhag Area',
                                  mr: 'प्रभाग परिसर',
                                  hi: 'वार्ड क्षेत्र',
                                ),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF475569),
                                ),
                                overflow: TextOverflow.ellipsis,
                              );
                            }
                            final mapped = AppTranslations.getAreaName(rawLoc, lang);
                            final formattedRaw = AppTranslations.formatDigits(rawLoc, lang);
                            if (mapped != formattedRaw) {
                              return Text(
                                mapped,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF475569),
                                ),
                                overflow: TextOverflow.ellipsis,
                              );
                            }
                            return AppTranslatedText(
                              rawLoc,
                              targetLanguage: lang,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF475569),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  children: [
                    const Icon(Icons.calendar_today_outlined, size: 14, color: Color(0xFF64748B)),
                    const SizedBox(width: 5),
                    Text(
                      AppTranslations.formatDateTime(_complaint.createdAt, lang, datePattern: 'MMM d, yyyy'),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Attachments UI (Horizontal preview strip matching web preview layout)
  Widget _buildAttachmentsSection(String lang, bool isAdminOrStaff) {
    final allAttachments = <ComplaintAttachment>[];
    final seenUrls = <String>{};

    void addAttachment(ComplaintAttachment att) {
      final canonical = _canonicalAttachmentKey(att.url);
      if (canonical.isNotEmpty && !seenUrls.contains(canonical)) {
        seenUrls.add(canonical);
        allAttachments.add(att);
      }
    }

    // 1. Complaint attachments list
    for (final att in _complaint.attachments) {
      addAttachment(att);
    }

    // 2. Video URL if specified
    if (_complaint.videoUrl != null && _complaint.videoUrl!.trim().isNotEmpty) {
      addAttachment(ComplaintAttachment(
        url: _complaint.videoUrl!.trim(),
        type: 'video/mp4',
        name: AppTranslations.pick(lang, en: 'Video', mr: 'व्हिडिओ', hi: 'वीडियो'),
      ));
    }

    // 3. Photos list
    for (final p in _complaint.photos) {
      addAttachment(ComplaintAttachment(
        url: p.trim(),
        type: 'image/jpeg',
        name: AppTranslations.pick(lang, en: 'Photo', mr: 'फोटो', hi: 'फोटो'),
      ));
    }

    // 4. Single imageUrl fallback
    if (_complaint.imageUrl != null && _complaint.imageUrl!.trim().isNotEmpty) {
      addAttachment(ComplaintAttachment(
        url: _complaint.imageUrl!.trim(),
        type: 'image/jpeg',
        name: AppTranslations.pick(lang, en: 'Evidence Photo', mr: 'पुरावा फोटो', hi: 'साक्ष्य फोटो'),
      ));
    }

    if (allAttachments.isEmpty) return const SizedBox.shrink();

    final totalStoredBytes = allAttachments.fold<int>(0, (sum, a) => sum + a.size);
    final totalOrigBytes = allAttachments.fold<int>(
      0,
      (sum, a) => sum + (a.originalSize ?? 0),
    );
    final hasSavings = totalOrigBytes > totalStoredBytes && totalStoredBytes > 0;
    final sizeBadgeText = hasSavings
        ? '${StorageCapGuard.formatBytes(totalOrigBytes)} → ${StorageCapGuard.formatBytes(totalStoredBytes)} (-${(((totalOrigBytes - totalStoredBytes) / totalOrigBytes) * 100).toStringAsFixed(0)}%)'
        : (totalStoredBytes > 0 ? StorageCapGuard.formatBytes(totalStoredBytes) : '');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Attachments Header (matching ComplaintDetail.tsx)
        Row(
          children: [
            const Icon(Icons.description_outlined, size: 16, color: Color(0xFF475569)),
            const SizedBox(width: 6),
            Text(
              '${AppTranslations.pick(lang, en: 'Attachments', mr: 'संलग्न फाइल्स', hi: 'संलग्न फाइलें')} (${AppTranslations.formatDigits(allAttachments.length.toString(), lang)})',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F172A),
              ),
            ),
            if (sizeBadgeText.isNotEmpty) ...[
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0F2FE),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFBAE6FD)),
                  ),
                  child: Text(
                    sizeBadgeText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0369A1),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),

        // Horizontal Preview Strip (compact, side-by-side previews matching web)
        SizedBox(
          height: 110,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: allAttachments.length,
            separatorBuilder: (context, index) => const SizedBox(width: 10),
            itemBuilder: (ctx, idx) {
              return _buildAttachmentPreviewTile(allAttachments[idx], lang, idx + 1, isAdminOrStaff);
            },
          ),
        ),
      ],
    );
  }

  // Individual Attachment Preview Tile (Video, Image, Audio, Document)
  Widget _buildAttachmentPreviewTile(
    ComplaintAttachment att,
    String lang,
    int index,
    bool isAdminOrStaff,
  ) {
    // 1. VIDEO ATTACHMENT (Embedded video player with HTML5 controls & thumbnail preview)
    if (att.isVideo) {
      return Container(
        width: 165,
        height: 110,
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFCBD5E1)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x06000000),
              blurRadius: 4,
              offset: Offset(0, 1),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: buildComplaintVideoPlayer(
          url: att.url,
          type: att.type,
          height: 110,
        ),
      );
    }

    // 2. IMAGE ATTACHMENT (Aspect ratio thumbnail with tap to open zoomable lightbox + delete option)
    if (att.isImage) {
      final caption = att.name.isNotEmpty && att.name != 'Attachment' && att.name != 'Photo'
          ? att.name
          : '${AppTranslations.pick(lang, en: 'Photo', mr: 'फोटो', hi: 'फोटो')} #${AppTranslations.formatDigits(index.toString(), lang)}';
      final isDeleting = _deletingAttachmentKeys.contains(_canonicalAttachmentKey(att.url));
      return InkWell(
        onTap: isDeleting
            ? null
            : () => _openLightbox(
                  att.url,
                  caption,
                  onDelete: isAdminOrStaff ? () => _deleteComplaintAttachment(att, lang) : null,
                ),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 115,
          height: 110,
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFCBD5E1)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x06000000),
                blurRadius: 4,
                offset: Offset(0, 1),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildNetworkOrFileImage(att.url, fit: BoxFit.cover),
              if (att.size > 0)
                Positioned(
                  left: 6,
                  bottom: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.68),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      StorageCapGuard.formatBytes(att.size),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              if (isAdminOrStaff)
                Positioned(
                  top: 5,
                  right: 5,
                  child: Tooltip(
                    message: AppTranslations.pick(lang, en: 'Delete photo', mr: 'फोटो हटवा', hi: 'फ़ोटो हटाएं'),
                    child: Material(
                      color: const Color(0xFFEF4444),
                      shape: const CircleBorder(
                        side: BorderSide(color: Colors.white, width: 1.5),
                      ),
                      elevation: 2,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: isDeleting ? null : () => _deleteComplaintAttachment(att, lang),
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: isDeleting
                              ? const Padding(
                                  padding: EdgeInsets.all(5),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.delete_outline_rounded, color: Colors.white, size: 14),
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                right: 6,
                bottom: 6,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.fullscreen_rounded,
                    color: Colors.white,
                    size: 15,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // 3. AUDIO ATTACHMENT
    if (att.isAudio) {
      return Container(
        width: 150,
        height: 110,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFCBD5E1)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.audiotrack_rounded, color: Color(0xFF0284C7), size: 30),
            const SizedBox(height: 6),
            Text(
              att.name.isNotEmpty && att.name != 'Attachment' && att.name != 'Audio'
                  ? att.name
                  : '${AppTranslations.pick(lang, en: 'Audio', mr: 'ऑडिओ', hi: 'ऑडियो')} #${AppTranslations.formatDigits(index.toString(), lang)}',
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      );
    }

    // 4. DOCUMENT / PDF / OTHER ATTACHMENT
    return InkWell(
      onTap: () async {
        final signed = await SupabaseService.instance.getSignedStorageUrl(att.url, bucket: 'documents');
        final uri = Uri.tryParse(signed);
        if (uri != null) {
          launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 125,
        height: 110,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFCBD5E1)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              att.isPdf ? Icons.picture_as_pdf_rounded : Icons.insert_drive_file_outlined,
              color: att.isPdf ? const Color(0xFFDC2626) : const Color(0xFF64748B),
              size: 30,
            ),
            const SizedBox(height: 6),
            Text(
              att.name.isNotEmpty && att.name != 'Attachment' && att.name != 'Document'
                  ? att.name
                  : '${AppTranslations.pick(lang, en: 'Document', mr: 'दस्तऐवज', hi: 'दस्तावेज़')} #${AppTranslations.formatDigits(index.toString(), lang)}',
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  // 2. Progress History Section (Timeline matching ComplaintDetail.tsx)
  Widget _buildProgressHistorySection(String lang, bool isAdminOrStaff) {
    final updates = _complaint.progressUpdates;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x04000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Header: Title & Add Log Button (matching ComplaintDetail.tsx lines 1115-1132)
          Container(
            padding: const EdgeInsets.only(bottom: 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9), width: 1)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.access_time_rounded, size: 19, color: Color(0xFF0284C7)),
                    const SizedBox(width: 8),
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Progress History',
                        mr: 'कामाचा प्रगती इतिहास',
                        hi: 'प्रगति इतिहास',
                      ),
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
                if (isAdminOrStaff)
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => _openStatusModal(mode: 'InProgress', showStatusSelector: true),
                      borderRadius: BorderRadius.circular(8),
                      hoverColor: const Color(0xFF0369A1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0284C7),
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0284C7).withValues(alpha: 0.28),
                              blurRadius: 4,
                              offset: const Offset(0, 1.5),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.add_rounded, size: 15, color: Colors.white),
                            const SizedBox(width: 5),
                            Text(
                              AppTranslations.pick(lang, en: 'Add Log', mr: 'नोंद जोडा', hi: 'लॉग जोड़ें'),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                                letterSpacing: -0.1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          if (updates.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  AppTranslations.pick(
                    lang,
                    en: 'No progress updates recorded yet.',
                    mr: 'अद्याप कोणताही प्रगती इतिहास नोंदवला नाही.',
                    hi: 'कोई प्रगति विवरण दर्ज नहीं है',
                  ),
                  style: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8), fontWeight: FontWeight.w500),
                ),
              ),
            )
          else ...[
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _pagedUpdates.length,
              itemBuilder: (ctx, idx) {
                final item = _pagedUpdates[idx];
                final isLast = idx == _pagedUpdates.length - 1;
                final isResolved = item.status.toLowerCase() == 'resolved';

                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Timeline Column (Stem Line & Center Node Marker)
                      SizedBox(
                        width: 32,
                        child: Column(
                          children: [
                            Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isResolved ? const Color(0xFF10B981) : const Color(0xFF3B82F6),
                                  width: 2,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x10000000),
                                    blurRadius: 4,
                                    offset: Offset(0, 1),
                                  ),
                                ],
                              ),
                              child: Icon(
                                isResolved ? Icons.check_rounded : Icons.edit_note_rounded,
                                size: 14,
                                color: isResolved ? const Color(0xFF10B981) : const Color(0xFF3B82F6),
                              ),
                            ),
                            if (!isLast)
                              Expanded(
                                child: Container(
                                  width: 2,
                                  color: const Color(0xFFE2E8F0),
                                ),
                              ),
                          ],
                        ),
                      ),

                      const SizedBox(width: 8),

                      // Log Card
                      Expanded(
                        child: Container(
                          margin: EdgeInsets.only(bottom: isLast ? 0 : 16),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x04000000),
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Top Row: Status Chip, Timestamp, Action Buttons
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: isResolved ? const Color(0xFFECFDF5) : const Color(0xFFEFF6FF),
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(
                                            color: isResolved ? const Color(0xFFA7F3D0) : const Color(0xFFBFDBFE),
                                          ),
                                        ),
                                        child: Text(
                                          AppTranslations.getStatus(item.status, lang),
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: isResolved ? const Color(0xFF047857) : const Color(0xFF1D4ED8),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        AppTranslations.formatDateTime(item.timestamp, lang, datePattern: 'MMM d'),
                                        style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8), fontWeight: FontWeight.w500),
                                      ),
                                    ],
                                  ),

                                  if (isAdminOrStaff)
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        InkWell(
                                          onTap: () => _openEditLogModal(idx, item),
                                          borderRadius: BorderRadius.circular(4),
                                          child: const Padding(
                                            padding: EdgeInsets.all(4),
                                            child: Icon(Icons.edit_outlined, size: 14, color: Color(0xFF64748B)),
                                          ),
                                        ),
                                        const SizedBox(width: 2),
                                        InkWell(
                                          onTap: () => _openDeleteLogDialog(idx),
                                          borderRadius: BorderRadius.circular(4),
                                          child: const Padding(
                                            padding: EdgeInsets.all(4),
                                            child: Icon(Icons.delete_outline_rounded, size: 14, color: Color(0xFFDC2626)),
                                          ),
                                        ),
                                      ],
                                    ),
                                ],
                              ),

                              const SizedBox(height: 8),

                              // Note Text with dynamic translation
                              AppTranslatedText(
                                item.note,
                                targetLanguage: lang,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF334155),
                                  height: 1.4,
                                ),
                              ),

                              // Attached Thumbnails
                              if (item.images.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: item.images.asMap().entries.map((entry) {
                                    final imgIdx = entry.key;
                                    final img = entry.value;
                                    final actualLogIndex = ((_updatePage - 1) * _updatePageSize) + idx;
                                    return InkWell(
                                      onTap: () => _openLightbox(
                                        img.url,
                                        img.name,
                                        onDelete: isAdminOrStaff
                                            ? () => _deleteProgressLogImage(actualLogIndex, item, imgIdx, lang)
                                            : null,
                                      ),
                                      borderRadius: BorderRadius.circular(8),
                                      child: Container(
                                        width: 58,
                                        height: 58,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF1F5F9),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: const Color(0xFFCBD5E1)),
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            _buildNetworkOrFileImage(img.url, fit: BoxFit.cover),
                                            if (isAdminOrStaff)
                                              Positioned(
                                                top: 2,
                                                right: 2,
                                                child: Material(
                                                  color: const Color(0xFFEF4444),
                                                  shape: const CircleBorder(
                                                    side: BorderSide(color: Colors.white, width: 1.2),
                                                  ),
                                                  child: InkWell(
                                                    customBorder: const CircleBorder(),
                                                    onTap: () => _deleteProgressLogImage(actualLogIndex, item, imgIdx, lang),
                                                    child: const SizedBox(
                                                      width: 18,
                                                      height: 18,
                                                      child: Icon(Icons.close_rounded, color: Colors.white, size: 11),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],

                              // Updated By
                              if (item.updatedBy != null && item.updatedBy!.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: AppTranslatedText(
                                    item.updatedBy!,
                                    isName: true,
                                    targetLanguage: lang,
                                    prefix: AppTranslations.pick(
                                      lang,
                                      en: 'Updated by ',
                                      mr: 'नोंदणीकर्ता: ',
                                      hi: 'द्वारा अद्यतन: ',
                                    ),
                                    style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8), fontStyle: FontStyle.italic),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            AppInlinePagination(
              currentPage: _updatePage,
              totalPages: _totalUpdatePages,
              totalItems: updates.length,
              pageSize: _updatePageSize,
              label: AppTranslations.pick(lang, en: 'updates', mr: 'नोंदी', hi: 'प्रविष्टियां'),
              onPageChanged: (page) => setState(() => _updatePage = page),
            ),
          ],
        ],
      ),
    );
  }

  // 3. Manage Ticket Card (Update Status & Assign Staff)
  Widget _buildManageTicketCard(String lang) {
    final isPr = _complaint.id.startsWith('pr-');
    final isInProgress = _complaint.status.toLowerCase() == 'inprogress';
    final isResolved = _complaint.status.toLowerCase() == 'resolved';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x04000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppTranslations.pick(lang, en: 'Manage Ticket', mr: 'तिकीट व्यवस्थापित करा', hi: 'टिकट प्रबंधित करें'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
          ),
          const SizedBox(height: 14),

          // UPDATE STATUS section
          Text(
            AppTranslations.pick(lang, en: 'UPDATE STATUS', mr: 'स्थिती अपडेट करा', hi: 'स्थिति अद्यतन करें'),
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF64748B), letterSpacing: 0.5),
          ),
          const SizedBox(height: 8),

          // Mark as In Progress button
          if (!isPr) ...[
            InkWell(
              onTap: () => _openStatusModal(mode: 'InProgress'),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: isInProgress ? const Color(0xFFEFF6FF) : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isInProgress ? const Color(0xFF93C5FD) : const Color(0xFFCBD5E1),
                    width: isInProgress ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.access_time_rounded,
                      size: 18,
                      color: isInProgress ? const Color(0xFF1D4ED8) : const Color(0xFF64748B),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isInProgress
                            ? AppTranslations.pick(
                                lang,
                                en: 'Update Work In Progress',
                                mr: 'प्रगती तपशील अपडेट करा',
                                hi: 'प्रगति विवरण अद्यतन करें',
                              )
                            : AppTranslations.pick(
                                lang,
                                en: 'Mark as In Progress',
                                mr: 'प्रगतीपथावर नोंदवा',
                                hi: 'कार्य प्रगति पर चिह्नित करें',
                              ),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isInProgress ? FontWeight.w700 : FontWeight.w600,
                          color: isInProgress ? const Color(0xFF1D4ED8) : const Color(0xFF334155),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],

          // Mark as Resolved button
          InkWell(
            onTap: () => _openStatusModal(mode: 'Resolved'),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isResolved ? const Color(0xFFECFDF5) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isResolved ? const Color(0xFF6EE7B7) : const Color(0xFFCBD5E1),
                  width: isResolved ? 1.5 : 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 18,
                    color: isResolved ? const Color(0xFF047857) : const Color(0xFF64748B),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isResolved
                          ? AppTranslations.pick(
                              lang,
                              en: 'Update Resolution Details',
                              mr: 'निवारण तपशील अपडेट करा',
                              hi: 'निवारण विवरण अद्यतन करें',
                            )
                          : AppTranslations.pick(
                              lang,
                              en: 'Mark as Resolved',
                              mr: 'निवारण म्हणून नोंदवा',
                              hi: 'हल किया गया चिह्नित करें',
                            ),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isResolved ? FontWeight.w700 : FontWeight.w600,
                        color: isResolved ? const Color(0xFF047857) : const Color(0xFF334155),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),
          const Divider(height: 1, thickness: 1, color: Color(0xFFE2E8F0)),
          const SizedBox(height: 14),

          // ASSIGN STAFF section
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                AppTranslations.pick(lang, en: 'ASSIGN STAFF', mr: 'कर्मचारी नियुक्त करा', hi: 'कर्मचारी नियुक्त करें'),
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF64748B), letterSpacing: 0.5),
              ),
              if (_isLoadingStaff)
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0284C7)),
                ),
            ],
          ),
          const SizedBox(height: 8),

          AppDropdown<String>(
            title: AppTranslations.pick(lang, en: 'Select staff member...', mr: 'कर्मचारी निवडा...', hi: 'कर्मचारी चुनें...'),
            value: _staffList.any((s) => s.id == _assignedStaffId) ? _assignedStaffId : null,
            hint: _isLoadingStaff
                ? AppTranslations.pick(lang, en: 'Loading staff...', mr: 'कर्मचारी यादी लोड होत आहे...', hi: 'कर्मचारी सूची लोड हो रही है...')
                : (_staffList.isEmpty
                    ? AppTranslations.pick(lang, en: 'No staff available', mr: 'कोणतेही कर्मचारी उपलब्ध नाहीत', hi: 'कोई कर्मचारी उपलब्ध नहीं')
                    : AppTranslations.pick(lang, en: 'Select staff member...', mr: 'कर्मचारी निवडा...', hi: 'कर्मचारी चुनें...')),
            items: _staffList.map((s) {
              return DropdownMenuItem<String>(
                value: s.id,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: AppTranslatedText(
                        s.name,
                        isName: true,
                        targetLanguage: lang,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (s.role != null && s.role!.isNotEmpty)
                      Text(
                        ' (${AppTranslations.getRoleName(s.role!, lang)})',
                        style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                      ),
                  ],
                ),
              );
            }).toList(),
            onChanged: (val) {
              if (val != null) {
                final staff = _staffList.firstWhere((s) => s.id == val);
                _assignStaff(staff);
              }
            },
          ),
        ],
      ),
    );
  }

  // 4. Ticket Details / Citizen Card (Monochrome box matching ComplaintDetail.tsx)
  Widget _buildTicketDetailsCard(String lang) {
    final assignedName = _currentAssignedStaffName;
    final assignedMobile = _currentAssignedStaffMobile;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x04000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppTranslations.pick(lang, en: 'Ticket Details', mr: 'तिकीट तपशील', hi: 'टिकट विवरण'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.black),
          ),
          const SizedBox(height: 12),

          // Ticket ID
          _buildDetailRow(
            label: AppTranslations.pick(lang, en: 'Ticket ID', mr: 'तिकीट क्र.', hi: 'टिकट सं.'),
            valueWidget: Text(
              '#${AppTranslations.formatDigits(_complaint.id, lang)}',
              style: const TextStyle(
                fontFamily: AppTheme.monoFontFamily,
                fontFamilyFallback: AppTheme.monoFontFallback,
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: Colors.black,
              ),
            ),
          ),

          // Citizen
          _buildDetailRow(
            label: AppTranslations.pick(lang, en: 'Citizen', mr: 'नागरिक', hi: 'नागरिक'),
            valueWidget: _complaint.resolvedCitizenName(lang) != null
                ? AppTranslatedText(
                    _complaint.resolvedCitizenName(lang)!,
                    isName: true,
                    targetLanguage: lang,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Colors.black),
                  )
                : Text(
                    AppTranslations.pick(lang, en: 'Anonymous', mr: 'अनामित', hi: 'अनाम'),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Colors.black),
                  ),
          ),

          // Mobile & Quick actions
          if (_complaint.citizenMobile != null && _complaint.citizenMobile!.isNotEmpty)
            _buildDetailRow(
              label: AppTranslations.pick(lang, en: 'Mobile', mr: 'मोबाईल', hi: 'मोबाइल'),
              valueWidget: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    AppTranslations.formatDigits(_complaint.citizenMobile!, lang),
                    style: const TextStyle(
                      fontFamily: AppTheme.monoFontFamily,
                      fontFamilyFallback: AppTheme.monoFontFallback,
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                      color: Colors.black,
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () async {
                      final dial = AppTranslations.normalizeAsciiDigits(_complaint.citizenMobile!);
                      final uri = Uri.parse('tel:$dial');
                      if (await canLaunchUrl(uri)) await launchUrl(uri);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFF86EFAC)),
                      ),
                      child: const Icon(Icons.phone_rounded, size: 12, color: Color(0xFF16A34A)),
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: () async {
                      final clean = AppTranslations.normalizeAsciiDigits(_complaint.citizenMobile!).replaceAll(RegExp(r'\D'), '');
                      final ticketNo = AppTranslations.formatDigits(_complaint.id, lang);
                      final translatedTitle = await DynamicTranslationService.translateOrRaw(_complaint.title, lang);
                      final waMessage = AppTranslations.pick(
                        lang,
                        en: 'Namaskar, regarding your civic request "$translatedTitle" (#$ticketNo), our office has updated the status.',
                        mr: 'नमस्कार, आपल्या "$translatedTitle" (नोंदणी क्र. #$ticketNo) तक्रारीबाबत नगरसेवक कार्यालयातून पुढील कार्यवाही अद्यतनित करण्यात आली आहे.',
                        hi: 'नमस्कार, आपके "$translatedTitle" (पंजीकरण सं. #$ticketNo) अनुरोध के संबंध में नगरसेवक कार्यालय से अद्यतन दर्ज किया गया है।',
                      );
                      final text = Uri.encodeComponent(waMessage);
                      final uri = Uri.parse('https://wa.me/91$clean?text=$text');
                      if (await canLaunchUrl(uri)) await launchUrl(uri, mode: LaunchMode.externalApplication);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFF6EE7B7)),
                      ),
                      child: const Icon(Icons.chat_rounded, size: 12, color: Color(0xFF059669)),
                    ),
                  ),
                ],
              ),
            ),

          // Assigned To
          _buildDetailRow(
            label: AppTranslations.pick(lang, en: 'Assigned To', mr: 'नियुक्त व्यक्ती', hi: 'नियुक्त कर्मचारी'),
            valueWidget: assignedName.isNotEmpty
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      AppTranslatedText(
                        assignedName,
                        isName: true,
                        targetLanguage: lang,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Colors.black),
                      ),
                      if (assignedMobile.isNotEmpty)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.phone, size: 11, color: Color(0xFF64748B)),
                            const SizedBox(width: 3),
                            Text(
                              AppTranslations.formatDigits(assignedMobile, lang),
                              style: const TextStyle(
                                fontSize: 11,
                                fontFamily: AppTheme.monoFontFamily,
                                fontFamilyFallback: AppTheme.monoFontFallback,
                                color: Color(0xFF475569),
                              ),
                            ),
                          ],
                        ),
                    ],
                  )
                : Text(
                    AppTranslations.pick(lang, en: 'Unassigned', mr: 'अनियुक्त', hi: 'अनियुक्त'),
                    style: const TextStyle(color: Color(0xFF94A3B8), fontWeight: FontWeight.w500, fontSize: 13),
                  ),
          ),

          // Added By
          if ((_complaint.addedByStaffId != null && _complaint.addedByStaffId!.trim().isNotEmpty) ||
              (_complaint.addedByStaffName != null && _complaint.addedByStaffName!.trim().isNotEmpty))
            _buildDetailRow(
              label: AppTranslations.pick(lang, en: 'Added By', mr: 'नोंदणीकर्ता', hi: 'दर्जकर्ता'),
              valueWidget: AppTranslatedText(
                _currentAddedByStaffName(lang),
                isName: true,
                targetLanguage: lang,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Colors.black),
              ),
              isLast: _complaint.location == null || _complaint.location!.isEmpty,
            ),

          // Address / Location
          if (_complaint.location != null && _complaint.location!.isNotEmpty)
            _buildDetailRow(
              label: AppTranslations.pick(lang, en: 'Location', mr: 'पत्ता / परिसर', hi: 'स्थान / क्षेत्र'),
              valueWidget: Flexible(
                child: AppTranslatedText(
                  _complaint.location!,
                  targetLanguage: lang,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: Colors.black),
                  textAlign: TextAlign.end,
                ),
              ),
              isLast: true,
            ),
        ],
      ),
    );
  }

  Widget _buildDetailRow({required String label, required Widget valueWidget, bool isLast = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(
        border: isLast ? null : const Border(bottom: BorderSide(color: Color(0xFFF1F5F9), width: 1)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
          valueWidget,
        ],
      ),
    );
  }

  // Status Badge matching web design colors
  Widget _buildStatusBadge(String status, String lang) {
    Color bg;
    Color border;
    Color text;

    switch (status.toLowerCase()) {
      case 'resolved':
      case 'closed':
        bg = const Color(0xFFDCFCE7); // bg-green-100
        border = const Color(0xFFBBF7D0); // border-green-200
        text = const Color(0xFF166534); // text-green-800
        break;
      case 'inprogress':
        bg = const Color(0xFFDBEAFE); // bg-blue-100
        border = const Color(0xFFBFDBFE); // border-blue-200
        text = const Color(0xFF1E40AF); // text-blue-800
        break;
      case 'assigned':
        bg = const Color(0xFFF3E8FF); // bg-purple-100
        border = const Color(0xFFE9D5FF); // border-purple-200
        text = const Color(0xFF6B21A8); // text-purple-800
        break;
      default:
        bg = const Color(0xFFFEF2F2); // bg-red-50
        border = const Color(0xFFFECACA); // border-red-100
        text = const Color(0xFFB91C1C); // text-red-700
    }

    final label = AppTranslations.getStatus(status, lang);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: text),
      ),
    );
  }

  // Safe image builder for Network vs Local File vs Base64 URLs
  Widget _buildNetworkOrFileImage(
    String pathOrUrl, {
    BoxFit fit = BoxFit.cover,
    bool isLightbox = false,
  }) {
    final clean = pathOrUrl.trim();
    if (clean.isEmpty) {
      return _imagePlaceholder(isLightbox: isLightbox);
    }

    final lang = appLanguageValueNotifier.value;
    // 1. Base64 Data URI
    if (clean.startsWith('data:image/') && clean.contains(',')) {
      try {
        final base64Str = clean.split(',').last;
        final bytes = base64Decode(base64Str);
        return Image.memory(
          bytes,
          fit: fit,
          errorBuilder: (context, error, stackTrace) => _imagePlaceholder(
            isLightbox: isLightbox,
            message: AppTranslations.pick(
              lang,
              en: 'Invalid image data',
              mr: 'अवैध इमेज डेटा',
              hi: 'अमान्य छवि डेटा',
            ),
          ),
        );
      } catch (_) {
        return _imagePlaceholder(
          isLightbox: isLightbox,
          message: AppTranslations.pick(
            lang,
            en: 'Could not render image',
            mr: 'इमेज लोड होऊ शकली नाही',
            hi: 'छवि रेंडर नहीं हो सकी',
          ),
        );
      }
    }

    // 2. Blob URL
    if (clean.startsWith('blob:')) {
      return _rawNetworkImage(clean, fit: fit, isLightbox: isLightbox);
    }

    // 3. Already valid signed URL with token
    if (clean.contains('/object/sign/') && clean.contains('token=')) {
      return _rawNetworkImage(clean, fit: fit, isLightbox: isLightbox);
    }

    // 4. Non-Supabase external URL
    if (clean.startsWith('http') && !clean.contains('.supabase.co/storage/v1/object/')) {
      return _rawNetworkImage(clean, fit: fit, isLightbox: isLightbox);
    }

    // 5. Local file (Mobile/Desktop only)
    if (!kIsWeb && clean.startsWith('/')) {
      return Image.file(
        File(clean),
        fit: fit,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || frame != null) return child;
          return _imageBufferWidget(isLightbox: isLightbox);
        },
        errorBuilder: (context, error, stackTrace) => _imagePlaceholder(isLightbox: isLightbox),
      );
    }

    // 6. Asynchronously resolve signed URL for relative path or Supabase public URL
    return FutureBuilder<String>(
      future: SupabaseService.instance.getSignedStorageUrl(clean, bucket: 'documents'),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _imageBufferWidget(isLightbox: isLightbox);
        }
        final signed = (snapshot.hasData && snapshot.data!.isNotEmpty) ? snapshot.data! : clean;
        return _rawNetworkImage(signed, fit: fit, isLightbox: isLightbox);
      },
    );
  }

  Widget _imageBufferWidget({required bool isLightbox, double? progress}) {
    final lang = appLanguageValueNotifier.value;
    if (isLightbox) {
      return Container(
        width: 190,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 26),
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A).withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 34,
              height: 34,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                value: progress,
                color: Colors.white,
                backgroundColor: Colors.white24,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              AppTranslations.pick(
                lang,
                en: 'Loading image...',
                mr: 'इमेज लोड होत आहे...',
                hi: 'छवि लोड हो रही है...',
              ),
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return Container(
      color: const Color(0xFFF1F5F9),
      child: Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            value: progress,
            color: const Color(0xFF0284C7),
          ),
        ),
      ),
    );
  }

  Widget _rawNetworkImage(String url, {required BoxFit fit, required bool isLightbox}) {
    if (!url.startsWith('http') && !url.startsWith('blob:')) {
      return _imagePlaceholder(isLightbox: isLightbox);
    }

    return Image.network(
      url,
      fit: fit,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded || frame != null) return child;
        return _imageBufferWidget(isLightbox: isLightbox);
      },
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) return child;
        final progress = loadingProgress.expectedTotalBytes != null &&
                loadingProgress.expectedTotalBytes! > 0
            ? loadingProgress.cumulativeBytesLoaded / loadingProgress.expectedTotalBytes!
            : null;
        return _imageBufferWidget(isLightbox: isLightbox, progress: progress);
      },
      errorBuilder: (context, error, stackTrace) {
        final lang = appLanguageValueNotifier.value;
        return _imagePlaceholder(
          isLightbox: isLightbox,
          message: AppTranslations.pick(
            lang,
            en: 'Image unavailable',
            mr: 'इमेज उपलब्ध नाही',
            hi: 'छवि उपलब्ध नहीं है',
          ),
        );
      },
    );
  }

  Widget _imagePlaceholder({bool isLightbox = false, String message = ''}) {
    if (isLightbox) {
      final lang = appLanguageValueNotifier.value;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48),
            const SizedBox(height: 12),
            Text(
              message.isNotEmpty
                  ? message
                  : AppTranslations.pick(
                      lang,
                      en: 'Image could not be loaded',
                      mr: 'इमेज लोड करता आली नाही',
                      hi: 'छवि लोड नहीं की जा सकी',
                    ),
              style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w500),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return Container(
      color: const Color(0xFFF1F5F9),
      child: const Center(
        child: Icon(Icons.image_outlined, color: Color(0xFF94A3B8), size: 24),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// STATUS UPDATE MODAL / BOTTOM SHEET (matching StatusUpdateModal.tsx)
// -----------------------------------------------------------------------------
class _StatusUpdateBottomSheet extends StatefulWidget {
  final String complaintId;
  final String? tenantId;
  final String initialMode; // 'InProgress' or 'Resolved'
  final bool showStatusSelector;
  final String complaintTitle;
  final bool isDesktop;
  final String lang;
  final Function(String note, String status, List<ComplaintAttachment> images) onSubmit;

  const _StatusUpdateBottomSheet({
    this.complaintId = 'default',
    this.tenantId,
    required this.initialMode,
    required this.showStatusSelector,
    required this.complaintTitle,
    this.isDesktop = false,
    this.lang = 'en',
    required this.onSubmit,
  });

  @override
  State<_StatusUpdateBottomSheet> createState() => _StatusUpdateBottomSheetState();
}

class _StatusUpdateBottomSheetState extends State<_StatusUpdateBottomSheet> {
  late String _status;
  final TextEditingController _noteController = TextEditingController();
  List<XFile> _selectedFiles = const [];
  bool _isSaving = false;
  bool _isRestoringDraft = false;
  bool _submittedSuccessfully = false;
  bool _lastHasAnyDraft = false;
  final DraftDebouncer _draftDebouncer = DraftDebouncer();

  String get _draftKey => 'status_update_${widget.complaintId}';

  bool get _hasAnyDraft =>
      _noteController.text.trim().isNotEmpty || _selectedFiles.isNotEmpty;

  Map<String, dynamic> _serializeDraft() => {
        'status': _status,
        'note': _noteController.text,
        'mediaFiles': FormDraftService.serializeXFiles(_selectedFiles),
      };

  bool _draftHasContent(Map<String, dynamic> map) {
    final note = (map['note']?.toString() ?? '').trim();
    final media = map['mediaFiles'];
    final hasMedia = media is List && media.isNotEmpty;
    return note.isNotEmpty || hasMedia;
  }

  void _onNoteChanged() {
    if (_isRestoringDraft || !mounted) return;
    final nowHasDraft = _hasAnyDraft;
    if (nowHasDraft != _lastHasAnyDraft) {
      setState(() => _lastHasAnyDraft = nowHasDraft);
    }
    _scheduleSaveDraft();
  }

  void _scheduleSaveDraft() {
    if (_isRestoringDraft || _submittedSuccessfully) return;
    final payload = _serializeDraft();
    final hasContent = _draftHasContent(payload);
    _draftDebouncer.schedule(() {
      FormDraftService.saveDraft(
        _draftKey,
        payload,
        tenantId: widget.tenantId,
        hasContent: hasContent,
      );
    });
  }

  Future<void> _restoreDraft() async {
    final saved = await FormDraftService.loadDraft(
      _draftKey,
      tenantId: widget.tenantId,
    );
    if (!mounted || saved == null) return;
    _isRestoringDraft = true;
    try {
      setState(() {
        if (widget.showStatusSelector) {
          final savedStatus = saved['status']?.toString() ?? '';
          if (savedStatus == 'InProgress' || savedStatus == 'Resolved') {
            _status = savedStatus;
          }
        }
        _noteController.text = saved['note']?.toString() ?? '';
        _selectedFiles = FormDraftService.restoreXFiles(saved['mediaFiles']);
        _lastHasAnyDraft = _hasAnyDraft;
      });
    } finally {
      _isRestoringDraft = false;
    }
  }

  void _handleClearDraft() {
    _draftDebouncer.cancel();
    _isRestoringDraft = true;
    setState(() {
      _noteController.clear();
      _selectedFiles = const [];
      _status = widget.initialMode;
      _lastHasAnyDraft = false;
    });
    _isRestoringDraft = false;
    FormDraftService.clearDraft(_draftKey, tenantId: widget.tenantId);
  }

  static String _inferProgressMimeType(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.mp4')) return 'video/mp4';
    if (lower.endsWith('.mov')) return 'video/quicktime';
    return 'image/jpeg';
  }

  Future<void> _submitProgress() async {
    final lang = widget.lang;
    final note = _noteController.text.trim();
    final isInProgress = _status == 'InProgress';
    final fieldLabel = isInProgress
        ? (lang == 'mr' ? 'प्रगती शेरा' : (lang == 'hi' ? 'प्रगति विवरण' : 'Progress Remarks'))
        : (lang == 'mr' ? 'काम पूर्णत्वाचा अहवाल' : (lang == 'hi' ? 'कार्य पूर्णता रिपोर्ट' : 'Resolution / Closing Remarks'));
    final ok = await validateAndShowRequiredPopup(
      context,
      lang: lang,
      fields: [RequiredFieldCheck(fieldLabel, note.isEmpty)],
    );
    if (!ok) return;

    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      final repo = ComplaintsRepository();
      final attachments = <ComplaintAttachment>[];
      final seenPaths = <String>{};
      for (final f in _selectedFiles) {
        final pathKey = f.path.trim();
        if (pathKey.isNotEmpty && !seenPaths.add(pathKey)) {
          continue;
        }
        final isRemote = f.path.startsWith('http://') || f.path.startsWith('https://');
        final mimeType = _inferProgressMimeType(f.name);
        if (isRemote) {
          attachments.add(ComplaintAttachment(
            url: f.path,
            type: mimeType,
            name: f.name,
          ));
        } else {
          final uploaded = await repo.uploadAttachmentFile(f);
          attachments.add(ComplaintAttachment(
            url: uploaded.storageKey,
            type: uploaded.compression.mimeType,
            name: uploaded.compression.fileName,
            size: uploaded.compression.compressedSizeBytes,
            originalSize: uploaded.compression.originalSizeBytes,
          ));
        }
      }
      _submittedSuccessfully = true;
      _draftDebouncer.cancel();
      await FormDraftService.clearDraft(_draftKey, tenantId: widget.tenantId);
      widget.onSubmit(note, _status, attachments);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to upload media: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _status = widget.initialMode;
    _noteController.addListener(_onNoteChanged);
    Future.microtask(_restoreDraft);
  }

  @override
  void dispose() {
    if (!_submittedSuccessfully && !_isRestoringDraft) {
      final payload = _serializeDraft();
      final hasContent = _draftHasContent(payload);
      FormDraftService.saveDraft(
        _draftKey,
        payload,
        tenantId: widget.tenantId,
        hasContent: hasContent,
      );
    }
    _draftDebouncer.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    final isInProgress = _status == 'InProgress';
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final isDesktop = widget.isDesktop;

    final headerTitle = isInProgress
        ? (lang == 'mr' ? 'कामाची प्रगती नोंदवा' : (lang == 'hi' ? 'कार्य प्रगति दर्ज करें' : 'Add Progress Log'))
        : (lang == 'mr' ? 'तक्रार निवारण नोंदवा' : (lang == 'hi' ? 'समाधान विवरण दर्ज करें' : 'Add Resolution Log'));

    final mobileHeaderTitle = isInProgress
        ? (lang == 'mr' ? 'कामाची प्रगती नोंदवा' : (lang == 'hi' ? 'कार्य प्रगति दर्ज करें' : 'Update Work In Progress'))
        : (lang == 'mr' ? 'तक्रार निवारण नोंदवा' : (lang == 'hi' ? 'समाधान विवरण दर्ज करें' : 'Mark Complaint Resolved'));

    final fieldLabel = isInProgress
        ? (lang == 'mr' ? 'कामाच्या प्रगतीची नोंद' : (lang == 'hi' ? 'कार्य प्रगति विवरण' : 'Work Progress Note'))
        : (lang == 'mr' ? 'निवारण शेरा व तपशील' : (lang == 'hi' ? 'समाधान विवरण एवं टिप्पणी' : 'Resolution Details & Remarks'));

    final fieldHint = isInProgress
        ? (lang == 'mr'
            ? 'चालू कामाचे स्वरूप, वापरलेले साहित्य व प्रगती लिहा...'
            : (lang == 'hi' ? 'जारी कार्य, की गई कार्रवाई और सामग्री का विवरण दें...' : 'Describe ongoing work, actions taken, materials used...'))
        : (lang == 'mr'
            ? 'समस्या कशी सोडवली, पाहणी व अंतिम शेरा लिहा...'
            : (lang == 'hi' ? 'समस्या का समाधान कैसे हुआ, निरीक्षण एवं अंतिम टिप्पणी लिखें...' : 'Describe how the issue was completely resolved, inspection done...'));

    final attachLabel = lang == 'mr'
        ? 'फोटो / व्हिडिओ जोडा (ऐच्छिक)'
        : (lang == 'hi' ? 'फोटो / वीडियो संलग्न करें (वैकल्पिक)' : 'Attach Photos / Videos (Optional)');

    final cancelText = lang == 'mr' ? 'रद्द करा' : (lang == 'hi' ? 'रद्द करें' : 'Cancel');
    final submitText = isInProgress
        ? (lang == 'mr' ? 'प्रगती जतन करा' : (lang == 'hi' ? 'प्रगति सहेजें' : 'Save Progress'))
        : (lang == 'mr' ? 'निवारण नोंदवा' : (lang == 'hi' ? 'समाधान सहेजें' : (isDesktop ? 'Save Resolution' : 'Mark Resolved')));

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      padding: EdgeInsets.only(bottom: isDesktop ? 0 : bottomInset),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: isDesktop ? BorderRadius.circular(16) : const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 20,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header (Desktop clean styling vs Mobile drag handle header)
          if (isDesktop)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
              decoration: const BoxDecoration(
                color: Color(0xFFF8FAFC),
                border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isInProgress ? const Color(0xFFEFF6FF) : const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isInProgress ? const Color(0xFFBFDBFE) : const Color(0xFFA7F3D0),
                          ),
                        ),
                        child: Icon(
                          isInProgress ? Icons.access_time_rounded : Icons.check_circle_outline_rounded,
                          color: isInProgress ? const Color(0xFF1D4ED8) : const Color(0xFF047857),
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            headerTitle,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: Color(0xFF0F172A)),
                          ),
                          if (widget.complaintTitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.complaintTitle,
                              style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B), size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            )
          else
            AppModalHeader(
              icon: Icons.published_with_changes_rounded,
              title: mobileHeaderTitle,
              subtitle: widget.complaintTitle,
              onClose: () => Navigator.pop(context),
            ),

          if (_hasAnyDraft)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              decoration: const BoxDecoration(
                color: Color(0xFFF8FAFC),
                border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(color: Color(0xFF10B981), shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    lang == 'mr'
                        ? 'मसुदा सेव्ह केला'
                        : (lang == 'hi' ? 'ड्राफ़्ट सहेजा गया' : 'Draft autosaved'),
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF047857)),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: _handleClearDraft,
                    child: Text(
                      lang == 'mr' ? 'काढून टाका' : (lang == 'hi' ? 'हटाएं' : 'Clear draft'),
                      style: const TextStyle(fontSize: 11, color: Color(0xFFDC2626), decoration: TextDecoration.underline),
                    ),
                  ),
                ],
              ),
            ),

          // Scrollable Body
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(20),
              children: [
                if (widget.showStatusSelector) ...[
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              setState(() => _status = 'InProgress');
                              _scheduleSaveDraft();
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: isInProgress ? Colors.white : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                                boxShadow: isInProgress
                                    ? const [BoxShadow(color: Color(0x0A000000), blurRadius: 4, offset: Offset(0, 1))]
                                    : null,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                AppTranslations.getStatus('inprogress', lang),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: isInProgress ? const Color(0xFF0284C7) : const Color(0xFF64748B),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              setState(() => _status = 'Resolved');
                              _scheduleSaveDraft();
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: !isInProgress ? Colors.white : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                                boxShadow: !isInProgress
                                    ? const [BoxShadow(color: Color(0x0A000000), blurRadius: 4, offset: Offset(0, 1))]
                                    : null,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                AppTranslations.getStatus('resolved', lang),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: !isInProgress ? const Color(0xFF16A34A) : const Color(0xFF64748B),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                AppFieldLabel(
                  label: fieldLabel,
                  isRequired: true,
                ),
                TextField(
                  controller: _noteController,
                  maxLines: 4,
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    hintText: fieldHint,
                    hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFF0284C7), width: 1.5),
                    ),
                    contentPadding: const EdgeInsets.all(12),
                  ),
                ),
                const SizedBox(height: 14),

                AppImagePickerField(
                  label: attachLabel,
                  allowMultiple: true,
                  initialFiles: _selectedFiles,
                  onFilesChanged: (files) {
                    setState(() {
                      _selectedFiles = List.of(files);
                      _lastHasAnyDraft = _hasAnyDraft;
                    });
                    _scheduleSaveDraft();
                  },
                ),

                if (!isDesktop) ...[
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: Text(cancelText, style: const TextStyle(color: Color(0xFF475569), fontWeight: FontWeight.w700)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: _isSaving ? null : _submitProgress,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isInProgress ? const Color(0xFF0284C7) : const Color(0xFF16A34A),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: _isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  submitText,
                                  style: const TextStyle(fontWeight: FontWeight.w800),
                                ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          // Desktop Footer (matching StatusUpdateModal.tsx lines 452-484)
          if (isDesktop)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              decoration: const BoxDecoration(
                color: Color(0xFFF8FAFC),
                border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    ),
                    child: Text(cancelText, style: const TextStyle(fontSize: 13, color: Color(0xFF475569))),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: _isSaving ? null : _submitProgress,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            isInProgress ? Icons.access_time_rounded : Icons.check_circle_outline_rounded,
                            size: 16,
                          ),
                    label: Text(
                      submitText,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isInProgress ? const Color(0xFF0284C7) : const Color(0xFF16A34A),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      elevation: 0,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// EDIT LOG MODAL / BOTTOM SHEET (matching EditLogModal.tsx)
// -----------------------------------------------------------------------------
class _EditLogBottomSheet extends StatefulWidget {
  final String complaintId;
  final String? tenantId;
  final int logIndex;
  final String initialStatus;
  final String initialNote;
  final List<ComplaintAttachment> initialImages;
  final bool isDesktop;
  final String lang;
  final Function(String note, String status, List<ComplaintAttachment> images) onSubmit;

  const _EditLogBottomSheet({
    this.complaintId = 'default',
    this.tenantId,
    required this.logIndex,
    required this.initialStatus,
    required this.initialNote,
    required this.initialImages,
    this.isDesktop = false,
    this.lang = 'en',
    required this.onSubmit,
  });

  @override
  State<_EditLogBottomSheet> createState() => _EditLogBottomSheetState();
}

class _EditLogBottomSheetState extends State<_EditLogBottomSheet> {
  late String _status;
  late TextEditingController _noteController;
  late List<ComplaintAttachment> _images;
  List<XFile> _newFiles = [];
  FormDraftBinding? _editLogDraft;

  @override
  void initState() {
    super.initState();
    _status = widget.initialStatus;
    _noteController = TextEditingController(text: widget.initialNote);
    _images = List.from(widget.initialImages);
    _editLogDraft = FormDraftBinding(
      draftKey: 'complaint_edit_log_${widget.complaintId}_${widget.logIndex}',
      tenantId: widget.tenantId,
      controllers: {'note': _noteController},
      extraValues: () => {
        'status': _status,
        'newFiles': FormDraftService.serializeXFiles(_newFiles),
      },
      restoreExtra: (extra) {
        if (extra['status'] is String && extra['status'].toString().isNotEmpty) {
          _status = extra['status'].toString();
        }
        _newFiles = FormDraftService.restoreXFiles(extra['newFiles']);
      },
      hasExtraChanges: () => _status != widget.initialStatus || _newFiles.isNotEmpty,
      resetExtra: () {
        _status = widget.initialStatus;
        _newFiles = const [];
      },
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
    _editLogDraft!.attachAndRestore();
  }

  @override
  void dispose() {
    _editLogDraft?.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    final isInProgress = _status == 'InProgress';
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final isDesktop = widget.isDesktop;

    final titleText = lang == 'mr' ? 'प्रगती नोंद संपादित करा' : (lang == 'hi' ? 'प्रगति विवरण संपादित करें' : 'Edit Progress Log');
    final subtitleStatus = isInProgress
        ? '${lang == "mr" ? "स्थिती: " : (lang == "hi" ? "स्थिति: " : "Status: ")}${AppTranslations.getStatus("inprogress", lang)}'
        : '${lang == "mr" ? "स्थिती: " : (lang == "hi" ? "स्थिति: " : "Status: ")}${AppTranslations.getStatus("resolved", lang)}';
    final logNoteLabel = lang == 'mr' ? 'नोंद तपशील' : (lang == 'hi' ? 'विवरण टिप्पणी' : 'Log Note');
    final logNoteHint = lang == 'mr' ? 'तपशील प्रविष्ट करा...' : (lang == 'hi' ? 'विवरण दर्ज करें...' : 'Enter log description...');
    final addPhotosLabel = lang == 'mr' ? 'अजून फोटो जोडा' : (lang == 'hi' ? 'अधिक फोटो जोड़ें' : 'Add More Photos');
    final cancelText = lang == 'mr' ? 'रद्द करा' : (lang == 'hi' ? 'रद्द करें' : 'Cancel');
    final saveChangesText = lang == 'mr' ? 'बदल जतन करा' : (lang == 'hi' ? 'परिवर्तन सहेजें' : 'Save Changes');

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      padding: EdgeInsets.only(bottom: isDesktop ? 0 : bottomInset),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: isDesktop ? BorderRadius.circular(16) : const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 20,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isDesktop)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
              decoration: const BoxDecoration(
                color: Color(0xFFF8FAFC),
                border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFBFDBFE)),
                        ),
                        child: const Icon(Icons.edit_note_rounded, color: Color(0xFF1D4ED8), size: 18),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            titleText,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: Color(0xFF0F172A)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitleStatus,
                            style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                          ),
                        ],
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B), size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            )
          else
            AppModalHeader(
              icon: Icons.edit_note_rounded,
              title: titleText,
              subtitle: subtitleStatus,
              onClose: () => Navigator.pop(context),
            ),

          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(20),
              children: [
                DraftStatusBanner(
                  visible: _editLogDraft?.hasDraft ?? false,
                  lang: lang,
                  onClear: () => _editLogDraft?.clearDraft(),
                ),
                // Status Selector Tabs
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(10)),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () {
                            setState(() => _status = 'InProgress');
                            _editLogDraft?.notifyChanged();
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: isInProgress ? Colors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: isInProgress ? const [BoxShadow(color: Color(0x0A000000), blurRadius: 4, offset: Offset(0, 1))] : null,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              AppTranslations.getStatus('inprogress', lang),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: isInProgress ? const Color(0xFF0284C7) : const Color(0xFF64748B),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: InkWell(
                          onTap: () {
                            setState(() => _status = 'Resolved');
                            _editLogDraft?.notifyChanged();
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: !isInProgress ? Colors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: !isInProgress ? const [BoxShadow(color: Color(0x0A000000), blurRadius: 4, offset: Offset(0, 1))] : null,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              AppTranslations.getStatus('resolved', lang),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: !isInProgress ? const Color(0xFF16A34A) : const Color(0xFF64748B),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),
                AppFieldLabel(label: logNoteLabel, isRequired: true),
                TextField(
                  controller: _noteController,
                  maxLines: 4,
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    hintText: logNoteHint,
                    hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF0284C7), width: 1.5)),
                    contentPadding: const EdgeInsets.all(12),
                  ),
                ),

                const SizedBox(height: 14),

                if (_images.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 70,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _images.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (ctx, idx) {
                        final img = _images[idx];
                        return Stack(
                          children: [
                            Container(
                              width: 70,
                              height: 70,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFCBD5E1)),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: img.url.startsWith('/')
                                  ? Image.file(File(img.url), fit: BoxFit.cover)
                                  : Image.network(img.url, fit: BoxFit.cover),
                            ),
                            Positioned(
                              top: 2,
                              right: 2,
                              child: InkWell(
                                onTap: () => setState(() => _images.removeAt(idx)),
                                child: Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                                  child: const Icon(Icons.close, color: Colors.white, size: 12),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],

                const SizedBox(height: 14),

                AppImagePickerField(
                  label: addPhotosLabel,
                  allowMultiple: true,
                  initialFiles: _newFiles,
                  onFilesChanged: (files) {
                    setState(() => _newFiles = files);
                    _editLogDraft?.notifyChanged();
                  },
                ),

                if (!isDesktop) ...[
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: Text(cancelText, style: const TextStyle(color: Color(0xFF475569), fontWeight: FontWeight.w700)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () async {
                            final note = _noteController.text.trim();
                            final ok = await validateAndShowRequiredPopup(
                              context,
                              lang: lang,
                              fields: [RequiredFieldCheck(logNoteLabel, note.isEmpty)],
                            );
                            if (!ok) return;
                            final allAttachments = List<ComplaintAttachment>.from(_images);
                            for (final f in _newFiles) {
                              allAttachments.add(ComplaintAttachment(
                                url: f.path,
                                type: 'image/jpeg',
                                name: f.name,
                              ));
                            }
                            await _editLogDraft?.markSubmitted();
                            widget.onSubmit(note, _status, allAttachments);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0284C7),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: Text(saveChangesText, style: const TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          if (isDesktop)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              decoration: const BoxDecoration(
                color: Color(0xFFF8FAFC),
                border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    ),
                    child: Text(cancelText, style: const TextStyle(fontSize: 13, color: Color(0xFF475569))),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: () async {
                      final note = _noteController.text.trim();
                      final ok = await validateAndShowRequiredPopup(
                        context,
                        lang: lang,
                        fields: [RequiredFieldCheck(logNoteLabel, note.isEmpty)],
                      );
                      if (!ok) return;
                      final allAttachments = List<ComplaintAttachment>.from(_images);
                      for (final f in _newFiles) {
                        allAttachments.add(ComplaintAttachment(
                          url: f.path,
                          type: 'image/jpeg',
                          name: f.name,
                        ));
                      }
                      await _editLogDraft?.markSubmitted();
                      widget.onSubmit(note, _status, allAttachments);
                    },
                    icon: const Icon(Icons.check_rounded, size: 16),
                    label: Text(saveChangesText, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0284C7),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      elevation: 0,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

