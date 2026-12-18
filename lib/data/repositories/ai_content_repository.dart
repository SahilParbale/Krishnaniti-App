import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/delta_sync_cache.dart';
import '../../core/services/realtime_sync_service.dart';
import '../../core/services/supabase_service.dart';
import '../models/ai_content_model.dart';
import '../models/tenant_model.dart';

class AiContentRepository {
  static const String _envGeminiKey =
      String.fromEnvironment('GEMINI_API_KEY', defaultValue: '');

  final SupabaseClient _client = SupabaseService.instance.client;
  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId {
    final direct = _tenantId?.trim() ?? '';
    if (direct.isNotEmpty) return direct;
    try {
      final metaTenant =
          _client.auth.currentUser?.userMetadata?['tenant_id']?.toString().trim();
      if (metaTenant != null && metaTenant.isNotEmpty) return metaTenant;
    } catch (_) {}
    return AppConfig.defaultTenantId;
  }

  String get _cacheKey => 'ai_content_$_resolvedTenantId';

  String _resolvedGeminiKey() {
    if (_envGeminiKey.trim().isNotEmpty) return _envGeminiKey.trim();
    final cfgKey =
        TenantModel.activeTenantSnapshot?.config['gemini_api_key']?.toString().trim() ??
            '';
    return cfgKey;
  }

  @visibleForTesting
  static Map<String, dynamic> buildHistoryInsertPayload({
    required String title,
    required AiContentType type,
    required AiToneType tone,
    required AiLanguageType language,
    required String generatedContent,
    required String tenantId,
  }) {
    return {
      'title': title.trim(),
      'content_type': type.id,
      'tone': tone.id,
      'language': language.id,
      'generated_content': generatedContent,
      'messages': const <dynamic>[],
      'tenant_id': tenantId.trim(),
      'created_at': DateTime.now().toIso8601String(),
    };
  }

  final List<AiPromptTemplate> _templates = const [
    AiPromptTemplate(
      id: 'tmpl-1',
      title: 'Inauguration Speech',
      titleMr: 'उद्घाटन भाषण',
      subtitle: 'समाज मंदिर, रस्ता, उद्यान उद्घाटनपर भाषण',
      prompt: 'नवीन समाज मंदिर व वाचनालय लोकार्पण सोहळा',
      defaultType: AiContentType.speech,
      defaultTone: AiToneType.enthusiastic,
      icon: Icons.record_voice_over_rounded,
    ),
    AiPromptTemplate(
      id: 'tmpl-2',
      title: 'Water Supply Notice',
      titleMr: 'पाणीपुरवठा दुरुस्ती नोटीस',
      subtitle: 'जलवाहिनी दुरुस्ती व टँकर सुविधेची जाहीर सूचना',
      prompt: 'मुख्य जलवाहिनी दुरुस्ती कामामुळे गुरुवारी पाणीपुरवठा बंद राहण्याबाबत',
      defaultType: AiContentType.letterNotice,
      defaultTone: AiToneType.urgent,
      icon: Icons.water_drop_rounded,
    ),
    AiPromptTemplate(
      id: 'tmpl-3',
      title: 'Road Concreting Post',
      titleMr: 'रस्ता काँक्रीटीकरण पोस्ट',
      subtitle: 'सोशल मीडियासाठी कामाचा शुभारंभ व प्रगती पोस्ट',
      prompt: 'अंतर्गत रस्त्यांचे दर्जेदार सिमेंट काँक्रीटीकरण कामाचा शुभारंभ',
      defaultType: AiContentType.socialMediaCaption,
      defaultTone: AiToneType.professional,
      icon: Icons.add_road_rounded,
    ),
    AiPromptTemplate(
      id: 'tmpl-4',
      title: 'Health Camp Appeal',
      titleMr: 'आरोग्य शिबिर जाहीर आवाहन',
      subtitle: 'मोफत आरोग्य व नेत्रतपासणी शिबिर निमंत्रण पत्र',
      prompt: 'ज्येष्ठ नागरिक व महिलांसाठी मोफत महा-आरोग्य शिबिर आयोजन',
      defaultType: AiContentType.letterNotice,
      defaultTone: AiToneType.emotional,
      icon: Icons.medical_services_rounded,
    ),
    AiPromptTemplate(
      id: 'tmpl-5',
      title: 'Budget Allocation Press Note',
      titleMr: 'विकास निधी मंजुरी प्रसिद्धी पत्रक',
      subtitle: 'विकासकामांसाठी निधी मंजुरीची अधिकृत प्रेस नोट',
      prompt: 'क्षेत्रातील विकासकामांसाठी ₹३.०० कोटी निधी मंजूर झाल्याची प्रेस नोट',
      defaultType: AiContentType.pressRelease,
      defaultTone: AiToneType.formal,
      icon: Icons.newspaper_rounded,
    ),
    AiPromptTemplate(
      id: 'tmpl-6',
      title: 'Festival Greetings',
      titleMr: 'सण व उत्सव सदिच्छा संदेश',
      subtitle: 'दिवाळी, गणेशोत्सव, शिवजयंती डिजिटल शुभेच्छा',
      prompt: 'सर्व नागरिकांना गणेशोत्सव आणि अनंत चतुर्दशीच्या मंगलमय शुभेच्छा',
      defaultType: AiContentType.socialMediaCaption,
      defaultTone: AiToneType.enthusiastic,
      icon: Icons.celebration_rounded,
    ),
  ];

