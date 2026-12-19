import 'package:doodle_rooms/features/boards/domain/board_code.dart';
import 'package:doodle_rooms/features/boards/presentation/create_board_screen.dart';
import 'package:doodle_rooms/features/boards/presentation/widgets/board_code_field.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('normalizeBoardCode', () {
    test('uppercases and drops spaces and dashes', () {
      expect(normalizeBoardCode('abc234'), 'ABC234');
      expect(normalizeBoardCode(' abc - 234 '), 'ABC234');
      expect(normalizeBoardCode('a b\tc\n2-3-4'), 'ABC234');
    });

    test('converts Arabic-Indic and Persian digits', () {
      expect(normalizeBoardCode('abc٢٣٤'), 'ABC234');
      expect(normalizeBoardCode('abc۲۳۴'), 'ABC234');
    });

    test('keeps partial input as typed', () {
      expect(normalizeBoardCode(''), '');
      expect(normalizeBoardCode('a'), 'A');
      expect(normalizeBoardCode('ab-'), 'AB');
    });

    test('keeps at most 8 characters', () {
      expect(normalizeBoardCode('ABCD2345678'), 'ABCD2345');
      expect(normalizeBoardCode(' abcd - ٢٣٤٥ '), 'ABCD2345');
    });

    test('drops anything that is not a latin letter or digit', () {
      expect(normalizeBoardCode('#AB_C.23!4'), 'ABC234');
      expect(normalizeBoardCode('كودABC234'), 'ABC234');
    });

    test('picks the code out of a pasted invitation', () {
      expect(
        normalizeBoardCode(
          'Join me on “Summer sketches” in Doodle Rooms! Code: XYZ-789',
        ),
        'XYZ789',
      );
      expect(
        normalizeBoardCode(
          'انضم إليّ في لوحة «قطط في الفضاء» على غرف الرسم! الكود: HJK-456',
        ),
        'HJK456',
      );
    });

    test('picks codes of both lengths out of an invitation', () {
      expect(
        normalizeBoardCode(
          'انضم إليّ في لوحة «ABC-234» على غرف الرسم! الكود: HJKM-4567',
        ),
        'HJKM4567',
      );
      expect(
        normalizeBoardCode(
          'Join me on “ABCD-2345” in Doodle Rooms! Code: XYZ-789',
        ),
        'XYZ789',
      );
    });

    test('the last dashed code wins over one in the title', () {
      expect(
        normalizeBoardCode(
          'Join me on “ABC-234” in Doodle Rooms! Code: XYZ-789',
        ),
        'XYZ789',
      );
    });
  });

  test('isCompleteBoardCode accepts 8 characters, and 6 for older boards', () {
    expect(isCompleteBoardCode('ABCD2345'), isTrue);
    expect(isCompleteBoardCode('ABC234'), isTrue);
    expect(isCompleteBoardCode('ABC23'), isFalse);
    expect(isCompleteBoardCode('ABC2345'), isFalse);
    expect(isCompleteBoardCode('ABCD23456'), isFalse);
    expect(isCompleteBoardCode('ABCD2340'), isFalse);
    // 0, O, 1, I and L are never used.
    expect(isCompleteBoardCode('ABC230'), isFalse);
    expect(isCompleteBoardCode('ABCOIL'), isFalse);
    expect(isCompleteBoardCode('abc234'), isFalse);
  });

  test('formatBoardCode', () {
    expect(formatBoardCode('ABCD2345'), 'ABCD-2345');
    expect(formatBoardCode('ABC234'), 'ABC-234');
    expect(formatBoardCode('ABC'), 'ABC');
  });

  test('normalizeBoardTitle trims and collapses whitespace', () {
    expect(normalizeBoardTitle('  قطط   في\nالفضاء '), 'قطط في الفضاء');
  });

  group('BoardCodeFormatter', () {
    const formatter = BoardCodeFormatter();
    TextEditingValue edit(String text) => formatter.formatEditUpdate(
      TextEditingValue.empty,
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
    );

    test('normalizes and puts the cursor at the end', () {
      final value = edit('ab c-2');
      expect(value.text, 'ABC2');
      expect(value.selection, const TextSelection.collapsed(offset: 4));
    });

    test('leaves an already normalized value alone', () {
      const value = TextEditingValue(
        text: 'ABC',
        selection: TextSelection.collapsed(offset: 1),
      );
      expect(formatter.formatEditUpdate(TextEditingValue.empty, value), value);
    });
  });
}
