import 'package:flutter_test/flutter_test.dart';
import 'package:blevitalscanner/features/vitals_scanner/domain/models/vital_data.dart';

void main() {
  group('VitalData Parsing Tests', () {
    test('Should parse raw byte arrays into correct VitalData values', () {
      // Input payload format:
      // [HeartRate, SpO2, TempInt, TempFrac, EcgH, EcgL]
      // Temp = 36.65, ECG = 0.015 (represented as 15)
      final bytes = [78, 98, 36, 65, 0, 15];
      
      final vital = VitalData.fromBytes(bytes);

      expect(vital.heartRate, 78);
      expect(vital.spo2, 98);
      expect(vital.temperature, closeTo(36.65, 0.001));
      expect(vital.ecgValue, closeTo(0.015, 0.001));
    });

    test('Should fallback to defaults when invalid byte array is passed', () {
      final bytes = [0]; // Invalid short packet
      
      final vital = VitalData.fromBytes(bytes);

      expect(vital.heartRate, 72);
      expect(vital.spo2, 98);
      expect(vital.temperature, 36.6);
      expect(vital.ecgValue, 0.0);
    });
  });
}