  List<AiPromptTemplate> getTemplates() => List.unmodifiable(_templates);

  final Set<String> _localFavorites = {};

  Future<List<AiContentHistoryItem>> getHistory() async {
    try {
      var query = _client.from('ai_history').select('*');
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      } else {
        query = query.eq('tenant_id', _resolvedTenantId);
      }
      final res = await query.order('created_at', ascending: false);
      final rows = (res as List<dynamic>)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      await DeltaSyncCache.clear(_cacheKey);
      await DeltaSyncCache.mergeAndSave(
        _cacheKey,
        const [],
        rows,
        updatedField: 'created_at',
      );

      return _mapHistoryRows(rows);
    } catch (_) {
      final cached = await DeltaSyncCache.load(_cacheKey);
      return _mapHistoryRows(cached.rows);
    }
  }

  List<AiContentHistoryItem> _mapHistoryRows(List<Map<String, dynamic>> rows) {
    return rows.map((row) {
      final itemId = row['id']?.toString() ?? '';
      final model = AiContentHistoryItem.fromJson(row);
      if (_localFavorites.contains(itemId)) {
        return model.copyWith(isFavorite: true);
      }
      return model;
    }).toList();
  }

  Future<AiContentHistoryItem> generateContent({
    required String topic,
    required AiContentType type,
    required AiToneType tone,
    required AiLanguageType language,
  }) async {
    final generatedText = await _generateWithAiOrFallback(
      topic: topic,
      type: type,
      tone: tone,
      language: language,
    );

    final payload = buildHistoryInsertPayload(
      title: topic,
      type: type,
      tone: tone,
      language: language,
      generatedContent: generatedText,
      tenantId: _resolvedTenantId,
    );

    final res = await _client.from('ai_history').insert(payload).select().single();
    await DeltaSyncCache.clear(_cacheKey);
    RealtimeSyncService.instance.notifyLocalMutation(const ['ai_history']);
    return AiContentHistoryItem.fromJson(Map<String, dynamic>.from(res));
  }

  Future<void> deleteHistoryItem(String id) async {
    var query = _client.from('ai_history').delete().eq('id', id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    } else {
      query = query.eq('tenant_id', _resolvedTenantId);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
    RealtimeSyncService.instance.notifyLocalMutation(const ['ai_history']);
  }

  Future<bool> toggleFavorite(String id) async {
    if (_localFavorites.contains(id)) {
      _localFavorites.remove(id);
      return false;
    }
    _localFavorites.add(id);
    return true;
  }

  Future<String> _generateWithAiOrFallback({
    required String topic,
    required AiContentType type,
    required AiToneType tone,
    required AiLanguageType language,
  }) async {
    final apiKey = _resolvedGeminiKey();
    if (apiKey.isNotEmpty) {
      try {
        final aiText = await _callGemini(
          apiKey: apiKey,
          topic: topic,
          type: type,
          tone: tone,
          language: language,
        );
        if (aiText != null && aiText.trim().isNotEmpty) {
          return aiText.trim();
        }
      } catch (_) {
        // Fall through to structured tenant-aware draft matching Web AIService behavior.
      }
    }
    return _generateFallbackText(
      topic: topic,
      type: type,
      tone: tone,
      language: language,
    );
  }

  Future<String?> _callGemini({
    required String apiKey,
    required String topic,
    required AiContentType type,
    required AiToneType tone,
    required AiLanguageType language,
  }) async {
    final tenant = TenantModel.activeTenantSnapshot;
    final tier = TenantModel.activeTierSnapshot;
    final langCode = language == AiLanguageType.marathi
        ? 'mr'
        : (language == AiLanguageType.hindi ? 'hi' : 'en');
    final officeLabel = tenant != null
        ? '${tenant.resolvedRepresentativeName(langCode, activeTier: tier)} (${tenant.resolvedConstituencyLabel(langCode, activeTier: tier)})'
        : 'Public Representative Office';

    final buffer = StringBuffer()
      ..writeln('Act as a professional political content writer for $officeLabel.')
      ..writeln('Write a ${type.id} about: "${topic.trim()}".')
      ..writeln('Tone: ${tone.id}')
      ..writeln('Language: ${language.id}')
      ..writeln('Requirements:')
      ..writeln('- Keep it engaging and relevant to local citizens.')
      ..writeln('- Maintain cultural context of Maharashtra/India.');

    if (type == AiContentType.workReport) {
      buffer
        ..writeln('- Focus on the details of the development work.')
        ..writeln('- Mention the impact on the community.')
        ..writeln('- Keep it concise (under 100 words) for a report description.');
    } else if (type == AiContentType.speech) {
      buffer.writeln('- Include appropriate salutations.');
    } else if (type == AiContentType.socialMediaCaption) {
      buffer.writeln('- Include relevant hashtags.');
    }

    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=$apiKey',
    );
    final response = await http
        .post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'contents': [
              {
                'parts': [
                  {'text': buffer.toString()},
                ],
              },
            ],
          }),
        )
        .timeout(const Duration(seconds: 25));

    if (response.statusCode != 200) return null;
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final candidates = data['candidates'] as List<dynamic>?;
    if (candidates == null || candidates.isEmpty) return null;
    final content = candidates.first['content'] as Map<String, dynamic>?;
    final parts = content?['parts'] as List<dynamic>?;
    if (parts == null || parts.isEmpty) return null;
    return parts.first['text']?.toString();
  }

  String _generateFallbackText({
    required String topic,
    required AiContentType type,
    required AiToneType tone,
    required AiLanguageType language,
  }) {
    final cleanTopic = topic.trim();
    final tenant = TenantModel.activeTenantSnapshot;
    final tier = TenantModel.activeTierSnapshot;
    final langCode = language == AiLanguageType.marathi
        ? 'mr'
        : (language == AiLanguageType.hindi ? 'hi' : 'en');
    final repName = tenant?.resolvedRepresentativeName(langCode, activeTier: tier) ??
        (langCode == 'mr'
            ? 'जनसंपर्क कार्यालय'
            : (langCode == 'hi' ? 'जनसंपर्क कार्यालय' : 'Public Liaison Office'));
    final areaLabel =
        tenant?.resolvedConstituencyLabel(langCode, activeTier: tier) ??
            (langCode == 'mr'
                ? 'आपला मतदारसंघ / प्रभाग'
                : (langCode == 'hi' ? 'हमारा क्षेत्र / वार्ड' : 'Our Constituency / Ward'));
    final areaTag = areaLabel.replaceAll(RegExp(r'[^a-zA-Z0-9\u0900-\u097F]'), '');

    if (language == AiLanguageType.marathi) {
      switch (type) {
        case AiContentType.speech:
          return 'सन्माननीय व्यासपीठ, वडीलधारे ज्येष्ठ नागरिक आणि माझ्या प्रिय बंधू-भगिनींनो,\n\n'
              'आजचा दिवस $areaLabel साठी अतिशय महत्त्वाचा आहे - \'$cleanTopic\'.\n\n'
              'आपल्या परिसराचा सर्वांगीण विकास आणि प्रत्येक घटकाचे कल्याण हेच आमचे प्रथम कर्तव्य आहे. \'$cleanTopic\' च्या माध्यमातून आपण नागरिकांच्या जीवनमानात सकारात्मक बदल घडवून आणण्यासाठी कटिबद्ध आहोत. हे काम विहित मुदतीत आणि उत्कृष्ट दर्जाचे व्हावे यासाठी आम्ही वैयक्तिक लक्ष ठेवून आहोत.\n\n'
              'आपण दाखवलेला विश्वास आणि दिलेले सहकार्य हीच आमची ऊर्जा आहे. एकत्र येऊन आपण आपला परिसर अधिक सुंदर आणि समृद्ध करूया.\n\n'
              'जय हिंद! जय महाराष्ट्र!\n'
              '- $repName, $areaLabel';

        case AiContentType.socialMediaCaption:
          return '**विकास वार्ता ($areaLabel) : $cleanTopic**\n\n'
              '$areaLabel मधील नागरिकांच्या सुविधेसाठी आणि समस्यांच्या कायमस्वरूपी निराकरणासाठी \'$cleanTopic\' संदर्भात तातडीने कार्यवाही सुरू करण्यात आली आहे. विकासाचे हे पर्व अखंडपणे सुरू राहील.\n\n'
              'आपल्या सूचना आणि सहकार्य सदैव मोलाचे आहे!\n\n'
              '#$areaTag #विकासपर्व #नागरीविकास #CitizenFirst #जनसेवा';

        case AiContentType.pressRelease:
          return '**प्रेस नोट : \'$cleanTopic\' बाबत महत्त्वाची घोषणा**\n\n'
              '$areaLabel (विशेष प्रतिनिधी):\n'
              'जनहिताच्या दृष्टिकोनातून \'$cleanTopic\' या महत्त्वपूर्ण कामाला गती देण्यात आली असल्याची माहिती $repName कार्यालयामार्फत देण्यात आली.\n\n'
              'या कामामुळे परिसरातील हजारो नागरिकांना थेट लाभ होणार असून प्रशासकीय पातळीवर सर्व परवानग्या युद्धपातळीवर पूर्ण करून घेण्यात आल्या आहेत. कामाची गुणवत्ता आणि सुरक्षितता याबाबत कोणतीही तडजोड केली जाणार नाही, अशी ग्वाही यावेळी देण्यात आली.';

        case AiContentType.letterNotice:
          return '**नागरिकांसाठी जाहीर सूचना**\n\n'
              'विषय: \'$cleanTopic\' बाबत.\n\n'
              '$areaLabel मधील सर्व सन्माननीय नागरिकांना कळविण्यात येते की, विकास नियोजनांतर्गत \'$cleanTopic\' चे काम हाती घेण्यात आले आहे. या कालावधीत नागरिकांना होणाऱ्या तात्पुरत्या असुविधेबद्दल दिलगीर आहोत.\n\n'
              'कोणत्याही आपत्कालीन मदतीसाठी किंवा तक्रारीसाठी आमच्या जनसंपर्क कार्यालयाशी संपर्क साधावा.\n\n'
              'आपला नम्र,\n'
              '$repName, $areaLabel';

        case AiContentType.email:
          return 'विषय: \'$cleanTopic\' संदर्भातील अद्ययावत माहिती.\n\n'
              'सस्नेह नमस्कार,\n\n'
              'आपल्या विनंती आणि अर्जानुसार, आम्ही \'$cleanTopic\' या विषयावर तातडीने लक्ष केंद्रित केले आहे. संबंधित अधिकारी व अभियंत्यांशी चर्चा करून यावर आवश्यक कार्यवाही सुरू करण्यात आली आहे.\n\n'
              'याबाबतची पुढील प्रगती लवकरच आपणास कळविण्यात येईल. काही अडचण असल्यास आपण कार्यालयात थेट संपर्क करू शकता.\n\n'
              'धन्यवाद.\n\n'
              'आपला नम्र,\n'
              '$repName, $areaLabel';

        case AiContentType.workReport:
          return '**विकास काम पूर्तता अहवाल (Work Report)**\n\n'
              'काम तपशील: \'$cleanTopic\'\n'
              'कार्यक्षेत्र: $areaLabel\n'
              'कामाची स्थिती: नियोजनानुसार यशस्वी अंमलबजावणी\n\n'
              'या विकासकामांतर्गत आम्ही \'$cleanTopic\' चे उद्दिष्ट साध्य केले आहे. कामाचा दर्जा व पारदर्शकता राखण्यासाठी नियमित क्षेत्रीय पाहणी करण्यात आली. यामुळे स्थानिक रहिवाशांची दीर्घकालीन अडचण दूर झाली असून लोकहिताचे हे एक ठोस पाऊल सिद्ध झाले आहे.';
      }
    } else if (language == AiLanguageType.hindi) {
      switch (type) {
        case AiContentType.speech:
          return 'आदरणीय मंच, सभी सम्मानित नागरिक और मेरे प्रिय भाइयों और बहनों,\n\n'
              'आज हम सभी $areaLabel के लिए एक अत्यंत महत्वपूर्ण अवसर पर एकत्रित हुए हैं - \'$cleanTopic\'.\n\n'
              'हमारे क्षेत्र का समग्र विकास और हर नागरिक का कल्याण ही मेरा सर्वोच्च कर्तव्य है। \'$cleanTopic\' के माध्यम से हम सकारात्मक बदलाव ला रहे हैं। गुणवत्ता और समयबद्धता के साथ यह कार्य संपन्न होगा।\n\n'
              'आपके अटूट विश्वास और सहयोग के लिए मैं दिल से आभारी हूँ।\n\n'
              'जय हिन्द! जय भारत!\n'
              '- $repName, $areaLabel';

        case AiContentType.socialMediaCaption:
          return '**विकास अपडेट ($areaLabel): $cleanTopic**\n\n'
              'आज हमारे क्षेत्र में \'$cleanTopic\' के संबंध में एक महत्वपूर्ण कार्य शुरू किया गया है। नागरिकों की सुविधा और सुरक्षा के लिए हम निरंतर प्रयासरत हैं।\n\n'
              'आपके सुझाव और सहयोग का सदैव स्वागत है!\n\n'
              '#$areaTag #विकास #जनसेवा #Community #Progress';

        case AiContentType.pressRelease:
          return '**प्रेस विज्ञप्ति : \'$cleanTopic\' के संबंध में महत्वपूर्ण घोषणा**\n\n'
              '$areaLabel:\n'
              'जनहित को ध्यान में रखते हुए $repName कार्यालय द्वारा \'$cleanTopic\' कार्य को प्राथमिकता से प्रारंभ किया गया है। संबंधित विभागों के समन्वय से यह कार्य समयबद्ध व उच्च गुणवत्ता के साथ पूर्ण किया जाएगा।';

        case AiContentType.email:
          return 'विषय: \'$cleanTopic\' के संबंध में अद्यतन जानकारी।\n\n'
              'सस्नेह नमस्कार,\n\n'
              'आपके आवेदन के संदर्भ में \'$cleanTopic\' विषय पर संबंधित अधिकारियों के साथ आवश्यक कार्रवाई प्रारंभ कर दी गई है। प्रगति की सूचना शीघ्र साझा की जाएगी।\n\n'
              'भवदीय,\n'
              '$repName, $areaLabel';

        case AiContentType.workReport:
          return '**विकास कार्य पूर्णता रिपोर्ट (Work Report)**\n\n'
              'कार्य विवरण: \'$cleanTopic\'\n'
              'क्षेत्र: $areaLabel\n'
              'स्थिति: सफलतापूर्वक निष्पादित\n\n'
              'इस पहल के अंतर्गत \'$cleanTopic\' का कार्य गुणवत्ता मानकों के अनुरूप पूर्ण किया गया है, जिससे स्थानीय नागरिकों को सीधा लाभ प्राप्त हुआ है।';

        case AiContentType.letterNotice:
          return 'विषय: \'$cleanTopic\' के संबंध में सार्वजनिक सूचना।\n\n'
              '$areaLabel के सभी सम्मानित नागरिकों को सूचित किया जाता है कि \'$cleanTopic\' का कार्य प्रगति पर है। किसी भी असुविधा के लिए हमें खेद है, सहयोग की अपेक्षा है।\n\n'
              'भवदीय,\n'
              '$repName, $areaLabel';
      }
    } else {
      switch (type) {
        case AiContentType.speech:
          return 'Respected dignitaries on the dais, esteemed elders, and my dear citizens,\n\n'
              'It gives me immense pride and joy to address you today in $areaLabel on this significant milestone: \'$cleanTopic\'.\n\n'
              'Public service is a sacred pledge. Through \'$cleanTopic\', we are taking a definitive leap toward building a modern, inclusive, and thriving community. I assure every resident that this work will be delivered with uncompromised quality and utmost transparency.\n\n'
              'Thank you for your relentless trust, guidance, and cooperation.\n\n'
              '- $repName, $areaLabel';

        case AiContentType.socialMediaCaption:
          return '**Development Update ($areaLabel): $cleanTopic**\n\n'
              'We are pleased to announce that work regarding \'$cleanTopic\' is now actively underway. Delivering reliable civic infrastructure and responsive public service remains our top priority.\n\n'
              '#$areaTag #CommunityDevelopment #PublicService #CitizenFirst';

        case AiContentType.pressRelease:
          return '**PRESS RELEASE**\n\n'
              'Date: ${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}\n\n'
              '**Major Initiative: \'$cleanTopic\' Announced by $repName**\n\n'
              'To accelerate public infrastructure in $areaLabel, implementation of \'$cleanTopic\' has been prioritized to ensure completion within the stipulated timeline and strict quality standards.\n\n'
              'Issued by:\n'
              '$repName, $areaLabel';

        case AiContentType.letterNotice:
          return '**PUBLIC NOTICE**\n\n'
              'Subject: Regarding \'$cleanTopic\'.\n\n'
              'This is to officially inform all residents of $areaLabel that public work regarding \'$cleanTopic\' has commenced. We sincerely regret any temporary inconvenience caused during execution.\n\n'
              'Sincerely,\n'
              '$repName, $areaLabel';

        case AiContentType.email:
          return 'Subject: Status Update on \'$cleanTopic\'\n\n'
              'Dear Citizen,\n\n'
              'With reference to your representation regarding \'$cleanTopic\', we have taken up the matter on priority with the concerned authorities.\n\n'
              'Warm regards,\n\n'
              '$repName, $areaLabel';

        case AiContentType.workReport:
          return '**DEVELOPMENT WORK COMPLETION REPORT**\n\n'
              'Project Title: \'$cleanTopic\'\n'
              'Jurisdiction: $areaLabel\n'
              'Status: Successfully Executed\n\n'
              'Under this initiative, we have accomplished all scheduled milestones for \'$cleanTopic\'. Field inspections confirm high execution standards and direct benefit to local residents.';
      }
    }
  }
}

final aiContentRepoProvider = Provider<AiContentRepository>((ref) {
  return AiContentRepository();
});
