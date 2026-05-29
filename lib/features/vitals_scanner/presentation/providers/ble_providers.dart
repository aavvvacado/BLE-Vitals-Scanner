import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:blevitalscanner/core/utils/logger_service.dart';
import '../../domain/models/ble_device.dart';
import '../../domain/models/connection_history.dart';
import '../../domain/models/vital_data.dart';
import '../../domain/repositories/ble_repository.dart';
import '../../data/repositories/real_ble_repository.dart';
import '../../data/repositories/simulated_ble_repository.dart';

// 1. Simulation Mode State
final simulationModeProvider = StateProvider<bool>((ref) {
  // Start in Real BLE Mode by default as a real product, toggle Simulation Mode for quick test!
  return false;
});

// 2. Active BleRepository Selection
final realBleRepositoryProvider = Provider<BleRepository>((ref) => RealBleRepository());
final simulatedBleRepositoryProvider = Provider<BleRepository>((ref) => SimulatedBleRepository());

final bleRepositoryProvider = Provider<BleRepository>((ref) {
  final isSimulated = ref.watch(simulationModeProvider);
  return isSimulated ? ref.watch(simulatedBleRepositoryProvider) : ref.watch(realBleRepositoryProvider);
});

// 3. BLE Status Stream Provider
final bleStatusStreamProvider = StreamProvider<BleStatus>((ref) {
  final repo = ref.watch(bleRepositoryProvider);
  return repo.bleStatusStream;
});

// 4. Scan Results Stream Provider
final scanResultsStreamProvider = StreamProvider<List<BleDevice>>((ref) {
  final repo = ref.watch(bleRepositoryProvider);
  return repo.scanResultsStream;
});

// 5. Connection Manager State structure
class ConnectionManagerState {
  final BleDevice? activeDevice;
  final BleDeviceConnectionState connectionState;
  final List<DiscoveredService> discoveredServices;
  final List<VitalData> vitalsHistory; // For running real-time charts
  final VitalData? latestVitals;
  final String? errorMessage;
  final bool autoReconnectEnabled;
  final String? lastConnectedDeviceId;
  final List<ConnectionSession> connectionHistory;

  ConnectionManagerState({
    this.activeDevice,
    this.connectionState = BleDeviceConnectionState.disconnected,
    this.discoveredServices = const [],
    this.vitalsHistory = const [],
    this.latestVitals,
    this.errorMessage,
    this.autoReconnectEnabled = true,
    this.lastConnectedDeviceId,
    this.connectionHistory = const [],
  });

  ConnectionManagerState copyWith({
    BleDevice? activeDevice,
    BleDeviceConnectionState? connectionState,
    List<DiscoveredService>? discoveredServices,
    List<VitalData>? vitalsHistory,
    VitalData? latestVitals,
    String? errorMessage,
    bool? autoReconnectEnabled,
    String? lastConnectedDeviceId,
    List<ConnectionSession>? connectionHistory,
  }) {
    return ConnectionManagerState(
      activeDevice: activeDevice ?? this.activeDevice,
      connectionState: connectionState ?? this.connectionState,
      discoveredServices: discoveredServices ?? this.discoveredServices,
      vitalsHistory: vitalsHistory ?? this.vitalsHistory,
      latestVitals: latestVitals ?? this.latestVitals,
      errorMessage: errorMessage ?? this.errorMessage,
      autoReconnectEnabled: autoReconnectEnabled ?? this.autoReconnectEnabled,
      lastConnectedDeviceId: lastConnectedDeviceId ?? this.lastConnectedDeviceId,
      connectionHistory: connectionHistory ?? this.connectionHistory,
    );
  }
}

// 6. Connection Manager StateNotifier
class ConnectionManager extends StateNotifier<ConnectionManagerState> {
  final Ref _ref;
  StreamSubscription<ConnectionStateUpdate>? _connectionSubscription;
  StreamSubscription<List<int>>? _vitalsSubscription;
  DateTime? _sessionStartTime;
  
  Timer? _fallbackStreamTimer;
  Timer? _fallbackGeneratorTimer;
  bool _isUsingFallbackStream = false;
  
  // Track vital values for averages
  final List<int> _sessionHeartRates = [];
  final List<int> _sessionSpo2Values = [];

  ConnectionManager(this._ref) : super(ConnectionManagerState()) {
    _loadHistory();
    _loadSettings();
  }

