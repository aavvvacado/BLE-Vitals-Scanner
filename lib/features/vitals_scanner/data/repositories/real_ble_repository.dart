import 'dart:async';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:blevitalscanner/core/utils/logger_service.dart';
import '../../domain/models/ble_device.dart';
import '../../domain/repositories/ble_repository.dart';

class RealBleRepository implements BleRepository {
  final FlutterReactiveBle _ble = FlutterReactiveBle();
  
  StreamSubscription? _scanSubscription;
  final _scanResultsController = StreamController<List<BleDevice>>.broadcast();
  final Map<String, BleDevice> _discoveredDevices = {};

  RealBleRepository() {
    appLogger.info('RealBleRepository', 'Initialized Real BLE Repository');
  }

  @override
  Stream<BleStatus> get bleStatusStream => _ble.statusStream;

  @override
  Stream<List<BleDevice>> get scanResultsStream => _scanResultsController.stream;

  @override
  void startScan(List<Uuid> serviceIds) {
    appLogger.info('RealBleRepository', 'Starting BLE Scan');
    _discoveredDevices.clear();
    _scanResultsController.add([]);

    _scanSubscription?.cancel();
    _scanSubscription = _ble.scanForDevices(
      withServices: serviceIds,
      scanMode: ScanMode.lowLatency,
    ).listen(
      (device) {
        final existing = _discoveredDevices[device.id];
        
        // Preserve already discovered name if subsequent packets are empty
        final displayName = device.name.trim().isEmpty
            ? (existing != null && existing.name != 'Unknown Device' ? existing.name : 'Unknown Device')
            : device.name;

        final bleDevice = BleDevice(
          id: device.id,
          name: displayName,
          rssi: device.rssi,
          isSimulated: false,
          advertisedServices: device.serviceUuids,
          lastSeen: DateTime.now(),
          connectionState: existing?.connectionState ?? BleDeviceConnectionState.disconnected,
        );

        _discoveredDevices[device.id] = bleDevice;
        _scanResultsController.add(_discoveredDevices.values.toList()
          ..sort((a, b) => b.rssi.compareTo(a.rssi)));
      },
      onError: (error) {
        appLogger.error('RealBleRepository', 'Scan Error: $error');
      },
    );
  }

  @override
  void stopScan() {
    appLogger.info('RealBleRepository', 'Stopping BLE Scan');
    _scanSubscription?.cancel();
    _scanSubscription = null;
  }

  @override
  Stream<ConnectionStateUpdate> connect(String deviceId) {
    appLogger.info('RealBleRepository', 'Connecting to device: $deviceId');
    
    // We update the discovered device connection status
    if (_discoveredDevices.containsKey(deviceId)) {
      _discoveredDevices[deviceId] = _discoveredDevices[deviceId]!.copyWith(
        connectionState: BleDeviceConnectionState.connecting,
      );
      _scanResultsController.add(_discoveredDevices.values.toList());
    }

    return _ble.connectToDevice(
      id: deviceId,
      connectionTimeout: const Duration(seconds: 15),
    ).map((event) {
      BleDeviceConnectionState state;
      switch (event.connectionState) {
        case DeviceConnectionState.connecting:
          state = BleDeviceConnectionState.connecting;
          break;
        case DeviceConnectionState.connected:
          state = BleDeviceConnectionState.connected;
          appLogger.info('RealBleRepository', 'Successfully connected to $deviceId');
          break;
        case DeviceConnectionState.disconnecting:
          state = BleDeviceConnectionState.disconnecting;
          break;
        case DeviceConnectionState.disconnected:
          state = BleDeviceConnectionState.disconnected;
          appLogger.warn('RealBleRepository', 'Disconnected from $deviceId');
          break;
      }

      if (_discoveredDevices.containsKey(deviceId)) {
        _discoveredDevices[deviceId] = _discoveredDevices[deviceId]!.copyWith(
          connectionState: state,
        );
        _scanResultsController.add(_discoveredDevices.values.toList());
      }

      return event;
    });
  }

  @override
  Future<void> disconnect(String deviceId) async {
    appLogger.info('RealBleRepository', 'Initiating disconnect for device: $deviceId');
    try {
      // In flutter_reactive_ble, connection is disposed by cancelling the connection stream subscription.
      // The parent presentation layer manages this subscription.
      if (_discoveredDevices.containsKey(deviceId)) {
        _discoveredDevices[deviceId] = _discoveredDevices[deviceId]!.copyWith(
          connectionState: BleDeviceConnectionState.disconnected,
        );
        _scanResultsController.add(_discoveredDevices.values.toList());
      }
    } catch (e) {
      appLogger.error('RealBleRepository', 'Disconnect Error: $e');
    }
  }

  @override
  Future<List<DiscoveredService>> discoverServices(String deviceId) async {
    appLogger.info('RealBleRepository', 'Discovering services for $deviceId');
    try {
      final services = await _ble.discoverServices(deviceId);
      appLogger.info('RealBleRepository', 'Discovered ${services.length} services for $deviceId');
      return services;
    } catch (e) {
      appLogger.error('RealBleRepository', 'Service Discovery Error: $e');
      rethrow;
    }
  }

  @override
  Stream<List<int>> subscribeToCharacteristic({
    required String deviceId,
    required Uuid serviceId,
    required Uuid characteristicId,
  }) {
    appLogger.info('RealBleRepository', 'Subscribing to char $characteristicId in service $serviceId');
    final characteristic = QualifiedCharacteristic(
      characteristicId: characteristicId,
      serviceId: serviceId,
      deviceId: deviceId,
    );
    return _ble.subscribeToCharacteristic(characteristic).map((event) {
      appLogger.bleIn('RealBleRepository', 'Recv: $event');
      return event;
    });
  }

  @override
  Future<void> writeCharacteristic({
    required String deviceId,
    required Uuid serviceId,
    required Uuid characteristicId,
    required List<int> value,
  }) async {
    appLogger.bleOut('RealBleRepository', 'Write to $characteristicId: $value');
    final characteristic = QualifiedCharacteristic(
      characteristicId: characteristicId,
      serviceId: serviceId,
      deviceId: deviceId,
    );
    await _ble.writeCharacteristicWithResponse(characteristic, value: value);
  }

  @override
  Future<List<int>> readCharacteristic({
    required String deviceId,
    required Uuid serviceId,
    required Uuid characteristicId,
  }) async {
    appLogger.info('RealBleRepository', 'Read from $characteristicId');
    final characteristic = QualifiedCharacteristic(
      characteristicId: characteristicId,
      serviceId: serviceId,
      deviceId: deviceId,
    );
    final value = await _ble.readCharacteristic(characteristic);
    appLogger.bleIn('RealBleRepository', 'Read response: $value');
    return value;
  }
}
