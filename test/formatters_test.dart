import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_tracker_app/core/input_formatters.dart';

/// Types [typed] one character at a time, like a keyboard, and returns the result.
String type(TextInputFormatter f, String typed) {
  var v = TextEditingValue.empty;
  for (final ch in typed.split('')) {
    final next = TextEditingValue(
      text: v.text + ch,
      selection: TextSelection.collapsed(offset: v.text.length + 1),
    );
    v = f.formatEditUpdate(v, next);
  }
  return v.text;
}

void main() {
  group('reps', () {
    test('stops at 2 digits', () => expect(type(repsFormatter, '1234'), '12'));
    test(
      'rejects non-digits',
      () => expect(type(repsFormatter, '1a-.5'), '15'),
    );
    test('rejects decimals', () => expect(type(repsFormatter, '1.5'), '15'));
    test('allows empty and single digit', () {
      expect(type(repsFormatter, ''), '');
      expect(type(repsFormatter, '9'), '9');
    });
  });

  group('weight', () {
    test(
      '2 digits then decimals up to 2 places',
      () => expect(type(weightFormatter, '38.756'), '38.75'),
    );
    test(
      'stops at 2 integer digits',
      () => expect(type(weightFormatter, '1234'), '12'),
    );
    test('accepts plan weights', () {
      for (final w in ['31.5', '38.75', '46.24', '50', '0']) {
        expect(type(weightFormatter, w), w);
      }
    });
    test(
      'comma becomes a decimal point',
      () => expect(type(weightFormatter, '31,5'), '31.5'),
    );
    test(
      'only one decimal point',
      () => expect(type(weightFormatter, '12.3.4'), '12.34'),
    );
    test('leading point and trailing point are allowed while typing', () {
      expect(type(weightFormatter, '.5'), '.5');
      expect(type(weightFormatter, '7.'), '7.');
    });
    test(
      'letters and signs are dropped',
      () => expect(type(weightFormatter, '-a1b'), '1'),
    );
  });

  group('pasting', () {
    String paste(TextInputFormatter f, String text) => f
        .formatEditUpdate(
          TextEditingValue.empty,
          TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          ),
        )
        .text;

    test(
      'reps are truncated, not rejected',
      () => expect(paste(repsFormatter, '1234'), '12'),
    );
    test('weight is truncated', () {
      expect(paste(weightFormatter, '38.756'), '38.75');
      expect(paste(weightFormatter, '123.456'), '12.45');
      expect(paste(weightFormatter, ' 31,5kg '), '31.5');
    });
    test('cursor moves to the end of cleaned text', () {
      final v = weightFormatter.formatEditUpdate(
        TextEditingValue.empty,
        const TextEditingValue(
          text: '1234',
          selection: TextSelection.collapsed(offset: 4),
        ),
      );
      expect(v.selection.baseOffset, 2);
    });
  });

  test('cardio distance allows 5 digits', () {
    expect(type(distanceFormatter, '1500'), '1500');
    expect(type(distanceFormatter, '1234567'), '12345');
  });

  test('body weight: 3 digits, one decimal', () {
    expect(type(bodyWeightFormatter, '80.45'), '80.4');
    expect(type(bodyWeightFormatter, '1234'), '123');
  });

  test('fmtNum trims trailing zeros', () {
    expect(fmtNum(32.0), '32');
    expect(fmtNum(31.5), '31.5');
    expect(fmtNum(38.75), '38.75');
    expect(fmtNum(46.24), '46.24');
    expect(fmtNum(0), '0');
    expect(fmtNum(1500), '1500');
  });
}
