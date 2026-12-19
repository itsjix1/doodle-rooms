/// Board codes: 8 characters from an alphabet without look-alikes (no 0, O,
/// 1, I or L). Boards made before version 1.1 keep their 6-character codes.
/// Same rules as the database (see the eight-character codes migration).
library;

/// Length of the codes of new boards.
const int kBoardCodeLength = 8;

/// Length of older codes, which still work.
const int kOldBoardCodeLength = 6;
const String kBoardCodeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

final RegExp _dashedCode = RegExp(
  '(?<![A-Z0-9])(?:'
  '([$kBoardCodeAlphabet]{4})-([$kBoardCodeAlphabet]{4})|'
  '([$kBoardCodeAlphabet]{3})-([$kBoardCodeAlphabet]{3})'
  ')(?![A-Z0-9])',
);
final RegExp _notAlphanumeric = RegExp('[^A-Z0-9]');

/// Turns what the user typed or pasted into a code: uppercase, Arabic-Indic
/// digits converted, spaces, dashes and anything else that is not a letter
/// or digit dropped, at most [kBoardCodeLength] characters.
///
/// A pasted share message ("… Code: ABCD-2345") yields its code: the last
/// code written with its dash (`ABCD-2345`, or `ABC-234` for an older one)
/// wins, since the code ends the message.
String normalizeBoardCode(String input) {
  final upper = _westernDigits(input).toUpperCase();
  final dashed = _dashedCode.allMatches(upper);
  if (dashed.isNotEmpty) {
    final match = dashed.last;
    return [for (var i = 1; i <= 4; i++) match.group(i) ?? ''].join();
  }
  final cleaned = upper.replaceAll(_notAlphanumeric, '');
  return cleaned.length > kBoardCodeLength
      ? cleaned.substring(0, kBoardCodeLength)
      : cleaned;
}

/// Whether [code] (already normalized) is a full code that could exist.
bool isCompleteBoardCode(String code) =>
    (code.length == kBoardCodeLength || code.length == kOldBoardCodeLength) &&
    code.split('').every(kBoardCodeAlphabet.contains);

/// `ABCD2345` as `ABCD-2345`, and `ABC234` as `ABC-234`: easier to read
/// aloud and copy by hand.
String formatBoardCode(String code) {
  if (code.length != kBoardCodeLength && code.length != kOldBoardCodeLength) {
    return code;
  }
  final half = code.length ~/ 2;
  return '${code.substring(0, half)}-${code.substring(half)}';
}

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
