import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:url_launcher/url_launcher.dart';
import '../../../core/localization/app_translations.dart';
import '../../../core/services/translation_service.dart';
import '../../../data/models/tenant_model.dart';
import '../../../data/models/visitor_model.dart';
import '../../widgets/app_date_picker.dart';
import '../../widgets/app_dropdown.dart';
import '../../widgets/app_pdf_report_theme.dart';
import '../../widgets/app_report_preview_modal.dart';

/// Structured 3-language Thanksgiving & RSVP Availability Confirmation Letter.
class ThanksgivingLetterContent {
  final String officeHeader;
  final String constituencyLine;
  final String dateFormatted;
  final String refNumber;
  final String recipientTitle;
  final String recipientName;
  final String venueLine;
  final String subject;
  final String salutation;
  final String paragraph1;
  final String paragraph2;
  final String paragraph3;
  final String closing;
  final String signatoryName;
  final String signatoryRole;
  final String occasionLabel;
  final String eventScheduleLine;
  final String plainWhatsAppMessage;

  const ThanksgivingLetterContent({
    required this.officeHeader,
    required this.constituencyLine,
    required this.dateFormatted,
    required this.refNumber,
    required this.recipientTitle,
    required this.recipientName,
    required this.venueLine,
    required this.subject,
    required this.salutation,
    required this.paragraph1,
    required this.paragraph2,
    required this.paragraph3,
    required this.closing,
    required this.signatoryName,
    required this.signatoryRole,
    required this.occasionLabel,
    required this.eventScheduleLine,
    required this.plainWhatsAppMessage,
  });
}

class VisitorThanksgivingLetterHelper {
  VisitorThanksgivingLetterHelper._();

  static String localizePurpose(String purpose, String lang) {
    final clean = purpose.trim();
    switch (clean.toLowerCase()) {
      case 'complaint':
        return AppTranslations.pick(lang, en: 'Complaint', mr: 'तक्रार', hi: 'शिकायत');
      case 'meeting':
        return AppTranslations.pick(lang, en: 'Meeting', mr: 'भेट / चर्चा', hi: 'बैठक / चर्चा');
      case 'invitation':
        return AppTranslations.pick(lang, en: 'Invitation', mr: 'निमंत्रण', hi: 'निमंत्रण');
      case 'greeting':
        return AppTranslations.pick(lang, en: 'Greeting', mr: 'सत्कार / शुभेच्छा', hi: 'सत्कार / शुभकामना');
      case 'help':
        return AppTranslations.pick(lang, en: 'Help / Relief', mr: 'वैयक्तिक मदत', hi: 'व्यक्तिगत सहायता');
      case 'donation':
        return AppTranslations.pick(lang, en: 'Donation', mr: 'देणगी / निधी', hi: 'दान / निधि');
      case 'other':
        return AppTranslations.pick(lang, en: 'Other', mr: 'इतर', hi: 'अन्य');
      default:
        return clean.isEmpty ? '-' : AppTranslations.translateDirect(clean, lang: lang);
    }
  }

  static String localizeInvitationType(String? rawType, String lang) {
    final clean = (rawType ?? '').trim();
    if (clean.isEmpty) {
      return AppTranslations.pick(
        lang,
        en: 'Special Invitation Event',
        mr: 'विशेष निमंत्रण सोहळा',
        hi: 'विशेष निमंत्रण समारोह',
      );
    }

    switch (clean.toLowerCase()) {
      case 'marriage':
      case 'wedding':
        return AppTranslations.pick(
          lang,
          en: 'Marriage Ceremony',
          mr: 'शुभविवाह सोहळा',
          hi: 'शुभ विवाह समारोह',
        );
      case 'birthday':
        return AppTranslations.pick(
          lang,
          en: 'Birthday Celebration',
          mr: 'वाढदिवस सोहळा',
          hi: 'जन्मदिन समारोह',
        );
      case 'opening':
      case 'inauguration':
        return AppTranslations.pick(
          lang,
          en: 'Inauguration / Opening Ceremony',
          mr: 'उद्घाटन सोहळा',
          hi: 'उद्घाटन समारोह',
        );
      case 'engagement':
        return AppTranslations.pick(
          lang,
          en: 'Engagement Ceremony',
          mr: 'साखरपुडा सोहळा',
          hi: 'सगाई समारोह',
        );
      case 'house warming':
      case 'housewarming':
      case 'vastushanti':
        return AppTranslations.pick(
          lang,
          en: 'House Warming Ceremony',
          mr: 'गृहप्रवेश / वास्तुशांत सोहळा',
          hi: 'गृह प्रवेश समारोह',
        );
      case 'naming ceremony':
      case 'naming':
        return AppTranslations.pick(
          lang,
          en: 'Naming Ceremony',
          mr: 'नामकरण (बारसे) सोहळा',
          hi: 'नामकरण समारोह',
        );
      case 'felicitation':
        return AppTranslations.pick(
          lang,
          en: 'Felicitation Ceremony',
          mr: 'सत्कार समारंभ',
          hi: 'सम्मान समारोह',
        );
      case 'other':
        return AppTranslations.pick(
          lang,
          en: 'Special Ceremony',
          mr: 'विशेष सोहळा',
          hi: 'विशेष समारोह',
        );
      default:
        return AppTranslations.translateDirect(clean, lang: lang);
    }
  }

