class ConnectionSession {
  final String deviceId;
  final String deviceName;
  final DateTime connectedAt;
  final DateTime? disconnectedAt;
  final int avgHeartRate;
  final int avgSpo2;
  final bool isSimulated;

  ConnectionSession({
    required this.deviceId,
    required this.deviceName,
    required this.connectedAt,
    this.disconnectedAt,
    required this.avgHeartRate,
    required this.avgSpo2,
    this.isSimulated = false,
  });

  Duration get sessionDuration {
    if (disconnectedAt == null) {
      return DateTime.now().difference(connectedAt);
    }
    return disconnectedAt!.difference(connectedAt);
  }

  ConnectionSession copyWith({
    String? deviceId,
    String? deviceName,
    DateTime? connectedAt,
    DateTime? disconnectedAt,
    int? avgHeartRate,
    int? avgSpo2,
    bool? isSimulated,
  }) {
    return ConnectionSession(
      deviceId: deviceId ?? this.deviceId,
      deviceName: deviceName ?? this.deviceName,
      connectedAt: connectedAt ?? this.connectedAt,
      disconnectedAt: disconnectedAt ?? this.disconnectedAt,
      avgHeartRate: avgHeartRate ?? this.avgHeartRate,
      avgSpo2: avgSpo2 ?? this.avgSpo2,
      isSimulated: isSimulated ?? this.isSimulated,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'deviceId': deviceId,
      'deviceName': deviceName,
      'connectedAt': connectedAt.toIso8601String(),
      'disconnectedAt': disconnectedAt?.toIso8601String(),
      'avgHeartRate': avgHeartRate,
      'avgSpo2': avgSpo2,
      'isSimulated': isSimulated,
    };
  }

  factory ConnectionSession.fromJson(Map<String, dynamic> json) {
    return ConnectionSession(
      deviceId: json['deviceId'] as String,
      deviceName: json['deviceName'] as String,
      connectedAt: DateTime.parse(json['connectedAt'] as String),
      disconnectedAt: json['disconnectedAt'] != null 
          ? DateTime.parse(json['disconnectedAt'] as String) 
          : null,
      avgHeartRate: json['avgHeartRate'] as int,
      avgSpo2: json['avgSpo2'] as int,
      isSimulated: json['isSimulated'] as bool? ?? false,
    );
  }
}
