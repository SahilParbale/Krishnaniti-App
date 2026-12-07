import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/delta_sync_cache.dart';
import '../models/sms_campaign_model.dart';
import '../models/voter_model.dart';
import 'voters_repository.dart';

final smsRepoProvider = Provider<SmsRepository>((ref) {
  final votersRepo = ref.read(votersRepoProvider);
  return SmsRepository(votersRepo: votersRepo);
});

class SmsRepository {
  final VotersRepository votersRepo;
  final SupabaseClient _client = SupabaseService.instance.client;
  String? get _tenantId => SupabaseService.instance.activeTenantId;

  SmsRepository({required this.votersRepo});

  final List<SmsTemplateModel> _templates = [
    const SmsTemplateModel(
      id: 'tmpl-101',
      title: 'पाणीपुरवठा देखभाल व दुरुस्ती सूचना',
      category: 'नागरी सुविधा',
      dltTeId: 'DLT-PMC-100241',
      text: 'नमस्कार, प्रभाग १२ मध्ये जलवाहिनी दुरुस्तीच्या कामामुळे उद्या सकाळी पाणीपुरवठा बंद राहील. नागरिकांनी पाणी साठवून सहकार्य करावे. - आपला नगरसेवक जनसंपर्क कार्यालय, प्रभाग १२.',
    ),
    const SmsTemplateModel(
      id: 'tmpl-102',
      title: 'मोफत आरोग्य व नेत्रतपासणी शिबिर',
      category: 'आरोग्य सेवा',
      dltTeId: 'DLT-PMC-100242',
      text: 'सस्नेह निमंत्रण! प्रभाग १२ मधील सर्व नागरिकांसाठी मोफत आरोग्य, ईसीजी, मधुमेह व नेत्रतपासणी शिबिर या रविवारी सकाळी ९ ते २ कम्युनिटी हॉल येथे आयोजित केले आहे. लाभ घ्यावा. - नगरसेवक कार्यालय.',
    ),
    const SmsTemplateModel(
      id: 'tmpl-103',
      title: 'शासकीय लाडकी बहीण योजना अर्ज मदत केंद्र',
      category: 'शासकीय योजना',
      dltTeId: 'DLT-PMC-100243',
      text: 'महिला भगिनींसाठी महत्त्वाची बातमी! मुख्यमंत्री माझी लाडकी बहीण योजनेचे फॉर्म भरण्यासाठी आपल्या प्रभागात मोफत विशेष मदत केंद्र सुरू आहे. त्वरित कागदपत्रांसह भेट द्यावी. - प्रभाग १२ जनसंपर्क.',
    ),
    const SmsTemplateModel(
      id: 'tmpl-104',
      title: 'सण व उत्सव हार्दिक शुभेच्छा संदेश',
      category: 'सण व उत्सव',
      dltTeId: 'DLT-PMC-100244',
      text: 'सर्व नागरिकांना गणेशोत्सव व आगामी सणांच्या हार्दिक हार्दिक शुभेच्छा! हे पर्व आपल्या जीवनात सुख, समृद्धी व उत्तम आरोग्य घेऊन येवो हीच सदिच्छा. - आपला नम्र, नगरसेवक प्रभाग १२.',
    ),
    const SmsTemplateModel(
      id: 'tmpl-105',
      title: 'नवीन सिमेंट काँक्रीट रस्ता लोकार्पण',
      category: 'विकासकामे',
      dltTeId: 'DLT-PMC-100245',
      text: 'प्रभाग १२ विकासपर्व! शनिवार पेठ मुख्य बाजारपेठ ते मारुती मंदिर रस्त्याचे सिमेंट काँक्रीटीकरण व नवीन एलईडी पथदिवे काम पूर्ण झाले आहे. लोकार्पण समारंभास उपस्थित राहावे. - नगरसेवक प्रभाग १२.',
    ),
    const SmsTemplateModel(
      id: 'tmpl-106',
      title: 'मुसळधार पाऊस व सतर्कता इशारा',
      category: 'आपत्कालीन',
      dltTeId: 'DLT-PMC-100246',
      text: 'आपत्कालीन सूचना: हवामान विभागाने पुढील २४ तासांत मुसळधार पावसाचा इशारा दिला आहे. नदीकाठच्या नागरिकांनी सतर्क राहावे. मदतीसाठी प्रभाग हेल्पलाइन वर संपर्क करा. - नगरसेवक कार्यालय.',
    ),
  ];