  static String _syncTranslateOrTransliterate(
    String raw,
    String lang, {
    bool isName = false,
  }) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (!isName) {
      final areaHit = AppTranslations.getAreaName(trimmed, lang);
      if (areaHit != trimmed && areaHit != AppTranslations.formatDigits(trimmed, lang)) {
        return areaHit;
      }
    }
    final hit = DynamicTranslationService.getCachedTranslation(
      trimmed,
      lang,
      isName: isName,
    );
    if (hit != null && hit.trim().isNotEmpty) {
      return hit;
    }
    if (!isName) {
      final direct = AppTranslations.translateDirect(trimmed, lang: lang);
      return direct;
    }
    return trimmed;
  }

  static Future<String> _asyncTranslateOrTransliterate(
    String raw,
    String lang, {
    bool isName = false,
  }) async {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (!isName) {
      final areaHit = AppTranslations.getAreaName(trimmed, lang);
      if (areaHit != trimmed && areaHit != AppTranslations.formatDigits(trimmed, lang)) {
        return areaHit;
      }
    }
    final cached = DynamicTranslationService.getCachedTranslation(
      trimmed,
      lang,
      isName: isName,
    );
    if (cached != null && cached.trim().isNotEmpty) return cached;
    return isName
        ? DynamicTranslationService.transliterateName(trimmed, lang)
        : DynamicTranslationService.translateText(trimmed, lang);
  }

  static String _formatEventDateLocalized(String rawDate, String lang) {
    final clean = rawDate.trim();
    if (clean.isEmpty) return '';
    for (final fmt in const ['yyyy-MM-dd', 'dd-MM-yyyy', 'dd/MM/yyyy', 'dd MMM yyyy']) {
      try {
        final dt = DateFormat(fmt, 'en_US').parseStrict(clean);
        return AppTranslations.formatDate(dt, lang, pattern: 'dd MMM yyyy');
      } catch (_) {}
    }
    try {
      final dt = DateTime.parse(clean);
      return AppTranslations.formatDate(dt, lang, pattern: 'dd MMM yyyy');
    } catch (_) {
      return AppTranslations.formatDigits(clean, lang);
    }
  }

  static String _formatEventTimeLocalized(String rawTime, String lang) {
    final clean = AppTranslations.normalizeAsciiDigits(rawTime.trim());
    if (clean.isEmpty) return '';
    if (lang == 'en') return clean;

    final m = RegExp(r'^(\d{1,2}):(\d{2})(?:\s*(AM|PM|am|pm))?$').firstMatch(clean);
    if (m != null) {
      var hour = int.tryParse(m.group(1)!) ?? 0;
      final min = m.group(2)!;
      final mer = m.group(3)?.toUpperCase();

      int hour24 = hour;
      if (mer == 'PM' && hour < 12) hour24 = hour + 12;
      if (mer == 'AM' && hour == 12) hour24 = 0;

      final hour12 = hour24 == 0 ? 12 : (hour24 > 12 ? hour24 - 12 : hour24);
      final digitsTime = AppTranslations.formatDigits('$hour12:$min', lang);

      if (lang == 'mr') {
        final period = hour24 < 12
            ? 'सकाळी'
            : (hour24 < 16
                ? 'दुपारी'
                : (hour24 < 20 ? 'सायंकाळी' : 'रात्री'));
        return '$period $digitsTime वाजता';
      }
      if (lang == 'hi') {
        final period = hour24 < 12
            ? 'सुबह'
            : (hour24 < 16
                ? 'दोपहर'
                : (hour24 < 20 ? 'शाम' : 'रात'));
        return '$period $digitsTime बजे';
      }
    }

    return AppTranslations.formatDigits(clean, lang);
  }

  static ({String subject, String paragraph1, String paragraph2}) _buildTailoredSentences({
    required String rawType,
    required String occasionLocalized,
    required String eventNameLocalized,
    required String dateFormatted,
    required String timeFormatted,
    required String venueLocalized,
    required String lang,
  }) {
    final typeLower = rawType.trim().toLowerCase();
    final hasTitle = eventNameLocalized.trim().isNotEmpty;

    final scheduleEn = dateFormatted.isNotEmpty
        ? ' scheduled on $dateFormatted${timeFormatted.isNotEmpty ? " at $timeFormatted" : ""}'
        : '';
    final scheduleMr = dateFormatted.isNotEmpty
        ? ' दि. $dateFormatted रोजी${timeFormatted.isNotEmpty ? " $timeFormatted" : ""}'
        : '';
    final scheduleHi = dateFormatted.isNotEmpty
        ? ' दिनांक $dateFormatted को${timeFormatted.isNotEmpty ? " $timeFormatted" : ""}'
        : '';

    String eventPhraseEn() {
      if (!hasTitle) return occasionLocalized;
      switch (typeLower) {
        case 'marriage':
        case 'wedding':
          return 'marriage ceremony of $eventNameLocalized';
        case 'birthday':
          return 'birthday celebration of $eventNameLocalized';
        case 'opening':
        case 'inauguration':
          return 'opening ceremony of $eventNameLocalized';
        case 'engagement':
          return 'engagement ceremony of $eventNameLocalized';
        case 'house warming':
        case 'housewarming':
        case 'vastushanti':
          return 'house warming ceremony of $eventNameLocalized';
        case 'naming ceremony':
        case 'naming':
          return 'naming ceremony of $eventNameLocalized';
        case 'felicitation':
          return 'felicitation ceremony of $eventNameLocalized';
        default:
          return '$occasionLocalized ($eventNameLocalized)';
      }
    }

    String eventPhraseMr() {
      if (!hasTitle) return occasionLocalized;
      switch (typeLower) {
        case 'marriage':
        case 'wedding':
          return '"$eventNameLocalized" या शुभविवाह सोहळ्या';
        case 'birthday':
          return '"$eventNameLocalized" या वाढदिवस सोहळ्या';
        case 'opening':
        case 'inauguration':
          return '"$eventNameLocalized" या उद्घाटन सोहळ्या';
        case 'engagement':
          return '"$eventNameLocalized" या साखरपुडा सोहळ्या';
        case 'house warming':
        case 'housewarming':
        case 'vastushanti':
          return '"$eventNameLocalized" या गृहप्रवेश सोहळ्या';
        case 'naming ceremony':
        case 'naming':
          return '"$eventNameLocalized" या नामकरण सोहळ्या';
        case 'felicitation':
          return '"$eventNameLocalized" या सत्कार समारंभा';
        default:
          return '"$eventNameLocalized" ($occasionLocalized)';
      }
    }

    String eventPhraseHi() {
      if (!hasTitle) return occasionLocalized;
      switch (typeLower) {
        case 'marriage':
        case 'wedding':
          return '"$eventNameLocalized" के शुभ विवाह समारोह';
        case 'birthday':
          return '"$eventNameLocalized" के जन्मदिन समारोह';
        case 'opening':
        case 'inauguration':
          return '"$eventNameLocalized" के उद्घाटन समारोह';
        case 'engagement':
          return '"$eventNameLocalized" के सगाई समारोह';
        case 'house warming':
        case 'housewarming':
        case 'vastushanti':
          return '"$eventNameLocalized" के गृह प्रवेश समारोह';
        case 'naming ceremony':
        case 'naming':
          return '"$eventNameLocalized" के नामकरण समारोह';
        case 'felicitation':
          return '"$eventNameLocalized" के सम्मान समारोह';
        default:
          return '"$eventNameLocalized" ($occasionLocalized)';
      }
    }

    String blessingEn() {
      switch (typeLower) {
        case 'marriage':
        case 'wedding':
          return 'to bless the couple and join your family in this joyous celebration';
        case 'birthday':
          return 'to extend my warmest birthday wishes and blessings';
        case 'opening':
        case 'inauguration':
          return 'and convey my heartfelt best wishes for grand success in this new venture';
        case 'engagement':
          return 'to congratulate the couple and share in your happiness';
        case 'house warming':
        case 'housewarming':
        case 'vastushanti':
          return 'to convey my warm wishes for peace, happiness, and prosperity in your new home';
        case 'naming ceremony':
        case 'naming':
          return 'to bless the little one and join in the family celebration';
        case 'felicitation':
          return 'to honor and celebrate this proud milestone together';
        default:
          return 'and join you on this special occasion';
      }
    }

    String blessingMr() {
      switch (typeLower) {
        case 'marriage':
        case 'wedding':
          return 'या मंगल प्रसंगी नवदांपत्यास आणि आपल्या परिवारास मनःपूर्वक शुभेच्छा देतो!';
        case 'birthday':
          return 'या आनंददायी प्रसंगी उत्तम आरोग्य आणि दीर्घायुष्याच्या मनःपूर्वक शुभेच्छा देतो!';
        case 'opening':
        case 'inauguration':
          return 'आपल्या या नवीन उपक्रमास व व्यवसायास भरघोस यशाच्या मनःपूर्वक शुभेच्छा देतो!';
        case 'engagement':
          return 'भावी आयुष्यासाठी व परिवारास मनःपूर्वक शुभेच्छा देतो!';
        case 'house warming':
        case 'housewarming':
        case 'vastushanti':
          return 'आपल्या नवीन वास्तूमध्ये सुख, शांती व समृद्धी नांदो, हीच मनःपूर्वक सदिच्छा!';
        case 'naming ceremony':
        case 'naming':
          return 'बाळास उत्तम आरोग्य व उदंड आयुष्याचे आशीर्वाद आणि परिवारास शुभेच्छा देतो!';
        case 'felicitation':
          return 'या गौरवास्पद कार्याबद्दल मनःपूर्वक अभिनंदन व पुढील वाटचालीस शुभेच्छा!';
        default:
          return 'आपला हा आनंदोत्सव अत्यंत उत्साहात आणि यशस्वीरीत्या पार पडो, हीच सदिच्छा!';
      }
    }

    String blessingHi() {
      switch (typeLower) {
        case 'marriage':
        case 'wedding':
          return 'इस मंगल अवसर पर नवदंपति एवं समस्त परिवार को हार्दिक शुभकामनाएं!';
        case 'birthday':
          return 'इस हर्षोल्लासपूर्ण अवसर पर उत्तम स्वास्थ्य एवं दीर्घायु की हार्दिक शुभकामनाएं!';
        case 'opening':
        case 'inauguration':
          return 'इस नए शुभारंभ की अपार सफलता हेतु हृदय से हार्दिक शुभकामनाएं!';
        case 'engagement':
          return 'भावी सुखमय जीवन के लिए हार्दिक बधाई एवं शुभकामनाएं!';
        case 'house warming':
        case 'housewarming':
        case 'vastushanti':
          return 'आपके नए घर में सुख, शांति एवं समृद्धि के वास की मंगल कामना करता हूँ!';
        case 'naming ceremony':
        case 'naming':
          return 'नन्हे शिशु को उज्ज्वल भविष्य एवं उत्तम स्वास्थ्य का आशीर्वाद और परिवार को शुभकामनाएं!';
        case 'felicitation':
          return 'इस गौरवपूर्ण उपलब्धि के लिए हार्दिक बधाई एवं उज्ज्वल भविष्य की शुभकामनाएं!';
        default:
          return 'यह शुभ आयोजन अत्यंत हर्षोल्लास एवं सफलता के साथ संपन्न हो, यही शुभकामना है!';
      }
    }

    final phraseEn = eventPhraseEn();
    final phraseMr = eventPhraseMr();
    final phraseHi = eventPhraseHi();

    final subject = AppTranslations.pick(
      lang,
      en: 'Subject: Invitation Acknowledgement & Presence Confirmation — ${hasTitle ? "$occasionLocalized ($eventNameLocalized)" : occasionLocalized}',
      mr: 'विषय: ${hasTitle ? "$eventNameLocalized ($occasionLocalized)" : occasionLocalized} निमंत्रणाबद्दल आभार आणि उपस्थितीची पुष्टी',
      hi: 'विषय: ${hasTitle ? "$eventNameLocalized ($occasionLocalized)" : occasionLocalized} निमंत्रण हेतु धन्यवाद एवं उपस्थिति की पुष्टि',
    );

    final paragraph1 = AppTranslations.pick(
      lang,
      en: 'Thank you very much for personally visiting our office and inviting me to the $phraseEn$scheduleEn at $venueLocalized.',
      mr: 'आपण आमच्या कार्यालयात प्रत्यक्ष भेट देऊन,$scheduleMr, $venueLocalized येथे आयोजित $phraseMrचे स्नेहपूर्ण निमंत्रण दिल्याबद्दल मनःपूर्वक आभार आणि धन्यवाद.',
      hi: 'आपने हमारे कार्यालय में पधारकर,$scheduleHi, $venueLocalized में आयोजित $phraseHi के लिए जो स्नेहपूर्ण निमंत्रण दिया है, उसके लिए आपका हृदय से बहुत-बहुत धन्यवाद।',
    );

    final paragraph2 = AppTranslations.pick(
      lang,
      en: 'Yes, I have received your kind invitation, and I confirm that I will be available for this $phraseEn ${blessingEn()}.',
      mr: 'आपले हे आग्रहाचे निमंत्रण मला सानंद प्राप्त झाले असून, मी $phraseMrसाठी नक्की उपस्थित राहीन याची खात्री देतो. ${blessingMr()}',
      hi: 'आपका यह आत्मीय निमंत्रण मुझे ससम्मान प्राप्त हुआ है और मैं यह सुनिश्चित करता हूँ कि $phraseHi में मैं अवश्य उपस्थित रहूंगा। ${blessingHi()}',
    );

    return (subject: subject, paragraph1: paragraph1, paragraph2: paragraph2);
  }

  static String _resolveTier(String? activeTier, {bool isAmdar = false}) {
    final t = (activeTier ?? '').trim().toLowerCase();
    if (t == 'amdar' || t == 'khasdar' || t == 'minister' || t == 'nagarsevak') {
      return t;
    }
    return isAmdar ? 'amdar' : 'nagarsevak';
  }

  static ({
    String officeHeaderRaw,
    String constituencyRaw,
    String roleTitle,
    bool hasWard,
  }) _tierBranding(String tier, String lang, TenantModel? tenant) {
    final isNonNagarsevak = tier != 'nagarsevak';

    late final String defaultOfficeEn;
    late final String defaultOfficeMr;
    late final String defaultOfficeHi;
    late final String defaultConstEn;
    late final String defaultConstMr;
    late final String defaultConstHi;
    late final String roleEn;
    late final String roleMr;
    late final String roleHi;

    switch (tier) {
      case 'amdar':
        defaultOfficeEn = 'Office of Hon. Amdar (MLA)';
        defaultOfficeMr = 'मा. आमदार जनसंपर्क कार्यालय';
        defaultOfficeHi = 'मान. विधायक जनसंपर्क कार्यालय';
        defaultConstEn = 'Vidhan Sabha Constituency';
        defaultConstMr = 'विधानसभा मतदारसंघ';
        defaultConstHi = 'विधानसभा क्षेत्र';
        roleEn = 'Hon. MLA (Amdar)';
        roleMr = 'मा. आमदार';
        roleHi = 'मान. विधायक';
        break;
      case 'khasdar':
        defaultOfficeEn = 'Office of Hon. Khasdar (MP)';
        defaultOfficeMr = 'मा. खासदार जनसंपर्क कार्यालय';
        defaultOfficeHi = 'मान. सांसद जनसंपर्क कार्यालय';
        defaultConstEn = 'Lok Sabha Constituency';
        defaultConstMr = 'लोकसभा मतदारसंघ';
        defaultConstHi = 'लोकसभा क्षेत्र';
        roleEn = 'Hon. MP (Khasdar)';
        roleMr = 'मा. खासदार';
        roleHi = 'मान. सांसद';
        break;
      case 'minister':
        defaultOfficeEn = 'Office of Hon. Minister';
        defaultOfficeMr = 'मा. मंत्री महोदय जनसंपर्क कार्यालय';
        defaultOfficeHi = 'मान. मंत्री महोदय जनसंपर्क कार्यालय';
        defaultConstEn = 'Ministry / Constituency';
        defaultConstMr = 'मंत्रालय / मतदारसंघ';
        defaultConstHi = 'मंत्रालय / क्षेत्र';
        roleEn = 'Hon. Minister';
        roleMr = 'मा. मंत्री';
        roleHi = 'मान. मंत्री';
        break;
      case 'nagarsevak':
      default:
        defaultOfficeEn = 'Office of Hon. Nagarsevak';
        defaultOfficeMr = 'मा. नगरसेवक जनसंपर्क कार्यालय';
        defaultOfficeHi = 'मान. नगरसेवक जनसंपर्क कार्यालय';
        defaultConstEn = 'Prabhag 12 Constituency';
        defaultConstMr = 'प्रभाग १२ कार्यक्षेत्र';
        defaultConstHi = 'वार्ड १२ कार्यक्षेत्र';
        roleEn = 'Hon. Nagarsevak';
        roleMr = 'मा. नगरसेवक';
        roleHi = 'मान. नगरसेवक';
        break;
    }

    final t = tenant;
    final officeHeaderRaw = lang == 'mr'
        ? ((t != null &&
                t.displayNameMarathi.trim().isNotEmpty &&
                !(isNonNagarsevak && t.displayNameMarathi.contains('नगरसेवक')))
            ? t.displayNameMarathi
            : defaultOfficeMr)
        : (lang == 'hi'
            ? ((t != null &&
                    t.displayNameEnglish.trim().isNotEmpty &&
                    t.displayNameEnglish != 'Nagar Sevak')
                ? t.displayNameEnglish
                : defaultOfficeHi)
            : ((t != null &&
                    t.displayNameEnglish.trim().isNotEmpty &&
                    t.displayNameEnglish != 'Nagar Sevak')
                ? t.displayNameEnglish
                : defaultOfficeEn));

    final rawWard = (tenant?.wardName ?? '').trim();
    final hasWard = rawWard.isNotEmpty;
    final constituencyRaw = hasWard
        ? (tier == 'amdar' ? AppTranslations.applyTierTerminology(rawWard, lang) : rawWard)
        : AppTranslations.pick(
            lang,
            en: defaultConstEn,
            mr: defaultConstMr,
            hi: defaultConstHi,
          );

    final roleTitle = AppTranslations.pick(
      lang,
      en: roleEn,
      mr: roleMr,
      hi: roleHi,
    );

    return (
      officeHeaderRaw: officeHeaderRaw,
      constituencyRaw: constituencyRaw,
      roleTitle: roleTitle,
      hasWard: hasWard,
    );
  }

  static ThanksgivingLetterContent _composeContent({
    required VisitorModel visitor,
    required String lang,
    required String officeHeader,
    required String constituencyLine,
    required String visitorNameLocalized,
    required String venueLocalized,
    required String occasionLocalized,
    required String eventNameLocalized,
    required String roleTitle,
  }) {
    final now = DateTime.now();
    final dateFormatted = AppTranslations.formatDate(now, lang, pattern: 'dd MMM yyyy');
    final numericDigits = visitor.id.replaceAll(RegExp(r'\D'), '');
    final numCode = numericDigits.isNotEmpty
        ? numericDigits.substring(0, numericDigits.length.clamp(1, 5))
        : (visitor.id.hashCode.abs() % 9000 + 1000).toString();
    final refNumber = 'INV/${AppTranslations.formatDigits('${now.year}/$numCode', lang)}';

    final occasionLabel = eventNameLocalized.isNotEmpty
        ? '$occasionLocalized — $eventNameLocalized'
        : occasionLocalized;

    final evDateFormatted = _formatEventDateLocalized(visitor.eventDate ?? '', lang);
    final evTimeFormatted = _formatEventTimeLocalized(visitor.eventTime ?? '', lang);

    final scheduleParts = <String>[
      if (evDateFormatted.isNotEmpty)
        AppTranslations.pick(
          lang,
          en: 'Date: $evDateFormatted',
          mr: 'दिनांक: $evDateFormatted',
          hi: 'तिथि: $evDateFormatted',
        ),
      if (evTimeFormatted.isNotEmpty)
        AppTranslations.pick(
          lang,
          en: 'Time: $evTimeFormatted',
          mr: 'वेळ: $evTimeFormatted',
          hi: 'समय: $evTimeFormatted',
        ),
    ];
    final eventScheduleLine = scheduleParts.isNotEmpty
        ? scheduleParts.join('  |  ')
        : AppTranslations.pick(
            lang,
            en: 'As scheduled in the invitation',
            mr: 'निमंत्रणातील वेळापत्रकानुसार',
            hi: 'निमंत्रण कार्यक्रम के अनुसार',
          );

    final recipientTitle = AppTranslations.pick(
      lang,
      en: 'To,',
      mr: 'प्रति,',
      hi: 'प्रति,',
    );
    final recipientName = AppTranslations.pick(
      lang,
      en: 'Shri / Smt. $visitorNameLocalized',
      mr: 'श्री. / सौ. $visitorNameLocalized',
      hi: 'श्री / श्रीमती $visitorNameLocalized',
    );
    final venueLine = AppTranslations.pick(
      lang,
      en: 'Venue / Address: $venueLocalized',
      mr: 'ठिकाण / पत्ता: $venueLocalized',
      hi: 'स्थान / पता: $venueLocalized',
    );

    final sentences = _buildTailoredSentences(
      rawType: visitor.invitationType ?? 'Other',
      occasionLocalized: occasionLocalized,
      eventNameLocalized: eventNameLocalized,
      dateFormatted: evDateFormatted,
      timeFormatted: evTimeFormatted,
      venueLocalized: venueLocalized,
      lang: lang,
    );

    final salutation = AppTranslations.pick(
      lang,
      en: 'Dear $visitorNameLocalized ji,',
      mr: 'सस्नेह नमस्कार $visitorNameLocalized जी,',
      hi: 'सादर नमस्कार $visitorNameLocalized जी,',
    );

    final paragraph3 = AppTranslations.pick(
      lang,
      en: 'Warmest congratulations and best wishes once again.',
      mr: 'पुन्हा एकदा मनःपूर्वक शुभेच्छा आणि धन्यवाद!',
      hi: 'एक बार पुनः हार्दिक बधाई एवं अनंत शुभकामनाएं!',
    );

    final closing = AppTranslations.pick(
      lang,
      en: 'With warm regards,',
      mr: 'आपला नम्र,',
      hi: 'भवदीय / सादर,',
    );

    final signatoryName = officeHeader;
    final signatoryRole = '$roleTitle • $constituencyLine';

    final whatsappMsg = [
      '*$officeHeader*',
      constituencyLine,
      '${AppTranslations.pick(lang, en: "Date", mr: "दिनांक", hi: "तिथि")}: $dateFormatted  |  ${AppTranslations.pick(lang, en: "Ref", mr: "संदर्भ", hi: "संदर्भ")}: $refNumber',
      '',
      '*${sentences.subject}*',
      '',
      salutation,
      '',
      sentences.paragraph1,
      '',
      sentences.paragraph2,
      '',
      paragraph3,
      '',
      closing,
      '*$signatoryName*',
      signatoryRole,
    ].join('\n');

    return ThanksgivingLetterContent(
      officeHeader: officeHeader,
      constituencyLine: constituencyLine,
      dateFormatted: dateFormatted,
      refNumber: refNumber,
      recipientTitle: recipientTitle,
      recipientName: recipientName,
      venueLine: venueLine,
      subject: sentences.subject,
      salutation: salutation,
      paragraph1: sentences.paragraph1,
      paragraph2: sentences.paragraph2,
      paragraph3: paragraph3,
      closing: closing,
      signatoryName: signatoryName,
      signatoryRole: signatoryRole,
      occasionLabel: occasionLabel,
      eventScheduleLine: eventScheduleLine,
      plainWhatsAppMessage: whatsappMsg,
    );
  }

  static ThanksgivingLetterContent buildLetter(
    VisitorModel visitor,
    String lang, {
    TenantModel? tenant,
    String? activeTier,
    bool isAmdar = false,
  }) {
    final tier = _resolveTier(activeTier, isAmdar: isAmdar);
    final branding = _tierBranding(tier, lang, tenant);

    final rawVenue = (visitor.eventVenue ?? '').trim().isNotEmpty
        ? visitor.eventVenue!.trim()
        : (visitor.area ?? '').trim();
    final venueFallback = AppTranslations.pick(
      lang,
      en: 'As per Invitation Card',
      mr: 'निमंत्रण पत्रिकेनुसार',
      hi: 'निमंत्रण पत्रिका के अनुसार',
    );

    final officeHeader = _syncTranslateOrTransliterate(branding.officeHeaderRaw, lang, isName: true);
    final constituencyLine = branding.hasWard
        ? _syncTranslateOrTransliterate(branding.constituencyRaw, lang)
        : branding.constituencyRaw;
    final visitorNameLocalized = _syncTranslateOrTransliterate(visitor.name, lang, isName: true);
    final venueLocalized = rawVenue.isNotEmpty
        ? _syncTranslateOrTransliterate(rawVenue, lang)
        : venueFallback;
    final occasionLocalized = localizeInvitationType(visitor.invitationType, lang);
    final customTitle = (visitor.eventTitle ?? '').trim();
    final eventNameLocalized = customTitle.isNotEmpty
        ? _syncTranslateOrTransliterate(customTitle, lang)
        : '';

    return _composeContent(
      visitor: visitor,
      lang: lang,
      officeHeader: officeHeader,
      constituencyLine: constituencyLine,
      visitorNameLocalized: visitorNameLocalized,
      venueLocalized: venueLocalized,
      occasionLocalized: occasionLocalized,
      eventNameLocalized: eventNameLocalized,
      roleTitle: branding.roleTitle,
    );
  }

  /// Fully translates/transliterates all dynamic names, venue, constituency, and event title into [lang].
  static Future<ThanksgivingLetterContent> buildTranslatedLetter(
    VisitorModel visitor,
    String lang, {
    TenantModel? tenant,
    String? activeTier,
    bool isAmdar = false,
  }) async {
    await DynamicTranslationService.ensureDiskCacheLoaded();

    final tier = _resolveTier(activeTier, isAmdar: isAmdar);
    final branding = _tierBranding(tier, lang, tenant);

    final rawVenue = (visitor.eventVenue ?? '').trim().isNotEmpty
        ? visitor.eventVenue!.trim()
        : (visitor.area ?? '').trim();
    final venueFallback = AppTranslations.pick(
      lang,
      en: 'As per Invitation Card',
      mr: 'निमंत्रण पत्रिकेनुसार',
      hi: 'निमंत्रण पत्रिका के अनुसार',
    );
    final customTitle = (visitor.eventTitle ?? '').trim();
    final rawInvType = (visitor.invitationType ?? '').trim();
    final isKnownInvType = rawInvType.isEmpty ||
        VisitorModel.invitationTypes.any((e) => e.toLowerCase() == rawInvType.toLowerCase());

    final results = await Future.wait([
      _asyncTranslateOrTransliterate(branding.officeHeaderRaw, lang, isName: true),
      branding.hasWard
          ? _asyncTranslateOrTransliterate(branding.constituencyRaw, lang)
          : Future.value(branding.constituencyRaw),
      _asyncTranslateOrTransliterate(visitor.name, lang, isName: true),
      rawVenue.isNotEmpty
          ? _asyncTranslateOrTransliterate(rawVenue, lang)
          : Future.value(venueFallback),
      customTitle.isNotEmpty
          ? _asyncTranslateOrTransliterate(customTitle, lang)
          : Future.value(''),
      isKnownInvType
          ? Future.value(localizeInvitationType(rawInvType, lang))
          : _asyncTranslateOrTransliterate(rawInvType, lang),
    ]);

    return _composeContent(
      visitor: visitor,
      lang: lang,
      officeHeader: results[0].trim().isNotEmpty ? results[0].trim() : branding.officeHeaderRaw,
      constituencyLine: results[1].trim().isNotEmpty ? results[1].trim() : branding.constituencyRaw,
      visitorNameLocalized: results[2].trim().isNotEmpty ? results[2].trim() : visitor.name.trim(),
      venueLocalized: results[3].trim().isNotEmpty ? results[3].trim() : venueFallback,
      eventNameLocalized: results[4].trim(),
      occasionLocalized: results[5].trim().isNotEmpty
          ? results[5].trim()
          : localizeInvitationType(rawInvType, lang),
      roleTitle: branding.roleTitle,
    );
  }

  static Future<void> sendViaWhatsApp(
    BuildContext context,
    VisitorModel visitor,
    String lang, {
    TenantModel? tenant,
    String? activeTier,
    bool isAmdar = false,
  }) async {
    final cleanDigits = visitor.mobile.replaceAll(RegExp(r'\D'), '');
    if (cleanDigits.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppTranslations.pick(
              lang,
              en: 'Visitor mobile number is missing.',
              mr: 'अभ्यागताचा मोबाईल क्रमांक उपलब्ध नाही.',
              hi: 'आगंतुक का मोबाइल नंबर उपलब्ध नहीं है।',
            ),
          ),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
      return;
    }

    final fullNumber = cleanDigits.length == 10 ? '91$cleanDigits' : cleanDigits;
    final letter = await buildTranslatedLetter(
      visitor,
      lang,
      tenant: tenant,
      activeTier: activeTier,
      isAmdar: isAmdar,
    );
    final uri = Uri.parse(
      'https://wa.me/$fullNumber?text=${Uri.encodeComponent(letter.plainWhatsAppMessage)}',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppTranslations.pick(
              lang,
              en: 'Unable to open WhatsApp on this device.',
              mr: 'या डिव्हाइसवर WhatsApp उघडता आले नाही.',
              hi: 'इस डिवाइस पर WhatsApp नहीं खुल सका।',
            ),
          ),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  static Future<void> generateAndPreviewPdf(
    BuildContext context,
    VisitorModel visitor,
    String lang, {
    TenantModel? tenant,
    String? activeTier,
    bool isAmdar = false,
  }) async {
    final letter = await buildTranslatedLetter(
      visitor,
      lang,
      tenant: tenant,
      activeTier: activeTier,
      isAmdar: isAmdar,
    );
    final useHarfBuzz = lang == 'mr' || lang == 'hi';
    final fileName =
        'Thanksgiving_Letter_${visitor.name.trim().replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}';

    Future<List<int>> buildBytes() async {
      final pageFmt = WebReportTheme.pageFormat;
      final cardInnerWidth = pageFmt.width - (28 * 2) - (24 * 2);

      Future<pw.Widget> textBlock(
        String text, {
        required double fontSize,
        required double maxWidth,
        bool bold = false,
        int colorHex = 0xFF1E293B,
        TextAlign align = TextAlign.left,
        double height = 1.5,
      }) async {
        if (useHarfBuzz) {
          return WebReportTheme.buildShapedTextWidget(
            text,
            fontSize: fontSize,
            maxWidth: maxWidth,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
            color: Color(colorHex),
            textAlign: align,
            height: height,
          );
        }
        return pw.Text(
          text,
          textAlign: align == TextAlign.right ? pw.TextAlign.right : pw.TextAlign.left,
          style: pw.TextStyle(
            fontSize: fontSize,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            color: PdfColor.fromInt(colorHex),
            lineSpacing: (height - 1.0) * fontSize * 0.45,
          ),
        );
      }

      final rendered = await Future.wait([
        textBlock(letter.officeHeader, fontSize: 13.5, maxWidth: cardInnerWidth * 0.62, bold: true, colorHex: 0xFF0369A1),
        textBlock(letter.constituencyLine, fontSize: 10.5, maxWidth: cardInnerWidth * 0.62, colorHex: 0xFF64748B),
        textBlock(letter.refNumber, fontSize: 10.5, maxWidth: cardInnerWidth * 0.34, bold: true, colorHex: 0xFF0369A1, align: TextAlign.right),
        textBlock(letter.dateFormatted, fontSize: 10.5, maxWidth: cardInnerWidth * 0.34, colorHex: 0xFF64748B, align: TextAlign.right),
        textBlock(letter.recipientTitle, fontSize: 11, maxWidth: cardInnerWidth, colorHex: 0xFF64748B),
        textBlock(letter.recipientName, fontSize: 12.5, maxWidth: cardInnerWidth, bold: true, colorHex: 0xFF0F172A),
        textBlock(letter.venueLine, fontSize: 11.5, maxWidth: cardInnerWidth, colorHex: 0xFF475569),
        textBlock(letter.subject, fontSize: 12, maxWidth: cardInnerWidth, bold: true, colorHex: 0xFF0369A1),
        textBlock(letter.salutation, fontSize: 12, maxWidth: cardInnerWidth, bold: true, colorHex: 0xFF1E293B),
        textBlock(letter.paragraph1, fontSize: 11.5, maxWidth: cardInnerWidth, colorHex: 0xFF334155, height: 1.55),
        textBlock(letter.paragraph2, fontSize: 11.5, maxWidth: cardInnerWidth, colorHex: 0xFF334155, height: 1.55),
        textBlock(letter.paragraph3, fontSize: 11.5, maxWidth: cardInnerWidth, bold: true, colorHex: 0xFF0F172A),
        textBlock(letter.closing, fontSize: 11.5, maxWidth: cardInnerWidth * 0.55, colorHex: 0xFF64748B, align: TextAlign.right),
        textBlock(letter.signatoryName, fontSize: 12, maxWidth: cardInnerWidth * 0.55, bold: true, colorHex: 0xFF0F172A, align: TextAlign.right),
        textBlock(letter.signatoryRole, fontSize: 10.5, maxWidth: cardInnerWidth * 0.55, colorHex: 0xFF64748B, align: TextAlign.right),
      ]);

      final pdf = await WebReportTheme.createDocument(lang: lang);
      pdf.addPage(
        pw.Page(
          pageFormat: pageFmt,
          margin: const pw.EdgeInsets.all(28),
          build: (pw.Context ctx) {
            return pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(24),
              decoration: pw.BoxDecoration(
                color: const PdfColor.fromInt(0xFFF8FAFC),
                borderRadius: pw.BorderRadius.circular(12),
                border: pw.Border.all(color: WebReportTheme.slate200),
              ),
              child: pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          rendered[0],
                          pw.SizedBox(height: 2),
                          rendered[1],
                        ],
                      ),
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.end,
                        children: [
                          rendered[2],
                          pw.SizedBox(height: 2),
                          rendered[3],
                        ],
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 12),
                  pw.Divider(color: const PdfColor.fromInt(0xFFCBD5E1), thickness: 1),
                  pw.SizedBox(height: 12),

                  rendered[4],
                  pw.SizedBox(height: 2),
                  rendered[5],
                  pw.SizedBox(height: 2),
                  rendered[6],
                  pw.SizedBox(height: 14),

                  rendered[7],
                  pw.SizedBox(height: 12),

                  rendered[8],
                  pw.SizedBox(height: 8),
                  rendered[9],
                  pw.SizedBox(height: 8),
                  rendered[10],
                  pw.SizedBox(height: 10),
                  rendered[11],
                  pw.SizedBox(height: 20),

                  pw.Align(
                    alignment: pw.Alignment.centerRight,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        rendered[12],
                        pw.SizedBox(height: 6),
                        rendered[13],
                        pw.SizedBox(height: 2),
                        rendered[14],
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
      return pdf.save();
    }

    if (!context.mounted) return;
    await AppReportPreviewModal.show(
      context: context,
      title: AppTranslations.pick(
        lang,
        en: 'Thanksgiving Letter',
        mr: 'निमंत्रण आभार पत्र',
        hi: 'निमंत्रण धन्यवाद पत्र',
      ),
      subtitle: '${letter.occasionLabel} • ${letter.refNumber}',
      fileName: fileName,
      onBuildPdf: () async => (await buildBytes()) as dynamic,
    );
  }

  /// Opens a clean interactive dialog showing the formatted Thanksgiving Letter
  /// with EN / MR / HI language switcher, Generate PDF, and Send via WhatsApp actions.
  static Future<void> showThanksgivingLetterModal(
    BuildContext context,
    VisitorModel visitor, {
    required String initialLang,
    TenantModel? tenant,
    String? activeTier,
    bool isAmdar = false,
  }) async {
    String modalLang = AppTranslations.supportedLanguages.contains(initialLang)
        ? initialLang
        : 'en';
    final Map<String, Future<ThanksgivingLetterContent>> futureCache = {};
    Future<ThanksgivingLetterContent> getFuture(String l) => futureCache.putIfAbsent(
          l,
          () => buildTranslatedLetter(
            visitor,
            l,
            tenant: tenant,
            activeTier: activeTier,
            isAmdar: isAmdar,
          ),
        );

    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return FutureBuilder<ThanksgivingLetterContent>(
            key: ValueKey('thanks_${visitor.id}_$modalLang'),
            initialData: buildLetter(
              visitor,
              modalLang,
              tenant: tenant,
              activeTier: activeTier,
              isAmdar: isAmdar,
            ),
            future: getFuture(modalLang),
            builder: (fbCtx, snap) {
              final letter = snap.data ??
                  buildLetter(
                    visitor,
                    modalLang,
                    tenant: tenant,
                    activeTier: activeTier,
                    isAmdar: isAmdar,
                  );
              final isTranslating = snap.connectionState == ConnectionState.waiting && modalLang != 'en';

              return Dialog(
                backgroundColor: Colors.white,
                insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620, maxHeight: 720),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Header
                      Container(
                        padding: const EdgeInsets.fromLTRB(18, 16, 12, 14),
                        decoration: const BoxDecoration(
                          color: Color(0xFFF0F9FF),
                          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                          border: Border(bottom: BorderSide(color: Color(0xFFBAE6FD))),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0284C7),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.mark_email_read_rounded, color: Colors.white, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    AppTranslations.pick(
                                      modalLang,
                                      en: 'Thanksgiving & Availability Letter',
                                      mr: 'निमंत्रण आभार व उपस्थिती पत्र',
                                      hi: 'निमंत्रण धन्यवाद एवं उपस्थिति पत्र',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${letter.occasionLabel} • ${letter.recipientName}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFF0369A1),
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      if (isTranslating) ...[
                                        const SizedBox(width: 8),
                                        const SizedBox(
                                          width: 12,
                                          height: 12,
                                          child: CircularProgressIndicator(strokeWidth: 1.8),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
                              onPressed: () => Navigator.pop(dialogCtx),
                            ),
                          ],
                        ),
                      ),

                  // 3-Language Switcher Bar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Row(
                      children: [
                        Text(
                          AppTranslations.pick(
                            modalLang,
                            en: 'Letter Language:',
                            mr: 'पत्राची भाषा:',
                            hi: 'पत्र की भाषा:',
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF475569),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final opt in const [
                                  ('en', 'English'),
                                  ('mr', 'मराठी'),
                                  ('hi', 'हिंदी'),
                                ]) ...[
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ChoiceChip(
                                      label: Text(opt.$2),
                                      selected: modalLang == opt.$1,
                                      showCheckmark: false,
                                      selectedColor: const Color(0xFF0284C7),
                                      backgroundColor: const Color(0xFFF8FAFC),
                                      labelStyle: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: modalLang == opt.$1
                                            ? Colors.white
                                            : const Color(0xFF475569),
                                      ),
                                      side: BorderSide(
                                        color: modalLang == opt.$1
                                            ? const Color(0xFF0284C7)
                                            : const Color(0xFFE2E8F0),
                                      ),
                                      onSelected: (_) => setModalState(() => modalLang = opt.$1),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Formatted Letter Preview Body
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        letter.officeHeader,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF0369A1),
                                        ),
                                      ),
                                      Text(
                                        letter.constituencyLine,
                                        style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                      ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      letter.refNumber,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF0369A1),
                                      ),
                                    ),
                                    Text(
                                      letter.dateFormatted,
                                      style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const Divider(height: 20, color: Color(0xFFCBD5E1)),
                            Text(letter.recipientTitle, style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B))),
                            Text(
                              letter.recipientName,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                            ),
                            Text(letter.venueLine, style: const TextStyle(fontSize: 12, color: Color(0xFF475569))),
                            const SizedBox(height: 12),
                            Text(
                              letter.subject,
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF0369A1)),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              letter.salutation,
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1E293B)),
                            ),
                            const SizedBox(height: 8),
                            Text(letter.paragraph1, style: const TextStyle(fontSize: 12.5, height: 1.5, color: Color(0xFF334155))),
                            const SizedBox(height: 8),
                            Text(letter.paragraph2, style: const TextStyle(fontSize: 12.5, height: 1.5, color: Color(0xFF334155))),
                            const SizedBox(height: 8),
                            Text(
                              letter.paragraph3,
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                            ),
                            const SizedBox(height: 14),
                            Align(
                              alignment: Alignment.centerRight,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(letter.closing, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                                  const SizedBox(height: 4),
                                  Text(
                                    letter.signatoryName,
                                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                                  ),
                                  Text(
                                    letter.signatoryRole,
                                    style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Bottom Actions: Generate Letter PDF + Send via WhatsApp
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              generateAndPreviewPdf(
                                context,
                                visitor,
                                modalLang,
                                tenant: tenant,
                                activeTier: activeTier,
                                isAmdar: isAmdar,
                              );
                            },
                            icon: const Icon(Icons.picture_as_pdf_rounded, size: 18, color: Color(0xFF0284C7)),
                            label: Text(
                              AppTranslations.pick(
                                modalLang,
                                en: 'Generate Letter',
                                mr: 'पत्र तयार करा (PDF)',
                                hi: 'पत्र जनरेट करें (PDF)',
                              ),
                              style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF0284C7)),
                            ),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              side: const BorderSide(color: Color(0xFF0284C7)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => sendViaWhatsApp(
                              dialogCtx,
                              visitor,
                              modalLang,
                              tenant: tenant,
                              activeTier: activeTier,
                              isAmdar: isAmdar,
                            ),
                            icon: const Icon(Icons.chat_rounded, size: 18, color: Colors.white),
                            label: Text(
                              AppTranslations.pick(
                                modalLang,
                                en: 'Send WhatsApp',
                                mr: 'WhatsApp वर पाठवा',
                                hi: 'WhatsApp से भेजें',
                              ),
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0284C7),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
            },
          );
        },
      ),
    );
  }
}

