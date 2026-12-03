import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/features/legal/logic/cancellation_policy.dart';

/// Qué frases lleva la política y cómo se parte el margen (spec 014, RF-38,
/// RF-38a, RF-38b).
void main() {
  group('policyLines', () {
    test('con margen 0, sin las dos frases del plazo (RF-38b)', () {
      expect(policyLines(marginMinutes: 0), [
        PolicyLine.confirmed,
        PolicyLine.refund,
        PolicyLine.exceptional,
      ]);
    });

    for (final margin in [60, 90, 1440]) {
      test('con margen $margin, las cinco frases (RF-38)', () {
        expect(policyLines(marginMinutes: margin), [
          PolicyLine.confirmed,
          PolicyLine.deadline,
          PolicyLine.late,
          PolicyLine.refund,
          PolicyLine.exceptional,
        ]);
      });
    }
  });

  group('policyMargin (RF-38a)', () {
    test('en horas y minutos', () {
      expect(policyMargin(60), (hours: 1, minutes: 0));
      expect(policyMargin(90), (hours: 1, minutes: 30));
      expect(policyMargin(1440), (hours: 24, minutes: 0));
      expect(policyMargin(45), (hours: 0, minutes: 45));
    });
  });
}
