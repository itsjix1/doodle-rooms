/// Pure validation rules for the auth forms.
///
/// They mirror the database constraints in
/// `supabase/migrations/*_create_profiles.sql`, so a value that passes here
/// is accepted by the server (except for uniqueness and server-side timing).
library;

/// Minimum age to create an account.
const int kMinimumAge = 13;

const int kUsernameMinLength = 3;
const int kUsernameMaxLength = 20;
const int kDisplayNameMaxLength = 30;
const int kPasswordMinLength = 8;
const int kOtpLength = 6;

/// How long a username stays before it can be changed again.
const Duration kUsernameCooldown = Duration(days: 30);

final RegExp _usernamePattern = RegExp(r'^[a-z0-9_]+$');
final RegExp _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
final RegExp _otpPattern = RegExp('^[0-9]{$kOtpLength}\$');

enum UsernameError { empty, tooShort, tooLong, invalidCharacters }

enum DisplayNameError { empty, tooLong }

enum EmailError { empty, invalid }

enum PasswordError { empty, tooShort }

enum BirthDateError { missing, inFuture, tooYoung }

enum OtpError { invalid }

/// Usernames are stored lowercase without surrounding spaces.
String normalizeUsername(String input) => input.trim().toLowerCase();

String normalizeEmail(String input) => input.trim().toLowerCase();

String normalizeDisplayName(String input) => input.trim();

/// Validates an already-normalized username (see [normalizeUsername]).
UsernameError? validateUsername(String username) {
  if (username.isEmpty) return UsernameError.empty;
  if (!_usernamePattern.hasMatch(username)) {
    return UsernameError.invalidCharacters;
  }
  if (username.length < kUsernameMinLength) return UsernameError.tooShort;
  if (username.length > kUsernameMaxLength) return UsernameError.tooLong;
  return null;
}

DisplayNameError? validateDisplayName(String input) {
  final name = normalizeDisplayName(input);
  if (name.isEmpty) return DisplayNameError.empty;
  // Count Unicode code points, like Postgres char_length().
  if (name.runes.length > kDisplayNameMaxLength) {
    return DisplayNameError.tooLong;
  }
  return null;
}

EmailError? validateEmail(String input) {
  final email = input.trim();
  if (email.isEmpty) return EmailError.empty;
  if (!_emailPattern.hasMatch(email)) return EmailError.invalid;
  return null;
}

PasswordError? validatePassword(String password) {
  if (password.isEmpty) return PasswordError.empty;
  if (password.length < kPasswordMinLength) return PasswordError.tooShort;
  return null;
}

OtpError? validateOtp(String code) =>
    _otpPattern.hasMatch(code) ? null : OtpError.invalid;

/// Full years between [birthDate] and [today] (calendar dates only).
int ageOn(DateTime birthDate, DateTime today) {
  var age = today.year - birthDate.year;
  final hadBirthdayThisYear =
      today.month > birthDate.month ||
      (today.month == birthDate.month && today.day >= birthDate.day);
  if (!hadBirthdayThisYear) age--;
  return age;
}

BirthDateError? validateBirthDate(DateTime? birthDate, DateTime today) {
  if (birthDate == null) return BirthDateError.missing;
  final date = DateTime(birthDate.year, birthDate.month, birthDate.day);
  final day = DateTime(today.year, today.month, today.day);
  if (date.isAfter(day)) return BirthDateError.inFuture;
  if (ageOn(date, day) < kMinimumAge) return BirthDateError.tooYoung;
  return null;
}

/// Formats a date as `yyyy-MM-dd` for the database.
String formatIsoDate(DateTime date) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${date.year.toString().padLeft(4, '0')}-${two(date.month)}-'
      '${two(date.day)}';
}

/// Converts Arabic-Indic and Eastern Arabic-Indic digits to ASCII digits
/// and drops everything that is not a digit.
String normalizeDigits(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    if (rune >= 0x30 && rune <= 0x39) {
      buffer.writeCharCode(rune);
    } else if (rune >= 0x0660 && rune <= 0x0669) {
      buffer.writeCharCode(0x30 + rune - 0x0660);
    } else if (rune >= 0x06F0 && rune <= 0x06F9) {
      buffer.writeCharCode(0x30 + rune - 0x06F0);
    }
  }
  return buffer.toString();
}
