/// Board codes: 6 characters from an alphabet without look-alikes (no 0, O,
/// 1, I or L). Same rules as the database (see the boards migration).
library;

const int kBoardCodeLength = 6;
const String kBoardCodeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

final RegExp _dashedCode = RegExp(
  '(?<![A-Z0-9])([$kBoardCodeAlphabet]{3})-([$kBoardCodeAlphabet]{3})'
  '(?![A-Z0-9])',
);
final RegExp _notAlphanumeric = RegExp('[^A-Z0-9]');

/// Turns what the user typed or pasted into a code: uppercase, Arabic-Indic
/// digits converted, spaces, dashes and anything else that is not a letter
/// or digit dropped, at most [kBoardCodeLength] characters.
///
/// A pasted share message ("… Code: ABC-234") yields its code: the last
/// code written in the `ABC-234` form wins, since the code ends the message.
String normalizeBoardCode(String input) {
  final upper = _westernDigits(input).toUpperCase();
  final dashed = _dashedCode.allMatches(upper);
  if (dashed.isNotEmpty) {
    final match = dashed.last;
    return '${match.group(1)}${match.group(2)}';
  }
  final cleaned = upper.replaceAll(_notAlphanumeric, '');
  return cleaned.length > kBoardCodeLength
      ? cleaned.substring(0, kBoardCodeLength)
      : cleaned;
}

/// Whether [code] (already normalized) is a full code that could exist.
bool isCompleteBoardCode(String code) =>
    code.length == kBoardCodeLength &&
    code.split('').every(kBoardCodeAlphabet.contains);

/// `ABC234` as `ABC-234`, easier to read aloud and copy by hand.
String formatBoardCode(String code) => code.length == kBoardCodeLength
    ? '${code.substring(0, 3)}-${code.substring(3)}'
    : code;

String _westernDigits(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    if (rune >= 0x0660 && rune <= 0x0669) {
      buffer.writeCharCode(0x30 + rune - 0x0660);
    } else if (rune >= 0x06F0 && rune <= 0x06F9) {
      buffer.writeCharCode(0x30 + rune - 0x06F0);
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}
