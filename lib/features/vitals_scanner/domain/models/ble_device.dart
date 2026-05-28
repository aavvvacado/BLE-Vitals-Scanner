import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';

enum BleDeviceConnectionState {
  disconnected,
  connecting,
  connected,
  disconnecting
}

class BleDevice {
  final String id;
  final String name;
  final int rssi;
  final bool isSimulated;
  final List<Uuid> advertisedServices;
  final DateTime lastSeen;
  final BleDeviceConnectionState connectionState;

  BleDevice({
    required this.id,
    required this.name,
    required this.rssi,
    this.isSimulated = false,
    required this.advertisedServices,
    required this.lastSeen,
    this.connectionState = BleDeviceConnectionState.disconnected,
  });

  BleDevice copyWith({
    String? id,
    String? name,
    int? rssi,
    bool? isSimulated,
    List<Uuid>? advertisedServices,
    DateTime? lastSeen,
    BleDeviceConnectionState? connectionState,
  }) {
    return BleDevice(
      id: id ?? this.id,
      name: name ?? this.name,
      rssi: rssi ?? this.rssi,
      isSimulated: isSimulated ?? this.isSimulated,
      advertisedServices: advertisedServices ?? this.advertisedServices,
      lastSeen: lastSeen ?? this.lastSeen,
      connectionState: connectionState ?? this.connectionState,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BleDevice && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
