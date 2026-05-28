import 'dart:async';
import 'dart:math';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:blevitalscanner/core/utils/logger_service.dart';
import '../../domain/models/ble_device.dart';
import '../../domain/repositories/ble_repository.dart';

class SimulatedBleRepository implements BleRepository {
  final _scanResultsController = StreamController<List<BleDevice>>.broadcast();
  final _connectionControllers = <String, StreamController<ConnectionStateUpdate>>{};
  final _subscriptionControllers = <String, StreamController<List<int>>>{};
  
  Timer? _scanTimer;
  final Map<String, BleDevice> _simulatedDevices = {};
  final Map<String, Timer?> _streamingTimers = {};
  final Map<String, BleDeviceConnectionState> _connectionStates = {};
  
  final Random _random = Random();

  // Predefined simulated devices
  final List<Map<String, dynamic>> _mockMetadata = [
    {
      'id': 'SIM-VP-001',
      'name': 'VitalPatch-Pro',
      'services': [Uuid.parse('180A'), Uuid.parse('180F'), Uuid.parse('FFE0')],
    },
    {
      'id': 'SIM-VM-002',
      'name': 'VitalsMonitor-X',
      'services': [Uuid.parse('180A'), Uuid.parse('FFE0')],
    },
    {
      'id': 'SIM-EP-003',
      'name': 'EchoPulse-7',
      'services': [Uuid.parse('180F'), Uuid.parse('FFE0')],
    },
  ];

  SimulatedBleRepository() {
    appLogger.info('SimulatedBleRepository', 'Initialized Simulated BLE Repository');
  }

  @override
  Stream<BleStatus> get bleStatusStream => Stream.value(BleStatus.ready);

  @override
  Stream<List<BleDevice>> get scanResultsStream => _scanResultsController.stream;

  @override
  void startScan(List<Uuid> serviceIds) {
    appLogger.info('SimulatedBleRepository', 'Starting Simulated BLE Scan');
    _simulatedDevices.clear();
    _scanResultsController.add([]);

    _scanTimer?.cancel();
    
    // Periodically add and update RSSI of simulated devices
    _scanTimer = Timer.periodic(const Duration(milliseconds: 800), (timer) {
      for (final mock in _mockMetadata) {
        // Skip if device is already connected or connecting to keep status consistent
        final currentConnState = _connectionStates[mock['id']] ?? BleDeviceConnectionState.disconnected;
        
        final baseRssi = mock['id'] == 'SIM-VP-001' ? -62 : (mock['id'] == 'SIM-VM-002' ? -74 : -85);
        final rssiFluc = _random.nextInt(6) - 3; // -3 to +3 fluctuation
        
        final device = BleDevice(
          id: mock['id'] as String,
          name: mock['name'] as String,
          rssi: baseRssi + rssiFluc,
          isSimulated: true,
          advertisedServices: mock['services'] as List<Uuid>,
          lastSeen: DateTime.now(),
          connectionState: currentConnState,
        );

        _simulatedDevices[device.id] = device;
      }
      
      _scanResultsController.add(_simulatedDevices.values.toList()
        ..sort((a, b) => b.rssi.compareTo(a.rssi)));
    });
  }

  @override
  void stopScan() {
    appLogger.info('SimulatedBleRepository', 'Stopping Simulated BLE Scan');
    _scanTimer?.cancel();
    _scanTimer = null;
  }

  @override
  Stream<ConnectionStateUpdate> connect(String deviceId) {
    appLogger.info('SimulatedBleRepository', 'Connecting to simulated device: $deviceId');
    
    _connectionControllers[deviceId]?.close();
    final controller = StreamController<ConnectionStateUpdate>.broadcast();
    _connectionControllers[deviceId] = controller;
    
    _connectionStates[deviceId] = BleDeviceConnectionState.connecting;
    if (_simulatedDevices.containsKey(deviceId)) {
      _simulatedDevices[deviceId] = _simulatedDevices[deviceId]!.copyWith(
        connectionState: BleDeviceConnectionState.connecting,
      );
      _scanResultsController.add(_simulatedDevices.values.toList());
    }

    // Emit Connecting immediately
    controller.add(ConnectionStateUpdate(
      deviceId: deviceId,
      connectionState: DeviceConnectionState.connecting,
      failure: null,
    ));

    // Simulate connection delay
    Timer(const Duration(milliseconds: 1200), () {
      if (_connectionStates[deviceId] == BleDeviceConnectionState.connecting) {
        _connectionStates[deviceId] = BleDeviceConnectionState.connected;
        
        if (_simulatedDevices.containsKey(deviceId)) {
          _simulatedDevices[deviceId] = _simulatedDevices[deviceId]!.copyWith(
            connectionState: BleDeviceConnectionState.connected,
          );
          _scanResultsController.add(_simulatedDevices.values.toList());
        }

        appLogger.info('SimulatedBleRepository', 'Successfully connected to simulated $deviceId');
        
        controller.add(ConnectionStateUpdate(
          deviceId: deviceId,
          connectionState: DeviceConnectionState.connected,
          failure: null,
        ));
      }
    });

    return controller.stream;
  }