/// Shared dynamic Invitation Event Fields section shown when Purpose == 'Invitation' (or 'Greeting').
/// Used across Mobile Add, Mobile Edit, and Desktop Add/Edit modals with zero duplication.
class InvitationFieldsSection extends StatelessWidget {
  final String lang;
  final String selectedInvitationType;
  final ValueChanged<String> onInvitationTypeChanged;
  final TextEditingController customTypeController;
  final TextEditingController eventTitleController;
  final TextEditingController eventDateController;
  final TextEditingController eventTimeController;

  const InvitationFieldsSection({
    super.key,
    required this.lang,
    required this.selectedInvitationType,
    required this.onInvitationTypeChanged,
    required this.customTypeController,
    required this.eventTitleController,
    required this.eventDateController,
    required this.eventTimeController,
  });

  InputDecoration _inputDec(String hint, {Widget? suffixIcon}) {
    return InputDecoration(
      hintText: hint,
      suffixIcon: suffixIcon,
      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      filled: true,
      fillColor: Colors.white,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFBAE6FD), width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF0284C7), width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isOther = selectedInvitationType.toLowerCase() == 'other';
    final dropdownValue = VisitorModel.invitationTypes.contains(selectedInvitationType)
        ? selectedInvitationType
        : 'Other';

    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F9FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFBAE6FD)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.celebration_rounded, size: 17, color: Color(0xFF0284C7)),
              const SizedBox(width: 8),
              Text(
                AppTranslations.pick(
                  lang,
                  en: 'Invitation / Event Details',
                  mr: 'निमंत्रण / कार्यक्रमाचा तपशील',
                  hi: 'निमंत्रण / कार्यक्रम विवरण',
                ),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0369A1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Occasion Type Dropdown (Marriage, Birthday, Opening, ...)
          Text(
            AppTranslations.pick(
              lang,
              en: 'Invitation Occasion Type *',
              mr: 'कार्यक्रमाचा प्रकार *',
              hi: 'निमंत्रण कार्यक्रम का प्रकार *',
            ),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
          ),
          const SizedBox(height: 6),
          AppDropdown<String>(
            value: dropdownValue,
            height: 44,
            backgroundColor: Colors.white,
            borderColor: const Color(0xFFBAE6FD),
            items: VisitorModel.invitationTypes
                .map(
                  (t) => DropdownMenuItem<String>(
                    value: t,
                    child: Text(
                      VisitorThanksgivingLetterHelper.localizeInvitationType(t, lang),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: (val) {
              if (val != null) onInvitationTypeChanged(val);
            },
          ),

          if (isOther) ...[
            const SizedBox(height: 12),
            Text(
              AppTranslations.pick(
                lang,
                en: 'Specify Event Type',
                mr: 'इतर कार्यक्रमाचा प्रकार लिहा',
                hi: 'अन्य कार्यक्रम का प्रकार लिखें',
              ),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: customTypeController,
              decoration: _inputDec(
                AppTranslations.pick(
                  lang,
                  en: 'e.g. Anniversary, Puja, Silver Jubilee',
                  mr: 'उदा. वाढदिवस / वर्धापनदिन / पूजा',
                  hi: 'उदा. वर्षगांठ / पूजा / जयंती',
                ),
              ),
            ),
          ],

          const SizedBox(height: 12),
          Text(
            AppTranslations.pick(
              lang,
              en: 'Event / Function Name (Optional)',
              mr: 'कार्यक्रमाचे नाव / तपशील (ऐच्छिक)',
              hi: 'कार्यक्रम का नाम / विवरण (वैकल्पिक)',
            ),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: eventTitleController,
            decoration: _inputDec(
              AppTranslations.pick(
                lang,
                en: 'e.g. Rahul & Sneha Wedding / Sai Shop Opening',
                mr: 'उदा. शुभविवाह / नवीन दुकान उद्घाटन सोहळा',
                hi: 'उदा. शुभ विवाह / नई दुकान उद्घाटन',
              ),
            ),
          ),

          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Event Date',
                        mr: 'कार्यक्रमाची तारीख',
                        hi: 'कार्यक्रम की तिथि',
                      ),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: eventDateController,
                      readOnly: true,
                      onTap: () async {
                        final initial = DateTime.tryParse(eventDateController.text.trim()) ?? DateTime.now();
                        final picked = await showThemedDatePicker(
                          context: context,
                          initialDate: initial,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          eventDateController.text = DateFormat('yyyy-MM-dd').format(picked);
                        }
                      },
                      decoration: _inputDec(
                        AppTranslations.pick(
                          lang,
                          en: 'YYYY-MM-DD',
                          mr: 'वर्ष-महिना-दिनांक',
                          hi: 'वर्ष-माह-दिनांक',
                        ),
                        suffixIcon: const Icon(Icons.calendar_today_outlined, size: 16, color: Color(0xFF0284C7)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Event Time',
                        mr: 'कार्यक्रमाची वेळ',
                        hi: 'कार्यक्रम का समय',
                      ),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: eventTimeController,
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay.now(),
                        );
                        if (picked != null && context.mounted) {
                          eventTimeController.text = picked.format(context);
                        }
                      },
                      decoration: _inputDec(
                        AppTranslations.pick(lang, en: 'e.g. 06:30 PM', mr: 'उदा. सायं. ६:३०', hi: 'उदा. शाम 06:30'),
                        suffixIcon: const Icon(Icons.access_time_rounded, size: 16, color: Color(0xFF0284C7)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Detail screen & inline section for generating and WhatsApp-sending the Thanksgiving Letter.
class VisitorThanksgivingActionCard extends StatefulWidget {
  final VisitorModel visitor;
  final String initialLang;
  final TenantModel? tenant;
  final String? activeTier;
  final bool isAmdar;

  const VisitorThanksgivingActionCard({
    super.key,
    required this.visitor,
    required this.initialLang,
    this.tenant,
    this.activeTier,
    this.isAmdar = false,
  });

  @override
  State<VisitorThanksgivingActionCard> createState() => _VisitorThanksgivingActionCardState();
}

class _VisitorThanksgivingActionCardState extends State<VisitorThanksgivingActionCard> {
  late String _selectedLang;
  final Map<String, Future<ThanksgivingLetterContent>> _futureCache = {};

  Future<ThanksgivingLetterContent> _getFuture(String lang) => _futureCache.putIfAbsent(
        lang,
        () => VisitorThanksgivingLetterHelper.buildTranslatedLetter(
          widget.visitor,
          lang,
          tenant: widget.tenant,
          activeTier: widget.activeTier,
          isAmdar: widget.isAmdar,
        ),
      );

  @override
  void initState() {
    super.initState();
    _selectedLang = AppTranslations.supportedLanguages.contains(widget.initialLang)
        ? widget.initialLang
        : 'en';
  }

  @override
  void didUpdateWidget(covariant VisitorThanksgivingActionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visitor.id != widget.visitor.id ||
        oldWidget.visitor.name != widget.visitor.name ||
        oldWidget.visitor.eventTitle != widget.visitor.eventTitle ||
        oldWidget.visitor.area != widget.visitor.area ||
        oldWidget.visitor.invitationType != widget.visitor.invitationType ||
        oldWidget.activeTier != widget.activeTier ||
        oldWidget.isAmdar != widget.isAmdar) {
      _futureCache.clear();
    }
    if (oldWidget.initialLang != widget.initialLang &&
        AppTranslations.supportedLanguages.contains(widget.initialLang)) {
      _selectedLang = widget.initialLang;
    }
  }

  @override
  Widget build(BuildContext context) {
    final fallback = VisitorThanksgivingLetterHelper.buildLetter(
      widget.visitor,
      _selectedLang,
      tenant: widget.tenant,
      activeTier: widget.activeTier,
      isAmdar: widget.isAmdar,
    );

    return FutureBuilder<ThanksgivingLetterContent>(
      key: ValueKey('card_${widget.visitor.id}_$_selectedLang'),
      initialData: fallback,
      future: _getFuture(_selectedLang),
      builder: (context, snap) {
        final letter = snap.data ?? fallback;

        return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFBAE6FD)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0284C7).withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.mark_email_read_rounded, size: 18, color: Color(0xFF0284C7)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppTranslations.pick(
                        _selectedLang,
                        en: 'Thanksgiving & Availability Letter',
                        mr: 'निमंत्रण आभार व उपस्थिती पत्र',
                        hi: 'निमंत्रण धन्यवाद एवं उपस्थिति पत्र',
                      ),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      letter.occasionLabel,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF0284C7),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Language selector chips
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final opt in const [('en', 'English'), ('mr', 'मराठी'), ('hi', 'हिंदी')])
                ChoiceChip(
                  label: Text(opt.$2),
                  selected: _selectedLang == opt.$1,
                  showCheckmark: false,
                  selectedColor: const Color(0xFF0284C7),
                  backgroundColor: const Color(0xFFF8FAFC),
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _selectedLang == opt.$1 ? Colors.white : const Color(0xFF475569),
                  ),
                  side: BorderSide(
                    color: _selectedLang == opt.$1 ? const Color(0xFF0284C7) : const Color(0xFFE2E8F0),
                  ),
                  onSelected: (_) => setState(() => _selectedLang = opt.$1),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // Letter Preview Box
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  letter.subject,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0369A1),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  letter.salutation,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${letter.paragraph1}\n\n${letter.paragraph2}',
                  style: const TextStyle(fontSize: 12, height: 1.45, color: Color(0xFF475569)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Action Buttons: Generate Letter PDF & Send via WhatsApp
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    VisitorThanksgivingLetterHelper.generateAndPreviewPdf(
                      context,
                      widget.visitor,
                      _selectedLang,
                      tenant: widget.tenant,
                      activeTier: widget.activeTier,
                      isAmdar: widget.isAmdar,
                    );
                  },
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 17, color: Color(0xFF0284C7)),
                  label: Text(
                    AppTranslations.pick(
                      _selectedLang,
                      en: 'Generate Letter',
                      mr: 'पत्र तयार करा',
                      hi: 'पत्र जनरेट करें',
                    ),
                    style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF0284C7)),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    side: const BorderSide(color: Color(0xFF0284C7)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    VisitorThanksgivingLetterHelper.sendViaWhatsApp(
                      context,
                      widget.visitor,
                      _selectedLang,
                      tenant: widget.tenant,
                      activeTier: widget.activeTier,
                      isAmdar: widget.isAmdar,
                    );
                  },
                  icon: const Icon(Icons.chat_rounded, size: 17, color: Colors.white),
                  label: Text(
                    AppTranslations.pick(
                      _selectedLang,
                      en: 'Send WhatsApp',
                      mr: 'WhatsApp पाठवा',
                      hi: 'WhatsApp भेजें',
                    ),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
      },
    );
  }
}
