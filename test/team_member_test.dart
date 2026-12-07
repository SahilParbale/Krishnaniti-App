import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/data/models/team_model.dart';
import 'package:nagarsevak_mobile/data/repositories/team_repository.dart';

void main() {
  group('TeamMemberModel mobile normalization', () {
    test('strips +91 prefix and formats displayMobile consistently', () {
      final member = TeamMemberModel(
        id: 'u1',
        name: 'Test Staff',
        mobile: '+919876543210',
        role: 'Office Admin',
        category: 'Office',
      );
      expect(member.localMobileDigits, '9876543210');
      expect(member.displayMobile, '+91 9876543210');
    });

    test('normalizes Devanagari digits and plain 10-digit numbers', () {
      final member = TeamMemberModel(
        id: 'u2',
        name: 'Staff Two',
        mobile: '९८७६५४३२१०',
        role: 'Staff',
        category: 'Party',
      );
      expect(member.localMobileDigits, '9876543210');
      expect(member.displayMobile, '+91 9876543210');
    });
  });

  group('TeamRepository.formatCreateStaffError', () {
    test('maps duplicate email error to web-matching message', () {
      final msg = TeamRepository.formatCreateStaffError(
        Exception('A user with this email address has already been registered'),
      );
      expect(
        msg,
        'A user with this email address is already registered. Please use a different email address.',
      );
    });

    test('maps database user creation error to web-matching message', () {
      final msg = TeamRepository.formatCreateStaffError(
        Exception('Database error creating new user'),
      );
      expect(
        msg,
        'Failed to create user. Make sure the password is at least 6 characters and the email is unique.',
      );
    });
  });
}

