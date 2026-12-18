import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/staff_permissions.dart';
import '../../../core/localization/app_translations.dart';
import '../../../data/models/team_model.dart';
import '../../../data/repositories/team_repository.dart';
import '../../providers/auth_provider.dart';
import '../../providers/language_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../widgets/app_modal_sheet.dart';

/// Opens a dedicated modal bottom sheet to grant or remove feature access
/// permissions and work-assignment rights for an existing team member.
Future<void> showTeamAccessControlSheet({
  required BuildContext context,
  required WidgetRef ref,
  required TeamMemberModel member,
  required ValueChanged<TeamMemberModel> onSaved,
}) async {
  final lang = ref.read(appLanguageProvider);
  final tenantState = ref.read(tenantProvider);
  final availablePermissions = getAvailableStaffPermissions(lang, tenantState);
  List<String> selectedPermissions = sanitizeSelectedStaffPermissions(
    member.permissions ?? const <String>[],
    tenantState,
  );
  bool canAssignWork = member.canAssignWork;
  bool isSaving = false;
  String permSearch = '';
  String? formError;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (modalCtx, setModalState) {
        final allSelected = availablePermissions.isNotEmpty &&
            availablePermissions.every((p) => selectedPermissions.contains(p.id));
        final filteredPermissions = permSearch.trim().isEmpty
            ? availablePermissions
            : availablePermissions.where((p) {
                final q = permSearch.trim().toLowerCase();
                return p.label.toLowerCase().contains(q) || p.id.toLowerCase().contains(q);
              }).toList();

        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            boxShadow: [
              BoxShadow(
                color: Colors.black26,
                blurRadius: 20,
                offset: Offset(0, -4),
              ),
            ],
          ),
          child: Column(
            children: [
              AppModalHeader(
                icon: Icons.admin_panel_settings_outlined,
                title: AppTranslations.pick(
                  lang,
                  en: 'Manage Feature Access',
                  mr: 'वैशिष्ट्य अधिकार नियंत्रण',
                  hi: 'फ़ीचर एक्सेस प्रबंधित करें',
                ),
                subtitle: '${member.displayNameFor(lang)} • ${member.roleLabel(lang)}',
                onClose: isSaving ? null : () => Navigator.pop(ctx),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.only(
                    left: 16,
                    right: 16,
                    top: 14,
                    bottom: MediaQuery.of(modalCtx).viewInsets.bottom + 20,
                  ),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  '${AppTranslations.formatDigits('${selectedPermissions.length}', lang)} / ${AppTranslations.formatDigits('${availablePermissions.length}', lang)} ${AppTranslations.pick(lang, en: 'selected', mr: 'अधिकार निवडले', hi: 'चयनित')}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                ),
                              ),
                              TextButton(
                                onPressed: () {
                                  setModalState(() {
                                    if (allSelected) {
                                      selectedPermissions.clear();
                                    } else {
                                      selectedPermissions = availablePermissions.map((p) => p.id).toList();
                                    }
                                  });
                                },
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: Text(
                                  allSelected
                                      ? AppTranslations.pick(lang, en: 'Deselect All', mr: 'सर्व काढा', hi: 'सभी हटाएँ')
                                      : AppTranslations.pick(lang, en: 'Select All', mr: 'सर्व निवडा', hi: 'सभी चुनें'),
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            onChanged: (val) => setModalState(() => permSearch = val),
                            decoration: InputDecoration(
                              hintText: AppTranslations.pick(
                                lang,
                                en: 'Search features to add or remove...',
                                mr: 'वैशिष्ट्ये शोधा...',
                                hi: 'फ़ीचर खोजें...',
                              ),
                              hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12.5),
                              prefixIcon: const Icon(Icons.search_rounded, size: 17, color: Color(0xFF94A3B8)),
                              filled: true,
                              fillColor: Colors.white,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                              ),
                            ),
                          ),
                          const Divider(height: 12, color: Color(0xFFE2E8F0)),
                          SizedBox(
                            height: 240,
                            child: Material(
                              type: MaterialType.transparency,
                              child: ListView.builder(
                                shrinkWrap: true,
                                itemCount: filteredPermissions.length,
                                itemBuilder: (context, idx) {
                                  final perm = filteredPermissions[idx];
                                  final isChecked = selectedPermissions.contains(perm.id);
                                  return CheckboxListTile(
                                    dense: true,
                                    visualDensity: const VisualDensity(horizontal: -4, vertical: -4),
                                    contentPadding: EdgeInsets.zero,
                                    activeColor: const Color(0xFF0284C7),
                                    title: Text(perm.label, style: const TextStyle(fontSize: 13)),
                                    value: isChecked,
                                    onChanged: (val) {
                                      setModalState(() {
                                        if (val == true) {
                                          if (!selectedPermissions.contains(perm.id)) {
                                            selectedPermissions.add(perm.id);
                                          }
                                        } else {
                                          selectedPermissions.remove(perm.id);
                                        }
                                      });
                                    },
                                  );
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Checkbox(
                            value: canAssignWork,
                            activeColor: const Color(0xFF0284C7),
                            onChanged: (val) => setModalState(() => canAssignWork = val ?? false),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppTranslations.pick(
                                    lang,
                                    en: 'Assign Work to Other Staff',
                                    mr: 'इतर कर्मचाऱ्यांना काम सोपवण्याची परवानगी द्या',
                                    hi: 'अन्य कर्मचारियों को कार्य सौंपने की अनुमति दें',
                                  ),
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  AppTranslations.pick(
                                    lang,
                                    en: 'Allow this user to delegate tasks and citizen complaints to other staff members.',
                                    mr: 'या युझरला इतर कर्मचाऱ्यांना तक्रारी व कार्ये वाटप करण्याचे अधिकार मिळतील.',
                                    hi: 'इस उपयोगकर्ता को अन्य कर्मचारियों को शिकायतें और कार्य आवंटित करने की अनुमति मिलेगी।',
                                  ),
                                  style: const TextStyle(fontSize: 11, color: Color(0xFF334155)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (formError != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        formError!,
                        style: const TextStyle(color: Color(0xFF0284C7), fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                    ],
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton.icon(
                        icon: isSaving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              )
                            : const Icon(Icons.save_rounded, size: 18, color: Colors.white),
                        label: Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Save Access Control',
                            mr: 'अधिकार जतन करा',
                            hi: 'एक्सेस सहेजें',
                          ),
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: isSaving
                            ? null
                            : () async {
                                final validPermissions = sanitizeSelectedStaffPermissions(
                                  selectedPermissions,
                                  tenantState,
                                );
                                setModalState(() {
                                  isSaving = true;
                                  formError = null;
                                });
                                try {
                                  final messenger = ScaffoldMessenger.of(context);
                                  final repo = ref.read(teamRepoProvider);
                                  final updated = await repo.updateMemberAccess(
                                    memberId: member.id,
                                    permissions: validPermissions,
                                    canAssignWork: canAssignWork,
                                    tenantId: member.tenantId ?? tenantState.tenant?.id,
                                  );
                                  ref.read(authStateProvider.notifier).syncMemberPermissionsIfSelf(
                                        updated.id,
                                        updated.permissions ?? validPermissions,
                                      );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  onSaved(updated);
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        AppTranslations.pick(
                                          lang,
                                          en: 'Feature access updated successfully!',
                                          mr: 'वैशिष्ट्य अधिकार यशस्वीरित्या अद्यतनित केले!',
                                          hi: 'फीचर एक्सेस सफलतापूर्वक अपडेट किया गया!',
                                        ),
                                      ),
                                      backgroundColor: const Color(0xFF0284C7),
                                    ),
                                  );
                                } catch (e) {
                                  setModalState(() {
                                    isSaving = false;
                                    formError = TeamRepository.formatCreateStaffError(e);
                                  });
                                }
                              },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
