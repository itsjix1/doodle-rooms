import 'package:doodle_rooms/features/auth/domain/auth_validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('username', () {
    test('normalizes to trimmed lowercase', () {
      expect(normalizeUsername('  Sara_01 '), 'sara_01');
    });

    test('accepts lowercase letters, digits and underscore, 3 to 20', () {
      for (final name in ['abc', 'sara_01', '___', '123', 'a' * 20]) {
        expect(validateUsername(name), isNull, reason: name);
      }
    });

    test('rejects empty', () {
      expect(validateUsername(''), UsernameError.empty);
    });

    test('rejects too short and too long', () {
      expect(validateUsername('ab'), UsernameError.tooShort);
      expect(validateUsername('a' * 21), UsernameError.tooLong);
    });

    test('rejects characters outside [a-z0-9_]', () {
      for (final name in [
        'Sara',
        'sa ra',
        'sa-ra',
        'sara.x',
        'سارة',
        'é_abc',
      ]) {
        expect(
          validateUsername(name),
          UsernameError.invalidCharacters,
          reason: name,
        );
      }
    });
  });

  group('password', () {
    test('requires at least 8 characters', () {
      expect(validatePassword(''), PasswordError.empty);
      expect(validatePassword('1234567'), PasswordError.tooShort);
      expect(validatePassword('12345678'), isNull);
      expect(validatePassword('a much longer passphrase'), isNull);
    });
  });

  group('display name', () {
    test('requires 1 to 30 characters after trimming', () {
      expect(validateDisplayName('   '), DisplayNameError.empty);
      expect(validateDisplayName(' سارة '), isNull);
      expect(validateDisplayName('a' * 30), isNull);
      expect(validateDisplayName('a' * 31), DisplayNameError.tooLong);
    });

    test('counts code points like the database', () {
      // 30 emoji are 60 UTF-16 units but 30 code points.
      expect(validateDisplayName('😀' * 30), isNull);
      expect(validateDisplayName('😀' * 31), DisplayNameError.tooLong);
    });
  });

  group('email', () {
    test('validates a basic address shape', () {
      expect(validateEmail(''), EmailError.empty);
      expect(validateEmail('sara'), EmailError.invalid);
      expect(validateEmail('sara@example'), EmailError.invalid);
      expect(validateEmail(' sara@example.com '), isNull);
    });
  });

  group('age', () {
    final today = DateTime(2026, 12, 17);

    test('ageOn counts full years', () {
      expect(ageOn(DateTime(2013, 12, 17), today), 13);
      expect(ageOn(DateTime(2013, 12, 18), today), 12);
      expect(ageOn(DateTime(2000, 1, 1), today), 26);
    });

    test('allows users who turn 13 today', () {
      expect(validateBirthDate(DateTime(2013, 12, 17), today), isNull);
    });

    test('blocks users who turn 13 tomorrow', () {
      expect(
        validateBirthDate(DateTime(2013, 12, 18), today),
        BirthDateError.tooYoung,
      );
    });

    test('ignores the time of day', () {
      expect(
        validateBirthDate(
          DateTime(2013, 12, 17, 23, 59),
          DateTime(2026, 12, 17, 0, 1),
        ),
        isNull,
      );
    });

    test('handles a 29 February birthday', () {
      final birth = DateTime(2012, 2, 29);
      expect(
        validateBirthDate(birth, DateTime(2025, 2, 28)),
        BirthDateError.tooYoung,
      );
      expect(validateBirthDate(birth, DateTime(2025, 3, 1)), isNull);
    });

    test('rejects missing and future dates', () {
      expect(validateBirthDate(null, today), BirthDateError.missing);
      expect(
        validateBirthDate(DateTime(2026, 12, 18), today),
        BirthDateError.inFuture,
      );
    });

    test('formats dates for the database', () {
      expect(formatIsoDate(DateTime(2010, 3, 7)), '2010-03-07');
    });
  });

  group('verification code', () {
    test('requires exactly 6 digits', () {
      expect(validateOtp('123456'), isNull);
      expect(validateOtp('12345'), OtpError.invalid);
      expect(validateOtp('1234567'), OtpError.invalid);
      expect(validateOtp('12345a'), OtpError.invalid);
    });

    test('normalizes Arabic-Indic digits', () {
      expect(normalizeDigits('١٢٣٤٥٦'), '123456');
      expect(normalizeDigits('۱۲۳ 4-5x6'), '123456');
    });
  });
}
