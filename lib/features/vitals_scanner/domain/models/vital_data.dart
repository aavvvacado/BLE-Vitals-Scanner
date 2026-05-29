import 'dart:math';

class VitalData {
  final DateTime timestamp;
  final int heartRate;          // Beats per minute
  final int spo2;               // Oxygen saturation percentage
  final double temperature;     // Body temperature in Celsius
  final double ecgValue;        // Current ECG/PPG wave point for real-time graphs

  VitalData({
    required this.timestamp,
    required this.heartRate,
    required this.spo2,
    required this.temperature,
    required this.ecgValue,
  });

  factory VitalData.fromBytes(List<int> bytes) {
    // If we are parsing a real byte payload:
    // Format: [HeartRate(1 byte), SpO2(1 byte), Temp_Int(1 byte), Temp_Frac(1 byte), ECG_H(1 byte), ECG_L(1 byte)]
    if (bytes.length >= 6) {
      final hr = bytes[0];
      final oxygen = bytes[1];
      final tempInt = bytes[2];
      final tempFrac = bytes[3];
      final temp = tempInt + (tempFrac / 100.0);
      final ecgVal = ((bytes[4] << 8) | bytes[5]).toSigned(16) / 1000.0;
      
      return VitalData(
        timestamp: DateTime.now(),
        heartRate: hr,
        spo2: oxygen,
        temperature: temp,
        ecgValue: ecgVal,
      );
    } else if (bytes.length >= 2) {
      // Standard BLE Heart Rate Measurement (0x2A37)
      final flags = bytes[0];
      final is16Bit = (flags & 0x01) == 1;
      int hr = 0;
      if (is16Bit && bytes.length >= 3) {
        hr = (bytes[2] << 8) | bytes[1];
      } else {
        hr = bytes[1];
      }

      return VitalData(
        timestamp: DateTime.now(),
        heartRate: hr,
        spo2: 0,
        temperature: 0.0,
        ecgValue: 0.0,
      );
    }
    
    // Default fallback
    return VitalData(
      timestamp: DateTime.now(),
      heartRate: 72,
      spo2: 98,
      temperature: 36.6,
      ecgValue: 0.0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'timestamp': timestamp.toIso8601String(),
      'heartRate': heartRate,
      'spo2': spo2,
      'temperature': temperature,
      'ecgValue': ecgValue,
    };
  }
}
