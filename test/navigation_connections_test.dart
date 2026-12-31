import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/presentation/desktop/shell/desktop_scaffold.dart';
import 'package:nagarsevak_mobile/presentation/navigation/main_scaffold.dart';
import 'package:nagarsevak_mobile/presentation/providers/custom_navigation_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/navigation_provider.dart';

void main() {
  test('All AppDrawer and Dashboard titles resolve to valid connected screenKeys', () {
    const titleToExpectedKey = <String, String>{
      'Dashboard': 'dashboard',
      'Requests & Complaints': 'complaints',
      'Letters': 'letters',
      'Diary': 'diary',
      'Visitor Log': 'visitors',
      'Govt Schemes': 'schemes',
      'Ward Problems': 'ward_problems',
      'Ward Map': 'ward_map',
      'Work History': 'work_history',
      'Possible Improvements': 'improvements',
      'Ward Wise Provision': 'provisions',
      'GB Register': 'gb_register',
      'Ward Budget': 'ward_budget',
      'Government office': 'gov_office',
      'Newspaper Clipping': 'newspaper',
      'Media Tracking': 'media_tracking',
      'AI Content Studio': 'ai_content',
      'PSD & Banner Editor': 'psd_editor',
      'Events & Invites': 'events',
      'Gallery & Media': 'gallery',
      'Result Analysis': 'result_analysis',
      'Sadasya (Members)': 'sadasya',
      'Sample Surveys': 'surveys',
      'Voter Search': 'voters',
      'My Team': 'team',
      'Opposition Information': 'opposition',
      'NGO & Mandals Info': 'ngo_mandals',
      'Housing Societies': 'housing_societies',
      'Duplicate Voters': 'duplicate_voters',
      'Voter Forms': 'voter_forms',
      'Karyakarta Work Management': 'karyakarta_work',
      'Send SMS': 'sms',
      'WhatsApp Message': 'whatsapp_message',
      'WhatsApp Call': 'whatsapp_call',
      'Voice Call': 'voice_call',
      'AI Voice Call': 'ai_voice_call',
      'Conference Room': 'conference_room',
      'Analysis Strategy': 'analysis_strategy',
      'Profile Settings': 'profile_settings',
      'Bar Customization': 'bar_customization',
    };

    expect(MainScaffold.registeredScreenKeys.toSet().length, 40);
    expect(
      setEquals(
        MainScaffold.registeredScreenKeys.toSet(),
        DesktopScaffold.registeredScreenKeys.toSet(),
      ),
      isTrue,
      reason: 'DesktopScaffold and MainScaffold must expose the exact same 40 screen keys',
    );
    expect(
      MainScaffold.registeredScreenKeys.contains('social_analytics'),
      isFalse,
      reason: 'Social Analytics is hidden globally across all IDs',
    );
    for (final entry in titleToExpectedKey.entries) {
      final resolved = resolveScreenKey(entry.key);
      expect(
        resolved,
        entry.value,
        reason: '"${entry.key}" should resolve to "${entry.value}"',
      );
      expect(
        MainScaffold.registeredScreenKeys.contains(resolved),
        isTrue,
        reason: 'MainScaffold.registeredScreenKeys missing "$resolved"',
      );
    }

    for (final module in kAllAvailableModules) {
      expect(
        MainScaffold.registeredScreenKeys.contains(module.key),
        isTrue,
        reason: 'kAllAvailableModules "${module.key}" missing from MainScaffold.registeredScreenKeys',
      );
    }
  });
}
