import '../../core/localization/app_translations.dart';

class TenantModel {
  /// Globally synchronized snapshot of the active tenant for PDF generators
  /// and static helpers that do not have direct access to [WidgetRef].
  static TenantModel? activeTenantSnapshot;
  static String activeTierSnapshot = 'nagarsevak';

  final String id;
  final String name;
  final String subdomain;
  final String tier; // 'nagarsevak' | 'amdar' | 'khasdar' | 'minister'
  final String plan; // 'basic' | 'pro' | 'advance'
  final Map<String, dynamic> config;

  const TenantModel({
    required this.id,
    required this.name,
    required this.subdomain,
    this.tier = 'nagarsevak',
    this.plan = 'basic',
    this.config = const {},
  });

  bool get isNagarsevak => tier.toLowerCase() == 'nagarsevak';
  bool get isAmdar => tier.toLowerCase() == 'amdar';
  bool get isKhasdar => tier.toLowerCase() == 'khasdar';
  bool get isMinister => tier.toLowerCase() == 'minister';

  String get displayNameEnglish =>
      (config['nagarsevak_name_english'] as String?)?.trim().isNotEmpty == true
          ? config['nagarsevak_name_english'] as String
          : (name.trim().isNotEmpty ? name : 'Nagar Sevak');

  String get displayNameMarathi =>
      (config['nagarsevak_name_marathi'] as String?)?.trim().isNotEmpty == true
          ? config['nagarsevak_name_marathi'] as String
          : displayNameEnglish;

  String get wardName =>
      (config['ward_name'] as String?)?.trim().isNotEmpty == true
          ? (config['ward_name'] as String).trim()
          : '';

  String get wardNumber =>
      (config['ward_number']?.toString() ?? '').trim();

  String get partyName =>
      (config['party_name'] as String?)?.trim().isNotEmpty == true
          ? (config['party_name'] as String).trim()
          : '';

  String get officeAddress =>
      (config['office_address']?.toString() ?? '').trim();

  String get officeHours =>
      (config['office_hours']?.toString() ?? '').trim();

  String get phoneNumber =>
      (config['phone_number']?.toString() ?? '').trim();

  String get emailAddress =>
      (config['email_address']?.toString() ?? '').trim();

  String get socialMediaLink =>
      (config['social_media_link']?.toString() ?? '').trim();

  String? get profileImageUrl => config['profile_image_url'] as String?;
  String? get partyLogoUrl => config['party_logo_url'] as String?;

  TenantModel copyWith({
    String? id,
    String? name,
    String? subdomain,
    String? tier,
    String? plan,
    Map<String, dynamic>? config,
  }) {
    return TenantModel(
      id: id ?? this.id,
      name: name ?? this.name,
      subdomain: subdomain ?? this.subdomain,
      tier: tier ?? this.tier,
      plan: plan ?? this.plan,
      config: config ?? this.config,
    );
  }

  /// Resolves the representative / office display name based on [lang] and [activeTier].
  String resolvedRepresentativeName(String lang, {String activeTier = 'nagarsevak'}) {
    final t = activeTier.toLowerCase().trim();
    final isNonNagarsevak = t != 'nagarsevak';
    final enCfg = (config['nagarsevak_name_english']?.toString() ?? '').trim();
    final mrCfg = (config['nagarsevak_name_marathi']?.toString() ?? '').trim();
    final rawName = name.trim();

    if (lang == 'mr' && mrCfg.isNotEmpty) {
      if (!(isNonNagarsevak && mrCfg.contains('नगरसेवक'))) {
        return mrCfg;
      }
    }
    if (enCfg.isNotEmpty &&
        !(isNonNagarsevak && enCfg.toLowerCase().contains('nagar sevak'))) {
      return enCfg;
    }
    if (rawName.isNotEmpty &&
        !(isNonNagarsevak && rawName.toLowerCase() == 'nagar sevak')) {
      return rawName;
    }

    switch (t) {
      case 'amdar':
        return AppTranslations.pick(lang, en: 'Hon. Amdar', mr: 'मा. आमदार', hi: 'मान. विधायक');
      case 'khasdar':
        return AppTranslations.pick(lang, en: 'Hon. Khasdar', mr: 'मा. खासदार', hi: 'मान. सांसद');
      case 'minister':
        return AppTranslations.pick(lang, en: 'Hon. Minister', mr: 'मा. मंत्री', hi: 'मान. मंत्री');
      case 'nagarsevak':
      default:
        return AppTranslations.pick(lang, en: 'Hon. Nagarsevak', mr: 'मा. नगरसेवक', hi: 'मान. नगरसेवक');
    }
  }