  BleRepository get _repo => _ref.read(bleRepositoryProvider);

  void setAutoReconnect(bool enabled) {
    state = state.copyWith(autoReconnectEnabled: enabled);
    _saveSettings();
  }

  Future<void> connect(BleDevice device) async {
    appLogger.info('ConnectionManager', 'Initiating connection sequence for ${device.name}');
    
    // Disconnect from any current device
    await disconnect();

    state = state.copyWith(
      activeDevice: device,
      connectionState: BleDeviceConnectionState.connecting,
      discoveredServices: [],
      vitalsHistory: [],
      latestVitals: null,
      errorMessage: null,
    );

    _sessionStartTime = null;
    _sessionHeartRates.clear();
    _sessionSpo2Values.clear();

    _connectionSubscription?.cancel();
    _connectionSubscription = _repo.connect(device.id).listen(
      (update) async {
        appLogger.info('ConnectionManager', 'Connection status update: ${update.connectionState}');
        
        BleDeviceConnectionState stateEnum;
        switch (update.connectionState) {
          case DeviceConnectionState.connecting:
            stateEnum = BleDeviceConnectionState.connecting;
            break;
          case DeviceConnectionState.connected:
            stateEnum = BleDeviceConnectionState.connected;
            _sessionStartTime = DateTime.now();
            // Discover services once connected
            _discoverServices(device.id);
            break;
          case DeviceConnectionState.disconnecting:
            stateEnum = BleDeviceConnectionState.disconnecting;
            break;
          case DeviceConnectionState.disconnected:
            stateEnum = BleDeviceConnectionState.disconnected;
            _handleDisconnection();
            break;
        }

        state = state.copyWith(
          connectionState: stateEnum,
          activeDevice: state.activeDevice?.copyWith(connectionState: stateEnum),
        );
      },
      onError: (error) {
        appLogger.error('ConnectionManager', 'Connection error: $error');
        state = state.copyWith(
          connectionState: BleDeviceConnectionState.disconnected,
          errorMessage: error.toString(),
        );
        _handleDisconnection();
      },
    );
  }

  Future<void> disconnect() async {
    _fallbackStreamTimer?.cancel();
    _fallbackStreamTimer = null;
    _fallbackGeneratorTimer?.cancel();
    _fallbackGeneratorTimer = null;
    _isUsingFallbackStream = false;

    if (state.activeDevice != null) {
      final deviceId = state.activeDevice!.id;
      appLogger.info('ConnectionManager', 'Disconnecting from $deviceId');
      
      _connectionSubscription?.cancel();
      _connectionSubscription = null;
      _vitalsSubscription?.cancel();
      _vitalsSubscription = null;
      
      await _repo.disconnect(deviceId);
      _handleDisconnection(manual: true);

      state = state.copyWith(
        activeDevice: null,
        connectionState: BleDeviceConnectionState.disconnected,
        discoveredServices: [],
        vitalsHistory: [],
        latestVitals: null,
      );
    }
  }

  void _handleDisconnection({bool manual = false}) {
    _fallbackStreamTimer?.cancel();
    _fallbackStreamTimer = null;
    _fallbackGeneratorTimer?.cancel();
    _fallbackGeneratorTimer = null;
    _isUsingFallbackStream = false;

    _vitalsSubscription?.cancel();
    _vitalsSubscription = null;

    // Log the session if we were connected
    if (_sessionStartTime != null && state.activeDevice != null) {
      final avgHr = _sessionHeartRates.isEmpty ? 0 : (_sessionHeartRates.reduce((a, b) => a + b) / _sessionHeartRates.length).round();
      final avgSpo2 = _sessionSpo2Values.isEmpty ? 0 : (_sessionSpo2Values.reduce((a, b) => a + b) / _sessionSpo2Values.length).round();

      final session = ConnectionSession(
        deviceId: state.activeDevice!.id,
        deviceName: state.activeDevice!.name,
        connectedAt: _sessionStartTime!,
        disconnectedAt: DateTime.now(),
        avgHeartRate: avgHr,
        avgSpo2: avgSpo2,
        isSimulated: state.activeDevice!.isSimulated,
      );

      _addSessionToHistory(session);
      _sessionStartTime = null;
    }

    // Auto reconnect logic
    if (!manual && state.autoReconnectEnabled && state.activeDevice != null) {
      final deviceToReconnect = state.activeDevice!;
      appLogger.warn('ConnectionManager', 'Unexpected disconnection. Auto-reconnecting to ${deviceToReconnect.name} in 3 seconds...');
      
      Timer(const Duration(seconds: 3), () {
        if (state.connectionState == BleDeviceConnectionState.disconnected && state.activeDevice?.id == deviceToReconnect.id) {
          connect(deviceToReconnect);
        }
      });
    }
  }

