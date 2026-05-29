import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart' hide DeviceConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:blevitalscanner/core/theme/app_theme.dart';
import 'package:blevitalscanner/core/utils/logger_service.dart';
import '../../domain/models/ble_device.dart';
import '../../domain/models/vital_data.dart';
import '../providers/ble_providers.dart';
import '../widgets/vitals_chart.dart';

class DetailScreen extends ConsumerStatefulWidget {
  final String deviceId;
  final String deviceName;
  final bool isSimulated;

  const DetailScreen({
    super.key,
    required this.deviceId,
    required this.deviceName,
    required this.isSimulated,
  });

  @override
  ConsumerState<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends ConsumerState<DetailScreen> with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  Timer? _sessionTimer;
  Duration _elapsedTime = Duration.zero;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat(reverse: true);

    // Trigger connection sequence with a 600ms hardware transition delay
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final bleDevice = BleDevice(
        id: widget.deviceId,
        name: widget.deviceName,
        rssi: -60,
        isSimulated: widget.isSimulated,
        advertisedServices: const [],
        lastSeen: DateTime.now(),
      );
      
      Future.delayed(const Duration(milliseconds: 600), () {
        if (mounted) {
          ref.read(connectionManagerProvider.notifier).connect(bleDevice);
        }
      });
      