  @override
  Future<void> disconnect(String deviceId) async {
    appLogger.info('SimulatedBleRepository', 'Disconnecting simulated device: $deviceId');
    
    _streamingTimers[deviceId]?.cancel();
    _streamingTimers.remove(deviceId);
    
    _subscriptionControllers[deviceId]?.close();
    _subscriptionControllers.remove(deviceId);

    _connectionStates[deviceId] = BleDeviceConnectionState.disconnected;
    
    if (_simulatedDevices.containsKey(deviceId)) {
      _simulatedDevices[deviceId] = _simulatedDevices[deviceId]!.copyWith(
        connectionState: BleDeviceConnectionState.disconnected,
      );
      _scanResultsController.add(_simulatedDevices.values.toList());
    }

    final controller = _connectionControllers[deviceId];
    if (controller != null && !controller.isClosed) {
      controller.add(ConnectionStateUpdate(
        deviceId: deviceId,
        connectionState: DeviceConnectionState.disconnected,
        failure: null,
      ));
      await Future.delayed(const Duration(milliseconds: 100));
      controller.close();
    }
    _connectionControllers.remove(deviceId);
  }

  @override
  Future<List<DiscoveredService>> discoverServices(String deviceId) async {
    appLogger.info('SimulatedBleRepository', 'Discovering services for simulated $deviceId');
    await Future.delayed(const Duration(milliseconds: 800));

    // Get mock services based on device
    final mock = _mockMetadata.firstWhere((element) => element['id'] == deviceId, 
      orElse: () => _mockMetadata.first);
    
    final serviceUuids = mock['services'] as List<Uuid>;
    final List<DiscoveredService> services = [];

    for (final sUuid in serviceUuids) {
      List<DiscoveredCharacteristic> characteristics = [];
      
      if (sUuid.toString() == 'FFE0') {
        // Vitals Service
        characteristics = [
          DiscoveredCharacteristic(
            characteristicId: Uuid.parse('FFE1'), // Vitals Stream Notification
            serviceId: sUuid,
            isReadable: true,
            isWritableWithResponse: true,
            isWritableWithoutResponse: true,
            isNotifiable: true,
            isIndicatable: false,
            characteristicInstanceId: 'FFE1',
          ),
          DiscoveredCharacteristic(
            characteristicId: Uuid.parse('FFE2'), // Sensor Configuration
            serviceId: sUuid,
            isReadable: true,
            isWritableWithResponse: true,
            isWritableWithoutResponse: false,
            isNotifiable: false,
            isIndicatable: false,
            characteristicInstanceId: 'FFE2',
          ),
        ];
      } else if (sUuid.toString() == '180F') {
        // Battery Service
        characteristics = [
          DiscoveredCharacteristic(
            characteristicId: Uuid.parse('2A19'),
            serviceId: sUuid,
            isReadable: true,
            isWritableWithResponse: false,
            isWritableWithoutResponse: false,
            isNotifiable: true,
            isIndicatable: false,
            characteristicInstanceId: '2A19',
          )
        ];
      } else if (sUuid.toString() == '180A') {
        // Device Info Service
        characteristics = [
          DiscoveredCharacteristic(
            characteristicId: Uuid.parse('2A29'), // Manufacturer Name
            serviceId: sUuid,
            isReadable: true,
            isWritableWithResponse: false,
            isWritableWithoutResponse: false,
            isNotifiable: false,
            isIndicatable: false,
            characteristicInstanceId: '2A29',
          ),
          DiscoveredCharacteristic(
            characteristicId: Uuid.parse('2A24'), // Model Number
            serviceId: sUuid,
            isReadable: true,
            isWritableWithResponse: false,
            isWritableWithoutResponse: false,
            isNotifiable: false,
            isIndicatable: false,
            characteristicInstanceId: '2A24',
          )
        ];
      }

      services.add(DiscoveredService(
        serviceId: sUuid,
        characteristicIds: characteristics.map((e) => e.characteristicId).toList(),
        characteristics: characteristics,
        serviceInstanceId: sUuid.toString(),
      ));
    }

    appLogger.info('SimulatedBleRepository', 'Discovered ${services.length} services for $deviceId');
    return services;
  }