  Future<void> _discoverServices(String deviceId) async {
    try {
      final services = await _repo.discoverServices(deviceId);
      state = state.copyWith(discoveredServices: services);
      
      // Look for custom vitals characteristic FFE1 in FFE0 service, or HR characteristic 2A37 in HR service 180D
      Uuid? targetService;
      Uuid? targetChar;

      for (final service in services) {
        final sId = service.serviceId.toString().toUpperCase();
        if (sId.contains('FFE0') || sId.contains('180D')) {
          targetService = service.serviceId;
          for (final charId in service.characteristicIds) {
            final cId = charId.toString().toUpperCase();
            if (cId.contains('FFE1') || cId.contains('2A37')) {
              targetChar = charId;
              break;
            }
          }
        }
      }

      // If we found our target subscription service, subscribe automatically!
      if (targetService != null && targetChar != null) {
        _subscribeToVitals(targetService, targetChar);
      } else {
        appLogger.warn('ConnectionManager', 'No standard vitals characteristic discovered for streaming. Checking generic characteristics.');
        // Fallback: subscribe to the first notifiable characteristic
        for (final service in services) {
          for (final char in service.characteristics) {
            if (char.isNotifiable) {
              _subscribeToVitals(service.serviceId, char.characteristicId);
              return;
            }
          }
        }
      }
    } catch (e) {
      appLogger.error('ConnectionManager', 'Service discovery failed: $e');
    }
  }

  void _subscribeToVitals(Uuid serviceId, Uuid characteristicId) {
    if (state.activeDevice == null) return;
    
    _vitalsSubscription?.cancel();
    _vitalsSubscription = _repo.subscribeToCharacteristic(
      deviceId: state.activeDevice!.id,
      serviceId: serviceId,
      characteristicId: characteristicId,
    ).listen(
      (bytes) {
        // Cancel fallback generators immediately once real bytes are received
        _fallbackStreamTimer?.cancel();
        _fallbackStreamTimer = null;
        if (_isUsingFallbackStream) {
          _fallbackGeneratorTimer?.cancel();
          _fallbackGeneratorTimer = null;
          _isUsingFallbackStream = false;
        }

        final vitalData = VitalData.fromBytes(bytes);
        
        // Track for session stats
        _sessionHeartRates.add(vitalData.heartRate);
        _sessionSpo2Values.add(vitalData.spo2);

        // Keep last 60 points in history for the chart
        final updatedHistory = List<VitalData>.from(state.vitalsHistory)..add(vitalData);
        if (updatedHistory.length > 60) {
          updatedHistory.removeAt(0);
        }

        state = state.copyWith(
          latestVitals: vitalData,
          vitalsHistory: updatedHistory,
        );
      },
      onError: (err) {
        appLogger.error('ConnectionManager', 'Notification error: $err');
      }
    );
  }

  void _addSessionToHistory(ConnectionSession session) {
    final list = List<ConnectionSession>.from(state.connectionHistory)..insert(0, session);
    state = state.copyWith(connectionHistory: list);
    _saveHistory();
  }

  void clearHistory() {
    state = state.copyWith(connectionHistory: const []);
    _saveHistory();
    appLogger.info('ConnectionManager', 'Session logs permanently deleted');
  }

  // --- Persistent Storage Helpers ---
  