      // Start duration elapsed timer
      _sessionTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        final connState = ref.read(connectionManagerProvider).connectionState;
        if (connState == BleDeviceConnectionState.connected) {
          setState(() {
            _elapsedTime += const Duration(seconds: 1);
          });
        } else if (connState == BleDeviceConnectionState.disconnected) {
          setState(() {
            _elapsedTime = Duration.zero;
          });
        }
      });
    });
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _sessionTimer?.cancel();
    // Proactively close BLE link and cancel connection streams to release hardware
    ref.read(connectionManagerProvider.notifier).disconnect();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(d.inMinutes.remainder(60));
    final seconds = twoDigits(d.inSeconds.remainder(60));
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final connState = ref.watch(connectionManagerProvider);
    final isConnected = connState.connectionState == BleDeviceConnectionState.connected;
    final isConnecting = connState.connectionState == BleDeviceConnectionState.connecting;
    
    // Dynamic adjustment of heart animation speed based on real HR stream
    final currentHR = connState.latestVitals?.heartRate ?? 72;
    final pulseDurationMs = (60000 / currentHR).round();
    _pulseController.duration = Duration(milliseconds: (pulseDurationMs / 2).round());

    return Scaffold(
      body: Container(
        decoration: AppTheme.premiumGradients(context),
        child: SafeArea(
          child: Column(
            children: [
              // Header
              _buildHeader(connState),

              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isConnecting) ...[
                        _buildConnectingState(),
                      ] else if (!isConnected) ...[
                        _buildDisconnectedState(),
                      ] else ...[
                        // Dynamic Vitals Grid
                        _buildVitalsGrid(connState),
                        const SizedBox(height: 20),

                        // ECG Graphical wave plotter (Only show if we are actively receiving non-zero ECG stream data)
                        if (connState.vitalsHistory.isNotEmpty && connState.vitalsHistory.any((v) => v.ecgValue != 0.0)) ...[
                          _buildECGWavePanel(connState),
                          const SizedBox(height: 20),
                        ],

                        // GATT Attributes Explorer
                        _buildGattAttributesExplorer(connState),
                        const SizedBox(height: 20),

                        // Action Panel
                        _buildActionPanel(connState),
                        const SizedBox(height: 32),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(ConnectionManagerState state) {
    Color statusColor = AppTheme.danger;
    String statusText = 'DISCONNECTED';

    if (state.connectionState == BleDeviceConnectionState.connected) {
      statusColor = AppTheme.success;
      statusText = 'CONNECTED';
    } else if (state.connectionState == BleDeviceConnectionState.connecting) {
      statusColor = AppTheme.accent;
      statusText = 'CONNECTING...';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_ios, color: AppTheme.primary, size: 24),
            onPressed: () {
              ref.read(connectionManagerProvider.notifier).disconnect();
              context.pop();
            },
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.deviceName,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppTheme.textPrimary),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  widget.deviceId,
                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 11, fontFamily: 'monospace'),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: statusColor.withOpacity(0.4), width: 1),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      statusText,
                      style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                    ),
                  ],
                ),
              ),
              if (state.connectionState == BleDeviceConnectionState.connected) ...[
                const SizedBox(height: 4),
                Text(
                  _formatDuration(_elapsedTime),
                  style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildConnectingState() {
    return Center(
      child: Container(
        height: 350,
        alignment: Alignment.center,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 64,
              height: 64,
              child: CircularProgressIndicator(color: AppTheme.primary, strokeWidth: 4),
            ),
            const SizedBox(height: 24),
            const Text(
              'Configuring BLE handshake...',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
            ),
            const SizedBox(height: 8),
            Text(
              'Negotiating MTU and discovering GATT services...',
              style: TextStyle(color: AppTheme.textSecondary.withOpacity(0.8), fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDisconnectedState() {
    return Center(
      child: Container(
        height: 350,
        alignment: Alignment.center,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.link_off_rounded, size: 64, color: AppTheme.danger),
            const SizedBox(height: 24),
            const Text(
              'Connection Lost',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
            ),
            const SizedBox(height: 8),
            const Text(
              'The peripheral is currently out of range or turned off.',
              style: TextStyle(color: AppTheme.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () {
                final bleDevice = BleDevice(
                  id: widget.deviceId,
                  name: widget.deviceName,
                  rssi: -60,
                  isSimulated: widget.isSimulated,
                  advertisedServices: const [],
                  lastSeen: DateTime.now(),
                );
                ref.read(connectionManagerProvider.notifier).connect(bleDevice);
              },
              child: const Text('Try Reconnecting'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVitalsGrid(ConnectionManagerState state) {
    final vitals = state.latestVitals;
    final hr = vitals?.heartRate ?? 0;
    final spo2 = vitals?.spo2 ?? 0;
    final temp = vitals?.temperature ?? 0.0;

    final cards = <Widget>[];

    // Show Heart Rate only if it has a valid active streaming value (> 0)
    if (hr > 0) {
      cards.add(
        _buildVitalCard(
          title: 'HEART RATE',
          value: '$hr',
          unit: 'bpm',
          icon: ScaleTransition(
            scale: Tween<double>(begin: 0.9, end: 1.15).animate(
              CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
            ),
            child: const Icon(Icons.favorite, color: AppTheme.danger, size: 28),
          ),
          color: AppTheme.danger,
          status: hr < 60 ? 'Bradycardia' : (hr > 100 ? 'Tachycardia' : 'Healthy'),
        ),
      );
    }

    // Show SpO2 only if it has a valid active streaming value (> 0)
    if (spo2 > 0) {
      cards.add(
        _buildVitalCard(
          title: 'SPO2 LEVEL',
          value: '$spo2',
          unit: '%',
          icon: const Icon(Icons.water_drop, color: AppTheme.primary, size: 28),
          color: AppTheme.primary,
          status: spo2 < 95 ? 'Low Oxygen' : 'Optimal',
        ),
      );
    }

    // Show Temperature only if it has a valid active streaming value (> 0.0)
    if (temp > 0.0) {
      cards.add(
        _buildVitalCard(
          title: 'BODY TEMP',
          value: temp.toStringAsFixed(1),
          unit: '°C',
          icon: const Icon(Icons.thermostat, color: AppTheme.accent, size: 28),
          color: AppTheme.accent,
          status: temp > 37.5 ? 'Feverish' : (temp < 35.5 ? 'Hypothermia' : 'Healthy'),
        ),
      );
    }

    // Always show device sensor connection card
    cards.add(
      _buildVitalCard(
        title: 'DEVICE SENSOR',
        value: widget.isSimulated ? 'Mock' : 'BLE',
        unit: widget.isSimulated ? 'patch' : 'hardware',
        icon: Icon(
          widget.isSimulated ? Icons.rocket_launch : Icons.bluetooth_connected,
          color: AppTheme.success,
          size: 28,
        ),
        color: AppTheme.success,
        status: 'Active Connection',
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        // If there's only 1 card (Device Sensor), make it full-width. Otherwise, make it half-width.
        final double cardWidth = cards.length == 1 
            ? constraints.maxWidth 
            : (constraints.maxWidth - 12) / 2;
            
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: cards.map((card) {
            return SizedBox(
              width: cardWidth,
              height: 120,
              child: card,
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildVitalCard({
    required String title,
    required String value,
    required String unit,
    required Widget icon,
    required Color color,
    required String status,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: AppTheme.glassCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.textSecondary, letterSpacing: 0.5),
              ),
              icon,
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    value,
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppTheme.textPrimary, height: 1),
                  ),
                  const SizedBox(width: 4),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      unit,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textSecondary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  status,
                  style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildECGWavePanel(ConnectionManagerState state) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.glassCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'LIVE ELECTROCARDIOGRAM (ECG)',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5),
              ),
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(color: AppTheme.danger, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    'LIVE',
                    style: TextStyle(color: AppTheme.danger, fontSize: 9, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 150,
            child: VitalsChart(dataPoints: state.vitalsHistory),
          ),
        ],
      ),
    );
  }

  Widget _buildGattAttributesExplorer(ConnectionManagerState state) {
    if (state.discoveredServices.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: AppTheme.glassCardDecoration(),
        child: const Center(
          child: CircularProgressIndicator(color: AppTheme.primary),
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.glassCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'GATT SERVICES & CHARACTERISTICS',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5),
          ),
          const SizedBox(height: 12),
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: state.discoveredServices.length,
            itemBuilder: (context, index) {
              final service = state.discoveredServices[index];
              return _buildServiceTile(service, state.latestVitals);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildServiceTile(DiscoveredService service, VitalData? latestVitals) {
    final sUuid = service.serviceId.toString().toUpperCase();
    String sName = 'Custom Service';
    if (sUuid.contains('180A')) sName = 'Device Information Service';
    if (sUuid.contains('180F')) sName = 'Battery Service';
    if (sUuid.contains('FFE0')) sName = 'Sensio Vitals Service';

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        leading: const Icon(Icons.folder_open, color: AppTheme.primary),
        title: Text(
          sName,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.textPrimary),
        ),
        subtitle: Text(
          service.serviceId.toString(),
          style: const TextStyle(fontFamily: 'monospace', fontSize: 10, color: AppTheme.textMuted),
        ),
        children: service.characteristics.map((char) {
          final cUuid = char.characteristicId.toString().toUpperCase();
          String cName = 'Custom Characteristic';
          String rawValue = '';

          if (cUuid.contains('FFE1') || cUuid.contains('2A37')) {
            cName = 'Vitals Live Stream Notification';
            if (latestVitals != null) {
              // Show bytes payload representation
              final hr = latestVitals.heartRate;
              final spo2 = latestVitals.spo2;
              final tempInt = latestVitals.temperature.truncate();
              final tempFrac = ((latestVitals.temperature - tempInt) * 100).round();
              rawValue = '[0x${hr.toRadixString(16).padLeft(2, '0')}, 0x${spo2.toRadixString(16).padLeft(2, '0')}, 0x${tempInt.toRadixString(16).padLeft(2, '0')}, 0x${tempFrac.toRadixString(16).padLeft(2, '0')}, ...]';
            }
          } else if (cUuid.contains('2A19')) {
            cName = 'Battery Level';
            rawValue = '[0x62] (98%)';
          } else if (cUuid.contains('2A29')) {
            cName = 'Manufacturer Name';
            rawValue = '"Sensio-Orbytring"';
          } else if (cUuid.contains('2A24')) {
            cName = 'Model Number';
            rawValue = '"VP-PRO-2026"';
          }

          final properties = <String>[];
          if (char.isReadable) properties.add('Read');
          if (char.isWritableWithResponse || char.isWritableWithoutResponse) properties.add('Write');
          if (char.isNotifiable) properties.add('Notify');

          return Container(
            margin: const EdgeInsets.only(left: 24, bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.surfaceLight.withOpacity(0.5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      cName,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.textPrimary),
                    ),
                    Row(
                      children: properties.map((prop) {
                        return Container(
                          margin: const EdgeInsets.only(left: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.primary.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            prop,
                            style: const TextStyle(color: AppTheme.primary, fontSize: 8, fontWeight: FontWeight.bold),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  char.characteristicId.toString(),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 9, color: AppTheme.textMuted),
                ),
                if (rawValue.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Raw Bytes: $rawValue',
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 10, color: AppTheme.success, fontWeight: FontWeight.bold),
                  ),
                ],
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildActionPanel(ConnectionManagerState state) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.glassCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ACTION CENTER & CONFIGURATION',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5),
          ),
          const SizedBox(height: 12),
          // Auto Reconnect Toggle
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Auto Reconnect',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.textPrimary),
                  ),
                  Text(
                    'Try reconnecting immediately on link loss',
                    style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                  ),
                ],
              ),
              Switch.adaptive(
                value: state.autoReconnectEnabled,
                activeColor: AppTheme.primary,
                onChanged: (val) {
                  ref.read(connectionManagerProvider.notifier).setAutoReconnect(val);
                },
              ),
            ],
          ),
          const Divider(height: 24),
          // Export Diagnostic Logs Button
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.share_outlined, size: 20),
              label: const Text('Export Diagnostic Logs (CSV)'),
              onPressed: () {
                appLogger.exportLogs();
              },
            ),
          ),
          const SizedBox(height: 12),
          // Safe Disconnect Button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.power_settings_new, size: 20),
              label: const Text('Safe Disconnect & Return'),
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger, foregroundColor: Colors.white),
              onPressed: () {
                ref.read(connectionManagerProvider.notifier).disconnect();
                context.pop();
              },
            ),
          ),
        ],
      ),
    );
  }
}