  /// Resolves compact ward/constituency badge label from Profile Settings.
  String resolvedWardBadge(String lang, {String activeTier = 'nagarsevak'}) {
    final num = wardNumber;
    final wName = wardName;
    if (num.isNotEmpty) {
      final raw = AppTranslations.pick(lang, en: 'Ward $num', mr: 'प्रभाग $num', hi: 'वार्ड $num');
      return AppTranslations.formatDigits(raw, lang);
    }
    if (wName.isNotEmpty) {
      return AppTranslations.formatDigits(AppTranslations.applyTierTerminology(wName, lang), lang);
    }
    switch (activeTier.toLowerCase().trim()) {
      case 'amdar':
        return AppTranslations.pick(lang, en: 'Vidhan Sabha', mr: 'विधानसभा', hi: 'विधानसभा');
      case 'khasdar':
        return AppTranslations.pick(lang, en: 'Lok Sabha', mr: 'लोकसभा', hi: 'लोकसभा');
      case 'minister':
        return AppTranslations.pick(lang, en: 'Ministry', mr: 'मंत्रालय', hi: 'मंत्रालय');
      default:
        return AppTranslations.formatDigits(
          AppTranslations.pick(lang, en: 'Ward 12', mr: 'प्रभाग 12', hi: 'वार्ड 12'),
          lang,
        );
    }
  }

  /// Resolves full ward/constituency line (e.g. `Ward 12 • Shivaji Nagar` or `Shivaji Nagar`).
  String resolvedConstituencyLabel(String lang, {String activeTier = 'nagarsevak'}) {
    final wName = wardName;
    final num = wardNumber;
    if (num.isNotEmpty && wName.isNotEmpty) {
      final prefix = AppTranslations.formatDigits(
        AppTranslations.pick(lang, en: 'Ward $num', mr: 'प्रभाग $num', hi: 'वार्ड $num'),
        lang,
      );
      return '$prefix • ${AppTranslations.applyTierTerminology(wName, lang)}';
    }
    if (wName.isNotEmpty) {
      return AppTranslations.applyTierTerminology(wName, lang);
    }
    if (num.isNotEmpty) {
      return AppTranslations.formatDigits(
        AppTranslations.pick(lang, en: 'Ward $num', mr: 'प्रभाग $num', hi: 'वार्ड $num'),
        lang,
      );
    }
    switch (activeTier.toLowerCase().trim()) {
      case 'amdar':
        return AppTranslations.pick(lang, en: 'Vidhan Sabha Office', mr: 'विधानसभा कार्यालय', hi: 'विधानसभा कार्यालय');
      case 'khasdar':
        return AppTranslations.pick(lang, en: 'Lok Sabha Office', mr: 'लोकसभा कार्यालय', hi: 'लोकसभा कार्यालय');
      case 'minister':
        return AppTranslations.pick(lang, en: 'Ministerial Office', mr: 'मंत्री कार्यालय', hi: 'मंत्री कार्यालय');
      default:
        return AppTranslations.formatDigits(
          AppTranslations.pick(
            lang,
            en: 'Prabhag 12 • Municipal Corp.',
            mr: 'प्रभाग 12 • महानगरपालिका',
            hi: 'वार्ड 12 • नगर निगम',
          ),
          lang,
        );
    }
  }

  factory TenantModel.fromJson(Map<String, dynamic> json) {
    final rawPlan = (json['plan'] as String? ?? 'basic').toLowerCase();
    final normalizedPlan = rawPlan == 'advanced' ? 'advance' : rawPlan;
    return TenantModel(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      subdomain: json['subdomain'] as String? ?? 'default',
      tier: (json['tier'] as String? ?? 'nagarsevak').toLowerCase(),
      plan: normalizedPlan,
      config: json['config'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(json['config'] as Map)
          : const {},
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'subdomain': subdomain,
      'tier': tier,
      'plan': plan,
      'config': config,
    };
  }
}