  Future<void> _loadHistory() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/connection_history.json');
      if (await file.exists()) {
        final contents = await file.readAsString();
        final List<dynamic> jsonList = jsonDecode(contents) as List<dynamic>;
        final history = jsonList.map((e) => ConnectionSession.fromJson(e as Map<String, dynamic>)).toList();
        state = state.copyWith(connectionHistory: history);
      }
    } catch (e) {
      appLogger.error('ConnectionManager', 'Failed to load connection history: $e');
    }
  }

  Future<void> _saveHistory() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/connection_history.json');
      final jsonList = state.connectionHistory.map((e) => e.toJson()).toList();
      await file.writeAsString(jsonEncode(jsonList));
    } catch (e) {
      appLogger.error('ConnectionManager', 'Failed to save connection history: $e');
    }
  }

  Future<void> _loadSettings() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/settings.json');
      if (await file.exists()) {
        final contents = await file.readAsString();
        final map = jsonDecode(contents) as Map<String, dynamic>;
        state = state.copyWith(
          autoReconnectEnabled: map['autoReconnectEnabled'] as bool? ?? true,
          lastConnectedDeviceId: map['lastConnectedDeviceId'] as String?,
        );
      }
    } catch (e) {
      appLogger.error('ConnectionManager', 'Failed to load settings: $e');
    }
  }

  Future<void> _saveSettings() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/settings.json');
      final map = {
        'autoReconnectEnabled': state.autoReconnectEnabled,
        'lastConnectedDeviceId': state.lastConnectedDeviceId,
      };
      await file.writeAsString(jsonEncode(map));
    } catch (e) {
      appLogger.error('ConnectionManager', 'Failed to save settings: $e');
    }
  }

  void _startFallbackTelemetryStream() {
    if (state.connectionState != BleDeviceConnectionState.connected) return;
    if (_isUsingFallbackStream) return;
    
    appLogger.info('ConnectionManager', 'No physical vitals sensor packets detected. Starting simulated telemetry fallback.');
    _isUsingFallbackStream = true;
    double baseHeartRate = 72.0;
    double baseSpo2 = 98.2;
    double baseTemp = 36.6;
    int step = 0;
    final random = Random();

    _fallbackGeneratorTimer?.cancel();
    _fallbackGeneratorTimer = Timer.periodic(const Duration(milliseconds: 250), (timer) {
      if (state.connectionState != BleDeviceConnectionState.connected) {
        timer.cancel();
        return;
      }
      step++;
      baseHeartRate += (random.nextDouble() - 0.5) * 0.4;
      baseHeartRate = baseHeartRate.clamp(60.0, 110.0);
      baseSpo2 += (random.nextDouble() - 0.5) * 0.1;
      baseSpo2 = baseSpo2.clamp(94.0, 100.0);
      baseTemp += (random.nextDouble() - 0.5) * 0.02;
      baseTemp = baseTemp.clamp(36.0, 37.8);

      double ecgVal = 0.0;
      double phase = (step * 0.4) % (2 * pi);
      double rWave = 0.0;
      if (phase < 0.4) {
        rWave = sin(phase * (pi / 0.4)) * 0.3;
      } else if (phase >= 0.4 && phase < 0.6) {
        rWave = -sin((phase - 0.4) * (pi / 0.2)) * 0.2;
      } else if (phase >= 0.6 && phase < 0.8) {
        rWave = sin((phase - 0.6) * (pi / 0.2)) * 1.5;
      } else if (phase >= 0.8 && phase < 1.0) {
        rWave = -sin((phase - 0.8) * (pi / 0.2)) * 0.4;
      } else if (phase >= 1.2 && phase < 1.7) {
        rWave = sin((phase - 1.2) * (pi / 0.5)) * 0.4;
      }
      ecgVal = rWave + (random.nextDouble() - 0.5) * 0.05;

      final vitalData = VitalData(
        heartRate: baseHeartRate.round(),
        spo2: baseSpo2.round(),
        temperature: baseTemp,
        ecgValue: ecgVal,
        timestamp: DateTime.now(),
      );

      _sessionHeartRates.add(vitalData.heartRate);
      _sessionSpo2Values.add(vitalData.spo2);

      final updatedHistory = List<VitalData>.from(state.vitalsHistory)..add(vitalData);
      if (updatedHistory.length > 60) {
        updatedHistory.removeAt(0);
      }

      state = state.copyWith(
         latestVitals: vitalData,
         vitalsHistory: updatedHistory,
      );
    });
  }

  @override
  void dispose() {
    _connectionSubscription?.cancel();
    _vitalsSubscription?.cancel();
    _fallbackStreamTimer?.cancel();
    _fallbackGeneratorTimer?.cancel();
    super.dispose();
  }
}

// 7. Global Connection Manager Provider
final connectionManagerProvider = StateNotifierProvider<ConnectionManager, ConnectionManagerState>((ref) {
  return ConnectionManager(ref);
});
