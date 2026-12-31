import '../localization/app_translations.dart';
import '../../presentation/providers/tenant_provider.dart';

class StaffPermissionOption {
  final String id;
  final String label;

  const StaffPermissionOption({
    required this.id,
    required this.label,
  });
}

/// Complete list of module access-control permissions matching web StaffList.tsx.
List<StaffPermissionOption> getAllStaffPermissions(String lang) {
  return [
    StaffPermissionOption(
      id: 'complaints',
      label: AppTranslations.pick(lang, en: 'Complaints & Requests', mr: 'तक्रारी व विनंत्या', hi: 'शिकायतें और अनुरोध'),
    ),
    StaffPermissionOption(
      id: 'letters',
      label: AppTranslations.pick(lang, en: 'Letters & Applications', mr: 'पत्रव्यवहार व अर्ज', hi: 'पत्र और आवेदन'),
    ),
    StaffPermissionOption(
      id: 'tasks',
      label: AppTranslations.pick(lang, en: 'Diary', mr: 'दैनंदिनी', hi: 'डायरी'),
    ),
    StaffPermissionOption(
      id: 'visitors',
      label: AppTranslations.pick(lang, en: 'Visitor Log', mr: 'अभ्यागत नोंद', hi: 'आगंतुक रजिस्टर'),
    ),
    StaffPermissionOption(
      id: 'schemes',
      label: AppTranslations.pick(lang, en: 'Government Schemes', mr: 'शासकीय योजना', hi: 'सरकारी योजनाएं'),
    ),
    StaffPermissionOption(
      id: 'ward_problems',
      label: AppTranslations.pick(lang, en: 'Ward Problems', mr: 'प्रभाग समस्या', hi: 'वार्ड समस्याएं'),
    ),
    StaffPermissionOption(
      id: 'ward_info',
      label: AppTranslations.pick(lang, en: 'Ward Map', mr: 'प्रभाग नकाशा', hi: 'वार्ड मानचित्र'),
    ),
    StaffPermissionOption(
      id: 'work_history',
      label: AppTranslations.pick(lang, en: 'Work History', mr: 'कामांचा इतिहास', hi: 'कार्य इतिहास'),
    ),
    StaffPermissionOption(
      id: 'improvements',
      label: AppTranslations.pick(lang, en: 'Ward Improvements', mr: 'प्रभाग सुधारणा', hi: 'वार्ड सुधार'),
    ),
    StaffPermissionOption(
      id: 'provision',
      label: AppTranslations.pick(lang, en: 'Ward Provision', mr: 'प्रभाग तरतूद', hi: 'वार्ड प्रावधान'),
    ),
    StaffPermissionOption(
      id: 'gb_register',
      label: AppTranslations.pick(lang, en: 'GB Register / Diary', mr: 'जीबी रजिस्टर', hi: 'जीबी रजिस्टर / डायरी'),
    ),
    StaffPermissionOption(
      id: 'budget',
      label: AppTranslations.pick(lang, en: 'Ward Budget', mr: 'प्रभाग अंदाजपत्रक', hi: 'वार्ड बजट'),
    ),
    StaffPermissionOption(
      id: 'gov_office',
      label: AppTranslations.pick(lang, en: 'Government Offices', mr: 'शासकीय कार्यालये', hi: 'सरकारी कार्यालय'),
    ),
    // Hidden globally across all IDs:
    // StaffPermissionOption(
    //   id: 'social',
    //   label: AppTranslations.pick(lang, en: 'Social Media Analytics', mr: 'सोशल मीडिया ॲनालिटिक्स', hi: 'सोशल मीडिया एनालिटिक्स'),
    // ),
    StaffPermissionOption(
      id: 'newspaper',
      label: AppTranslations.pick(lang, en: 'Newspaper Clippings', mr: 'वर्तमानपत्र कात्रणे', hi: 'समाचार पत्र कतरनें'),
    ),
    StaffPermissionOption(
      id: 'media_tracking',
      label: AppTranslations.pick(lang, en: 'Media Tracking', mr: 'मीडिया ट्रॅकिंग', hi: 'मीडिया ट्रैकिंग'),
    ),
    StaffPermissionOption(
      id: 'bot',
      label: AppTranslations.pick(lang, en: 'WhatsApp Bot', mr: 'व्हॉट्सॲप बॉट', hi: 'व्हाट्सएप बॉट'),
    ),
    StaffPermissionOption(
      id: 'ai_content',
      label: AppTranslations.pick(lang, en: 'AI Content Studio', mr: 'एआय कंटेंट स्टुडिओ', hi: 'एआई कंटेंट स्टूडियो'),
    ),
    StaffPermissionOption(
      id: 'psd_editor',
      label: AppTranslations.pick(lang, en: 'PSD & Banner Editor', mr: 'PSD व बॅनर एडिटर', hi: 'PSD एवं बैनर एडिटर'),
    ),
    StaffPermissionOption(
      id: 'events',
      label: AppTranslations.pick(lang, en: 'Events & Invites', mr: 'कार्यक्रम व निमंत्रणे', hi: 'कार्यक्रम और निमंत्रण'),
    ),
    StaffPermissionOption(
      id: 'gallery',
      label: AppTranslations.pick(lang, en: 'Media Gallery', mr: 'फोटो गॅलरी', hi: 'मीडिया गैलरी'),
    ),
    StaffPermissionOption(
      id: 'results',
      label: AppTranslations.pick(lang, en: 'Election Results', mr: 'निवडणूक निकाल', hi: 'चुनाव परिणाम'),
    ),
    StaffPermissionOption(
      id: 'sadasya',
      label: AppTranslations.pick(lang, en: 'Party Members (Sadasya)', mr: 'पक्ष सदस्य', hi: 'पार्टी सदस्य'),
    ),
    StaffPermissionOption(
      id: 'surveys',
      label: AppTranslations.pick(lang, en: 'Surveys', mr: 'जनमत चाचण्या', hi: 'सर्वेक्षण'),
    ),
    StaffPermissionOption(
      id: 'voters',
      label: AppTranslations.pick(lang, en: 'Voter Search', mr: 'मतदार यादी शोध', hi: 'मतदाता खोज'),
    ),
    StaffPermissionOption(
      id: 'social_organizations',
      label: AppTranslations.pick(lang, en: 'NGO & Mandals Info', mr: 'मंडळ व संस्था', hi: 'एनजीओ व मंडल जानकारी'),
    ),
    StaffPermissionOption(
      id: 'housing_societies',
      label: AppTranslations.pick(lang, en: 'Society Chairmans & Voters', mr: 'सोसायटी अध्यक्ष व मतदार', hi: 'सोसायटी अध्यक्ष व मतदाता'),
    ),
    StaffPermissionOption(
      id: 'voter_forms',
      label: AppTranslations.pick(lang, en: 'Voter Forms', mr: 'मतदार अर्ज', hi: 'मतदाता फॉर्म'),
    ),
    StaffPermissionOption(
      id: 'karyakarta_work',
      label: AppTranslations.pick(lang, en: 'Karyakarta Work Management', mr: 'कार्यकर्ता काम व्यवस्थापन', hi: 'कार्यकर्ता कार्य प्रबंधन'),
    ),
    StaffPermissionOption(
      id: 'opposition',
      label: AppTranslations.pick(lang, en: 'Opposition Info', mr: 'विरोधी पक्ष माहिती', hi: 'विपक्ष जानकारी'),
    ),
    StaffPermissionOption(
      id: 'staff',
      label: AppTranslations.pick(lang, en: 'Staff Management', mr: 'संघ व्यवस्थापन', hi: 'टीम प्रबंधन'),
    ),
    StaffPermissionOption(
      id: 'public_comm',
      label: AppTranslations.pick(lang, en: 'Public Communication (All)', mr: 'जनसंपर्क (सर्व)', hi: 'जनसंपर्क (सभी)'),
    ),
    StaffPermissionOption(
      id: 'sms',
      label: AppTranslations.pick(lang, en: 'Send SMS', mr: 'SMS पाठवा', hi: 'SMS भेजें'),
    ),
    StaffPermissionOption(
      id: 'whatsapp',
      label: AppTranslations.pick(lang, en: 'WhatsApp Message', mr: 'व्हॉट्सॲप संदेश', hi: 'व्हाट्सएप संदेश'),
    ),
    StaffPermissionOption(
      id: 'voice_call',
      label: AppTranslations.pick(lang, en: 'Voice Call', mr: 'व्हॉइस कॉल', hi: 'वॉइस कॉल'),
    ),
    StaffPermissionOption(
      id: 'ai_voice_call',
      label: AppTranslations.pick(lang, en: 'AI Voice Call', mr: 'AI व्हॉइस कॉल', hi: 'AI वॉइस कॉल'),
    ),
    StaffPermissionOption(
      id: 'conference_room',
      label: AppTranslations.pick(lang, en: 'Conference Room', mr: 'कॉन्फरन्स रूम', hi: 'कॉन्फ्रेंस रूम'),
    ),
    StaffPermissionOption(
      id: 'whatsapp_call',
      label: AppTranslations.pick(lang, en: 'WhatsApp Call', mr: 'व्हॉट्सॲप कॉल', hi: 'व्हाट्सएप कॉल'),
    ),
    StaffPermissionOption(
      id: 'analysis',
      label: AppTranslations.pick(lang, en: 'Analysis Strategy', mr: 'विश्लेषण धोरण', hi: 'विश्लेषण रणनीति'),
    ),
    StaffPermissionOption(
      id: 'profile_settings',
      label: AppTranslations.pick(lang, en: 'Profile Settings', mr: 'प्रोफाइल सेटिंग्ज', hi: 'प्रोफाइल सेटिंग्स'),
    ),
  ];
}

List<StaffPermissionOption> getAvailableStaffPermissions(
  String lang,
  TenantState tenantState,
) {
  final all = getAllStaffPermissions(lang);
  if (!tenantState.featureAccessReady) return all;
  return all.where((p) => tenantState.hasFeature(p.id)).toList();
}

String resolveStaffPermissionLabel(String permId, String lang) {
  for (final item in getAllStaffPermissions(lang)) {
    if (item.id == permId) return item.label;
  }
  return permId;
}

List<String> sanitizeSelectedStaffPermissions(
  Iterable<String>? raw,
  TenantState tenantState,
) {
  if (raw == null) return [];
  final availableIds = getAvailableStaffPermissions('en', tenantState).map((e) => e.id).toSet();
  final result = <String>[];
  for (final id in raw) {
    if (availableIds.contains(id) && !result.contains(id)) {
      result.add(id);
    }
  }
  return result;
}