  @override
  Stream<List<int>> subscribeToCharacteristic({
    required String deviceId,
    required Uuid serviceId,
    required Uuid characteristicId,
  }) {
    appLogger.info('SimulatedBleRepository', 'Subscribing to simulated $characteristicId');
    
    _subscriptionControllers[deviceId]?.close();
    final controller = StreamController<List<int>>.broadcast();
    _subscriptionControllers[deviceId] = controller;
    
    _streamingTimers[deviceId]?.cancel();

    // Base vital values that drift slowly
    double baseHeartRate = 72.0;
    double baseSpo2 = 98.4;
    double baseTemp = 36.65;
    
    int step = 0;

    _streamingTimers[deviceId] = Timer.periodic(const Duration(milliseconds: 250), (timer) {
      if (controller.isClosed) {
        timer.cancel();
        return;
      }

      step++;
      
      // Slowly drift the base vitals for high fidelity simulation
      baseHeartRate += (_random.nextDouble() - 0.5) * 0.4;
      baseHeartRate = baseHeartRate.clamp(60.0, 110.0);
      
      baseSpo2 += (_random.nextDouble() - 0.5) * 0.15;
      baseSpo2 = baseSpo2.clamp(94.0, 100.0);
      
      baseTemp += (_random.nextDouble() - 0.5) * 0.02;
      baseTemp = baseTemp.clamp(35.8, 38.5);

      // Generate simulated ECG / Photoplethysmogram (PPG) wave point
      // Standard heartbeat wave simulation using combination of sine waves to model P, Q, R, S, T waves
      double ecgVal = 0.0;
      
      // Map to normal HR. 250ms per step. If HR is 75bpm, beat duration is 800ms, which is 3.2 steps.
      // Let's use a simpler time-based formula for ECG wave:
      final double radians = (step * 0.4);
      // We simulate a heart rate pulse shape:
      double rWave = 0.0;
      double phase = radians % (2 * pi);
      if (phase < 0.4) {
        rWave = sin(phase * (pi / 0.4)) * 0.3; // P wave
      } else if (phase >= 0.4 && phase < 0.6) {
        rWave = -sin((phase - 0.4) * (pi / 0.2)) * 0.2; // Q wave
      } else if (phase >= 0.6 && phase < 0.8) {
        rWave = sin((phase - 0.6) * (pi / 0.2)) * 1.5; // R wave (Main Peak!)
      } else if (phase >= 0.8 && phase < 1.0) {
        rWave = -sin((phase - 0.8) * (pi / 0.2)) * 0.4; // S wave
      } else if (phase >= 1.2 && phase < 1.7) {
        rWave = sin((phase - 1.2) * (pi / 0.5)) * 0.4; // T wave
      }
      
      // Add a tiny bit of noise
      ecgVal = rWave + (_random.nextDouble() - 0.5) * 0.05;

      // Pack data into standard bytes:
      // [HeartRate, SpO2, TempInt, TempFrac, EcgH, EcgL]
      final hrByte = baseHeartRate.round();
      final spo2Byte = baseSpo2.round();
      
      final tempInt = baseTemp.truncate();
      final tempFrac = ((baseTemp - tempInt) * 100).round().clamp(0, 99);
      
      // Scale ECG to integer: map -1.0..2.0 to signed 16-bit integer (e.g. multiplied by 1000)
      final ecgScaled = (ecgVal * 1000).round();
      final ecgH = (ecgScaled >> 8) & 0xFF;
      final ecgL = ecgScaled & 0xFF;

      final payload = [
        hrByte,
        spo2Byte,
        tempInt,
        tempFrac,
        ecgH,
        ecgL,
      ];

      appLogger.bleIn('SimulatedBleRepository', 'Emit: $payload');
      controller.add(payload);
    });

    return controller.stream;
  }

  @override
  Future<void> writeCharacteristic({
    required String deviceId,
    required Uuid serviceId,
    required Uuid characteristicId,
    required List<int> value,
  }) async {
    appLogger.bleOut('SimulatedBleRepository', 'Write to $characteristicId: $value');
    await Future.delayed(const Duration(milliseconds: 200));
  }

  @override
  Future<List<int>> readCharacteristic({
    required String deviceId,
    required Uuid serviceId,
    required Uuid characteristicId,
  }) async {
    appLogger.info('SimulatedBleRepository', 'Read from $characteristicId');
    await Future.delayed(const Duration(milliseconds: 300));
    
    if (characteristicId.toString() == '2A19') {
      // Battery Level (98%)
      return [98];
    } else if (characteristicId.toString() == '2A29') {
      // Manufacturer Name: "Sensio-Orbytring"
      return 'Sensio-Orbytring'.codeUnits;
    } else if (characteristicId.toString() == '2A24') {
      // Model Number: "VP-PRO-2026"
      return 'VP-PRO-2026'.codeUnits;
    }
    
    return [0];
  }
}
