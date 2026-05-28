import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import '../models/ble_device.dart';

abstract class BleRepository {
  Stream<BleStatus> get bleStatusStream;
  
  Stream<List<BleDevice>> get scanResultsStream;
  
  void startScan(List<Uuid> serviceIds);
  
  void stopScan();
  
  Stream<ConnectionStateUpdate> connect(String deviceId);
  
  Future<void> disconnect(String deviceId);
  
  Future<List<DiscoveredService>> discoverServices(String deviceId);
  
  Stream<List<int>> subscribeToCharacteristic({
    required String deviceId,
    required Uuid serviceId,
    required Uuid characteristicId,
  });

  Future<void> writeCharacteristic({
    required String deviceId,
    required Uuid serviceId,
    required Uuid characteristicId,
    required List<int> value,
  });

  Future<List<int>> readCharacteristic({
    required String deviceId,
    required Uuid serviceId,
    required Uuid characteristicId,
  });
}