  Future<List<VoterModel>> getVotersWithMobile({
    String? name,
    String? address,
    String? houseNo,
    String? ageRange,
    String? gender,
    String? caste,
    String? booth,
  }) async {
    try {
      var query = _client
          .from('voters')
          .select('*')
          .not('mobile', 'is', null)
          .neq('mobile', '');

      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }

      if (name != null && name.trim().isNotEmpty) {
        final q = name.trim();
        query = query.or('name_english.ilike.%$q%,name_marathi.ilike.%$q%');
      }
      if (address != null && address.trim().isNotEmpty) {
        final q = address.trim();
        query = query.or('address_english.ilike.%$q%,address_marathi.ilike.%$q%');
      }
      if (houseNo != null && houseNo.trim().isNotEmpty) {
        query = query.ilike('house_no', '%${houseNo.trim()}%');
      }
      if (gender != null && gender.isNotEmpty && gender != 'All') {
        query = query.eq('gender', gender);
      }
      if (caste != null && caste.trim().isNotEmpty) {
        query = query.ilike('caste', '%${caste.trim()}%');
      }
      if (booth != null && booth.isNotEmpty && booth != 'All') {
        query = query.or('part_no.eq.$booth,part_no.ilike.%$booth%');
      }

      if (ageRange != null && ageRange.isNotEmpty && ageRange != 'All') {
        if (ageRange == '18-25') {
          query = query.gte('age', 18).lte('age', 25);
        } else if (ageRange == '26-40') {
          query = query.gte('age', 26).lte('age', 40);
        } else if (ageRange == '41-60') {
          query = query.gte('age', 41).lte('age', 60);
        } else if (ageRange == '60+') {
          query = query.gt('age', 60);
        }
      }

      final cacheKey = 'sms_${_tenantId ?? 'default'}';
      final response = await DeltaSyncCache.sync(
        cacheKey,
        (lastSyncedAt) async {
          var q = query;
          if (lastSyncedAt != null) {
            q = q.gt('created_at', lastSyncedAt);
          }
          final res = await q.order('serial_no').limit(200);
          return (res as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        },
        updatedField: 'created_at',
      );
      return (response as List<dynamic>)
          .map((item) => VoterModel.fromJson(item as Map<String, dynamic>))
          .where((v) => v.mobile != null && v.mobile!.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<SmsCampaignModel>> getCampaigns() async {
    final campaigns = <SmsCampaignModel>[];
    try {
      var query = _client.from('sms_campaigns').select('*');
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.order('created_at', ascending: false).limit(100);
      for (final item in (response as List<dynamic>)) {
        final map = Map<String, dynamic>.from(item as Map);
        map['stats'] ??= {
          'SENT': map['sent_count'] ?? 0,
          'DELIVERED': map['sent_count'] ?? 0,
          'FAILED': map['failed_count'] ?? 0,
        };
        campaigns.add(SmsCampaignModel.fromJson(map));
      }
    } catch (_) {}

    try {
      var logQuery = _client.from('message_logs').select('*').eq('channel', 'sms');
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        logQuery = logQuery.eq('tenant_id', _tenantId!);
      }
      final logRes = await logQuery.order('sent_at', ascending: false).limit(100);
      for (final item in (logRes as List<dynamic>)) {
        final map = Map<String, dynamic>.from(item as Map);
        campaigns.add(SmsCampaignModel(
          id: map['id']?.toString() ?? '',
          name: 'SMS Log',
          message: map['message']?.toString() ?? '',
          status: 'COMPLETED',
          totalRecipients: (map['recipients'] as num?)?.toInt() ?? 0,
          createdAt: DateTime.tryParse(map['sent_at']?.toString() ?? '') ?? DateTime.now(),
          stats: SmsCampaignStats(
            sent: (map['sent_count'] as num?)?.toInt() ?? 0,
            delivered: (map['sent_count'] as num?)?.toInt() ?? 0,
            failed: (map['failed_count'] as num?)?.toInt() ?? 0,
          ),
        ));
      }
    } catch (_) {}

    campaigns.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return campaigns;
  }

  Future<SmsCampaignModel> sendSmsCampaign({
    required String campaignName,
    required String message,
    required List<VoterModel> recipients,
    String? dltTemplateId,
    String? targetCriteria,
  }) async {
    final validRecipients = recipients.where((v) => v.mobile != null && v.mobile!.isNotEmpty).toList();
    final count = validRecipients.length;
    final cleanName = campaignName.isNotEmpty
        ? campaignName
        : 'SMS Campaign ${DateTime.now().hour}:${DateTime.now().minute.toString().padLeft(2, '0')}';

    final userId = _client.auth.currentUser?.id;
    String? connectionId;
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      try {
        final conn = await _client
            .from('sms_connections')
            .select('id')
            .eq('tenant_id', _tenantId!)
            .limit(1)
            .maybeSingle();
        connectionId = conn?['id']?.toString();
      } catch (_) {}
    }

    if (connectionId != null && userId != null && userId.isNotEmpty) {
      final newCampaign = SmsCampaignModel(
        id: '',
        name: cleanName,
        message: message,
        status: 'COMPLETED',
        totalRecipients: count,
        createdAt: DateTime.now(),
        createdBy: userId,
        stats: SmsCampaignStats(sent: count, delivered: count, failed: 0),
      );
      final payload = newCampaign.toJson(
        tenantId: _tenantId,
        connectionId: connectionId,
        idempotencyKey: 'sms_${DateTime.now().millisecondsSinceEpoch}_$count',
        createdByUserId: userId,
      );
      final res = await _client.from('sms_campaigns').insert(payload).select().single();
      return SmsCampaignModel.fromJson(res);
    }

    final logRes = await _client.from('message_logs').insert({
      if (_tenantId != null && _tenantId!.isNotEmpty) 'tenant_id': _tenantId,
      'sent_at': DateTime.now().toIso8601String(),
      'channel': 'sms',
      'message': '[$cleanName] $message',
      'recipients': count,
      'sent_count': count,
      'failed_count': 0,
      if (userId != null) 'created_by': userId,
    }).select().single();

    return SmsCampaignModel(
      id: logRes['id']?.toString() ?? '',
      name: cleanName,
      message: message,
      status: 'COMPLETED',
      totalRecipients: count,
      createdAt: DateTime.tryParse(logRes['sent_at']?.toString() ?? '') ?? DateTime.now(),
      stats: SmsCampaignStats(sent: count, delivered: count, failed: 0),
    );
  }

  List<SmsTemplateModel> getSmsTemplates() {
    return List.unmodifiable(_templates);
  }

  Future<Map<String, int>> getStatsSummary() async {
    final campaigns = await getCampaigns();
    int totalRecipients = 0;
    int totalDelivered = 0;
    int totalFailed = 0;

    for (final c in campaigns) {
      totalRecipients += c.totalRecipients;
      totalDelivered += c.stats.delivered;
      totalFailed += c.stats.failed;
    }

    return {
      'campaigns': campaigns.length,
      'recipients': totalRecipients,
      'delivered': totalDelivered,
      'failed': totalFailed,
    };
  }
}
