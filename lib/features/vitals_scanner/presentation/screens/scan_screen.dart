import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart' hide DeviceConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:blevitalscanner/core/theme/app_theme.dart';
import 'package:blevitalscanner/core/utils/logger_service.dart';
import '../../domain/models/ble_device.dart';
import '../providers/ble_providers.dart';
import '../widgets/rssi_indicator.dart';

class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key});

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen> with SingleTickerProviderStateMixin {
  late AnimationController _radarController;
  final TextEditingController _searchController = TextEditingController();
  Timer? _autoStopScanTimer;
  Timer? _countdownTimer;
  
  bool _isScanning = false;
  int _rssiFilter = -100; // -100 to -40
  int _scanSecondsRemaining = 60; // 60 seconds (1 minute) convenient & under 1.5 min
  bool _namedOnlyFilter = true; // Hide blank tracking beacons by default
  bool _vitalsOnlyFilter = false; // Filter strictly for vitals sensors
  
  @override
  void initState() {
    super.initState();
    _radarController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
    
    // Auto-trigger permission check and start scanning after load
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _checkAndRequestPermissionsOnStartup();
      _startScanning();
    });
  }

  @override
  void dispose() {
    _radarController.dispose();
    _searchController.dispose();
    _autoStopScanTimer?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkAndRequestPermissionsOnStartup() async {
    try {
      final statusLocation = await Permission.location.request();
      await Permission.bluetoothScan.request();
      await Permission.bluetoothConnect.request();
      
      // Sequential check to prevent Android OS permission dialog failure
      if (statusLocation.isGranted) {
        await Permission.locationAlways.request();
      }
    } catch (e) {
      appLogger.error('StartupPermissions', 'Error requesting startup permissions: $e');
    }
  }

  Future<void> _requestPermissionsAndStartScan() async {
    final simulation = ref.read(simulationModeProvider);
    
    if (simulation) {
      // In simulation mode, we don't need real device permissions, just start scanning!
      _startScanning();
      return;
    }

    // Check active Bluetooth hardware and location status first
    final status = ref.read(bleStatusStreamProvider).value ?? BleStatus.unknown;
    if (status == BleStatus.poweredOff || status == BleStatus.locationServicesDisabled) {
      _showBluetoothDisabledDialog(status);
      return;
    }

    // Check if already granted to avoid double prompts
    final hasLocation = await Permission.location.isGranted;
    final hasBtScan = await Permission.bluetoothScan.isGranted;
    final hasBtConnect = await Permission.bluetoothConnect.isGranted;

    if (hasLocation && hasBtScan && hasBtConnect) {
      _startScanning();
      return;
    }

    final statusLocation = await Permission.location.request();
    final statusBluetoothScan = await Permission.bluetoothScan.request();
    final statusBluetoothConnect = await Permission.bluetoothConnect.request();
    
    if (statusLocation.isGranted) {
      await Permission.locationAlways.request();
    }

    if (statusLocation.isGranted && statusBluetoothScan.isGranted && statusBluetoothConnect.isGranted) {
      // Re-verify hardware state after permissions are granted
      final postPermissionStatus = ref.read(bleStatusStreamProvider).value ?? BleStatus.unknown;
      if (postPermissionStatus == BleStatus.poweredOff || postPermissionStatus == BleStatus.locationServicesDisabled) {
        _showBluetoothDisabledDialog(postPermissionStatus);
        return;
      }
      _startScanning();
    } else {
      appLogger.error('Permissions', 'BLE & Location permissions not fully granted.');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Permissions required to scan for real devices. Toggle "Simulation Mode" to try without physical hardware!'),
            backgroundColor: AppTheme.danger,
            duration: Duration(seconds: 5),
          ),
        );
      }
    }
  }

  void _showBluetoothDisabledDialog(BleStatus status) {
    String title = 'Bluetooth Disabled';
    String message = 'Please turn on Bluetooth to scan for real devices.';
    IconData icon = Icons.bluetooth_disabled_rounded;
    Color iconColor = AppTheme.danger;

    if (status == BleStatus.locationServicesDisabled) {
      title = 'Location Services Off';
      message = 'Android requires Location Services to be enabled to perform BLE scanning. Please turn on Location services in your quick settings panel or settings app.';
      icon = Icons.location_off_rounded;
      iconColor = AppTheme.warning;
    } else if (status == BleStatus.unauthorized) {
      title = 'Permissions Required';
      message = 'Bluetooth permissions are missing or unauthorized. Please grant Location and Bluetooth permissions in App Settings.';
      icon = Icons.gpp_maybe_rounded;
      iconColor = AppTheme.danger;
    } else if (status == BleStatus.poweredOff) {
      title = 'Bluetooth Powered Off';
      message = 'Your phone\'s Bluetooth is turned off. Please open your quick settings panel and turn on Bluetooth to connect to physical vitals monitors.';
      icon = Icons.bluetooth_disabled_rounded;
      iconColor = AppTheme.danger;
    }

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          backgroundColor: AppTheme.surface,
          title: Row(
            children: [
              Icon(icon, color: iconColor, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            message,
            style: const TextStyle(color: AppTheme.textSecondary, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                'Cancel',
                style: TextStyle(color: AppTheme.textMuted, fontWeight: FontWeight.bold),
              ),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(context).pop();
                await openAppSettings();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Open Settings'),
            ),
          ],
        );
      },
    );
  }

  void _startScanning() {
    _autoStopScanTimer?.cancel();
    _countdownTimer?.cancel();

    // Check BLE hardware status for Real Mode
    final simulation = ref.read(simulationModeProvider);
    if (!simulation) {
      final status = ref.read(bleStatusStreamProvider).value ?? BleStatus.unknown;
      if (status != BleStatus.ready && status != BleStatus.unknown) {
        _showBluetoothDisabledDialog(status);
        return;
      }
    }

    setState(() {
      _isScanning = true;
      _scanSecondsRemaining = 60; // 60 seconds scanning window (1 min)
      _radarController.repeat();
    });
    
    ref.read(bleRepositoryProvider).startScan([]);
    appLogger.info('Scanner', 'Started scanning...');

    // Start 1-second countdown ticker
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_scanSecondsRemaining > 1) {
        setState(() {
          _scanSecondsRemaining--;
        });
      } else {
        _stopScanning(autoStopped: true);
      }
    });
  }

  void _stopScanning({bool autoStopped = false}) {
    _autoStopScanTimer?.cancel();
    _autoStopScanTimer = null;
    _countdownTimer?.cancel();
    _countdownTimer = null;

    setState(() {
      _isScanning = false;
      _radarController.stop();
    });
    
    ref.read(bleRepositoryProvider).stopScan();
    appLogger.info('Scanner', 'Stopped scanning.');

    if (autoStopped && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Scan complete. Tap the radar button to scan again.'),
          backgroundColor: AppTheme.info,
          duration: Duration(seconds: 3),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSimulated = ref.watch(simulationModeProvider);
    final bleStatusAsync = ref.watch(bleStatusStreamProvider);
    final scanResultsAsync = ref.watch(scanResultsStreamProvider);

    return Scaffold(
      body: Container(
        decoration: AppTheme.premiumGradients(context),
        child: SafeArea(
          child: Column(
            children: [
              // Header
              _buildHeader(isSimulated),
              
              // Bluetooth State Banner
              bleStatusAsync.when(
                data: (status) => _buildBleStatusBanner(status),
                error: (e, _) => Container(),
                loading: () => Container(),
              ),

              // Filter Controls
              _buildFilterSection(),
              
              // Custom Filter Chips
              _buildFilterChips(),

              // Devices List
              Expanded(
                child: scanResultsAsync.when(
                  data: (devices) {
                    final filtered = devices.where((device) {
                      final matchesSearch = device.name.toLowerCase().contains(_searchController.text.toLowerCase()) ||
                          device.id.toLowerCase().contains(_searchController.text.toLowerCase());
                      
                      final matchesRssi = device.rssi >= _rssiFilter;
                      
                      // Hide nameless/blank tracker beacons if "Named Only" is active
                      final matchesNamed = !_namedOnlyFilter || (device.name != 'Unknown Device' && device.name.trim().isNotEmpty);
                      
                      // Filter down to vitals monitors or devices advertising custom UUIDs
                      final isVitals = device.name.toLowerCase().contains('vital') || 
                          device.name.toLowerCase().contains('mock') || 
                          device.name.toLowerCase().contains('test') || 
                          device.name.toLowerCase().contains('patch') || 
                          device.advertisedServices.any((uuid) => 
                              uuid.toString().toUpperCase().contains('FFE0') || 
                              uuid.toString().toUpperCase().contains('180D'));
                      
                      final matchesVitalsOnly = !_vitalsOnlyFilter || isVitals;

                      return matchesSearch && matchesRssi && matchesNamed && matchesVitalsOnly;
                    }).toList();

                    if (filtered.isEmpty) {
                      return _buildEmptyState();
                    }

                    return Column(
                      children: [
                        if (_isScanning)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: AppTheme.primary.withOpacity(0.08),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppTheme.primary.withOpacity(0.25),
                                  width: 1.0,
                                ),
                              ),
                              child: Row(
                                children: [
                                  const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.0,
                                      color: AppTheme.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    'Scanning active... ${_scanSecondsRemaining}s left',
                                    style: const TextStyle(
                                      color: AppTheme.primary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const Spacer(),
                                  SizedBox(
                                    width: 80,
                                    height: 4,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(2),
                                      child: LinearProgressIndicator(
                                        value: _scanSecondsRemaining / 60,
                                        color: AppTheme.primary,
                                        backgroundColor: AppTheme.surfaceLight,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        Expanded(
                          child: ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                            itemCount: filtered.length,
                            itemBuilder: (context, index) {
                              return _buildDeviceItem(filtered[index]);
                            },
                          ),
                        ),
                      ],
                    );
                  },
                  loading: () => const Center(
                    child: CircularProgressIndicator(color: AppTheme.primary),
                  ),
                  error: (err, _) => Center(
                    child: Text('Error: $err', style: const TextStyle(color: AppTheme.danger)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.large(
        onPressed: () {
          if (_isScanning) {
            _stopScanning();
          } else {
            _requestPermissionsAndStartScan();
          }
        },
        backgroundColor: AppTheme.primary,
        foregroundColor: Colors.black,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: AnimatedBuilder(
          animation: _radarController,
          builder: (context, child) {
            return Transform.rotate(
              angle: _isScanning ? _radarController.value * 2 * 3.1415 : 0.0,
              child: Icon(
                _isScanning ? Icons.sync : Icons.radar,
                size: 32,
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader(bool isSimulated) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Vitals Scanner',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                      ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  isSimulated ? 'Simulation Active' : 'Real BLE Mode Active',
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Connection History Navigation
              IconButton(
                icon: const Icon(Icons.history_outlined, size: 26, color: AppTheme.primary),
                tooltip: 'Connection History',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () {
                  context.push('/history');
                },
              ),
              const SizedBox(width: 10),
              // Simulation Toggle Widget
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceLight,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.bolt, size: 16, color: AppTheme.accent),
                    const SizedBox(width: 2),
                    Switch.adaptive(
                      value: isSimulated,
                      activeColor: AppTheme.primary,
                      onChanged: (value) {
                        _stopScanning();
                        ref.read(simulationModeProvider.notifier).state = value;
                        appLogger.info('App', 'Switched BLE Mode: ${value ? "Simulated" : "Real"}');
                        Future.delayed(const Duration(milliseconds: 100), () {
                          if (value) {
                            // If toggled ON (simulation), start scanning directly with NO permission prompts!
                            _startScanning();
                          } else {
                            // If toggled OFF (real BLE), check/request permissions and start scanning!
                            _requestPermissionsAndStartScan();
                          }
                        });
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBleStatusBanner(BleStatus status) {
    if (status == BleStatus.ready) return const SizedBox.shrink();

    String message = 'Bluetooth is currently unavailable.';
    Color color = AppTheme.danger;

    if (status == BleStatus.poweredOff) {
      message = 'Please turn on Bluetooth to scan for physical vitals devices.';
      color = AppTheme.warning;
    } else if (status == BleStatus.unauthorized) {
      message = 'Bluetooth permissions are missing or unauthorized.';
    } else if (status == BleStatus.locationServicesDisabled) {
      message = 'Please enable Location Services to perform BLE scanning.';
      color = AppTheme.warning;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: color.withOpacity(0.15),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: color, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterSection() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.surface.withOpacity(0.6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.surfaceLight.withOpacity(0.5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.search, color: AppTheme.textMuted, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _searchController,
              decoration: const InputDecoration(
                hintText: 'Search by device name...',
                hintStyle: TextStyle(color: AppTheme.textMuted, fontSize: 14),
                border: InputBorder.none,
              ),
              style: const TextStyle(color: AppTheme.textPrimary, fontSize: 14),
              onChanged: (_) {
                setState(() {});
              },
            ),
          ),
          if (_searchController.text.isNotEmpty)
            GestureDetector(
              onTap: () {
                _searchController.clear();
                setState(() {});
              },
              child: const Icon(Icons.close, color: AppTheme.textMuted, size: 18),
            ),
          const SizedBox(width: 8),
          PopupMenuButton<int>(
            icon: const Icon(Icons.filter_list, color: AppTheme.primary, size: 22),
            tooltip: 'Filter by RSSI',
            onSelected: (val) {
              setState(() {
                _rssiFilter = val;
              });
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: -100, child: Text('Show All Devices')),
              const PopupMenuItem(value: -80, child: Text('RSSI >= -80 dBm (Strong & Medium)')),
              const PopupMenuItem(value: -65, child: Text('RSSI >= -65 dBm (Strong Only)')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChips() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            // 1. Hide Nameless Chip
            GestureDetector(
              onTap: () {
                setState(() {
                  _namedOnlyFilter = !_namedOnlyFilter;
                });
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _namedOnlyFilter 
                      ? AppTheme.primary.withOpacity(0.12) 
                      : AppTheme.surfaceLight.withOpacity(0.4),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _namedOnlyFilter 
                        ? AppTheme.primary.withOpacity(0.4) 
                        : AppTheme.surfaceLight,
                    width: 1.5,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _namedOnlyFilter ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                      size: 14,
                      color: _namedOnlyFilter ? AppTheme.primary : AppTheme.textMuted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Named Devices',
                      style: TextStyle(
                        color: _namedOnlyFilter ? AppTheme.primary : AppTheme.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            // 2. Vitals Sensors Only Chip
            GestureDetector(
              onTap: () {
                setState(() {
                  _vitalsOnlyFilter = !_vitalsOnlyFilter;
                });
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _vitalsOnlyFilter 
                      ? AppTheme.secondary.withOpacity(0.12) 
                      : AppTheme.surfaceLight.withOpacity(0.4),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _vitalsOnlyFilter 
                        ? AppTheme.secondary.withOpacity(0.4) 
                        : AppTheme.surfaceLight,
                    width: 1.5,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _vitalsOnlyFilter ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                      size: 14,
                      color: _vitalsOnlyFilter ? AppTheme.secondary : AppTheme.textMuted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Vitals Sensors Only',
                      style: TextStyle(
                        color: _vitalsOnlyFilter ? AppTheme.secondary : AppTheme.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeviceItem(BleDevice device) {
    final isVP = device.name.contains('VitalPatch');
    final activeColor = device.isSimulated ? AppTheme.primary : AppTheme.secondary;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: AppTheme.glassCardDecoration(
        borderAccent: device.connectionState == BleDeviceConnectionState.connected
            ? AppTheme.success
            : null,
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        leading: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: activeColor.withOpacity(0.12),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: activeColor.withOpacity(0.3), width: 1.5),
          ),
          child: Icon(
            isVP ? Icons.favorite : Icons.bluetooth,
            color: activeColor,
            size: 24,
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                device.name,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: AppTheme.textPrimary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (device.isSimulated)
              Container(
                margin: const EdgeInsets.only(left: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.primary.withOpacity(0.4), width: 1),
                ),
                child: const Text(
                  'SIMULATED',
                  style: TextStyle(
                    color: AppTheme.primary,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                device.id,
                style: const TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: 12,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(height: 6),
              RssiIndicator(rssi: device.rssi),
            ],
          ),
        ),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16, color: AppTheme.textSecondary),
        onTap: () {
          _stopScanning();
          context.pushNamed(
            'device_detail',
            pathParameters: {'id': device.id},
            queryParameters: {
              'name': device.name,
              'simulated': device.isSimulated.toString(),
            },
          );
        },
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // ShareIt / Xender Style Pulsing Wave Radar
          GestureDetector(
            onTap: () {
              if (_isScanning) {
                _stopScanning();
              } else {
                _requestPermissionsAndStartScan();
              }
            },
            child: PulsingRadar(isScanning: _isScanning),
          ),
          const SizedBox(height: 32),
          Text(
            _isScanning 
                ? 'Scanning active... ${_scanSecondsRemaining}s left' 
                : 'Radar Sleep Mode',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: AppTheme.textPrimary,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 48),
            child: Text(
              _isScanning 
                ? 'Make sure your BLE sensor is powered on and advertising. If you don\'t have hardware, toggle "Simulation Mode" in the top right!'
                : 'Tap the pulsing radar or the action button below to start searching.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 13, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// Concentric Wave Pulsing Radar Widget (ShareIt / Xender style)
// -------------------------------------------------------------
class PulsingRadar extends StatefulWidget {
  final bool isScanning;
  const PulsingRadar({super.key, required this.isScanning});

  @override
  State<PulsingRadar> createState() => _PulsingRadarState();
}

class _PulsingRadarState extends State<PulsingRadar> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    if (widget.isScanning) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant PulsingRadar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isScanning && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.isScanning && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // Generate scale using an easeOutQuart curve to simulate a fast burst that slows down
  double _getScale(double progress) {
    final double curved = 1.0 - pow(1.0 - progress, 4.0).toDouble();
    return 1.0 + (curved * 1.5); // expand up to 2.5x size
  }

  // Fade out opacity smoothly as the wave expands
  double _getOpacity(double progress) {
    return (1.0 - progress).clamp(0.0, 1.0);
  }

  // Core breathing scale cycle (two breaths per wave cycle)
  double _getCoreScale() {
    if (!widget.isScanning) return 1.0;
    return 1.0 + (sin(_controller.value * 2 * pi) * 0.06);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isScanning) {
      return Container(
        width: 140,
        height: 140,
        decoration: BoxDecoration(
          color: AppTheme.surfaceLight.withOpacity(0.5),
          shape: BoxShape.circle,
          border: Border.all(
            color: AppTheme.textMuted.withOpacity(0.25),
            width: 2.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            )
          ],
        ),
        child: const Icon(
          Icons.radar_rounded, 
          size: 58, 
          color: AppTheme.textMuted,
        ),
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return SizedBox(
          width: 320,
          height: 320,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Wave 3 (Staggered by 0.66)
              _buildWaveCircle((_controller.value + 0.66) % 1.0),
              
              // Wave 2 (Staggered by 0.33)
              _buildWaveCircle((_controller.value + 0.33) % 1.0),
              
              // Wave 1 (Inner/First wave)
              _buildWaveCircle(_controller.value),
              
              // Pulsing Center Core (Breathing animation)
              Transform.scale(
                scale: _getCoreScale(),
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    gradient: const RadialGradient(
                      center: Alignment(-0.2, -0.2),
                      radius: 0.8,
                      colors: [
                        AppTheme.primary,
                        Color(0xFF00BFFF),
                      ],
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.primary.withOpacity(0.55),
                        blurRadius: 25,
                        spreadRadius: 4,
                      ),
                      BoxShadow(
                        color: Colors.black.withOpacity(0.4),
                        blurRadius: 10,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.radar_rounded, 
                      size: 52, 
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildWaveCircle(double progress) {
    final scale = _getScale(progress);
    final opacity = _getOpacity(progress);

    return Transform.scale(
      scale: scale,
      child: Opacity(
        opacity: opacity,
        child: Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            // A premium glassmorphic border with a gradient transition from Cyan to Magenta
            border: Border.all(
              color: AppTheme.primary.withOpacity(0.4),
              width: 1.5,
            ),
            // Concentric soft glow
            boxShadow: [
              BoxShadow(
                color: Color.lerp(AppTheme.primary, AppTheme.secondary, progress)!
                    .withOpacity(0.12),
                blurRadius: 10,
                spreadRadius: 2,
              )
            ],
            // Gradient fill to give a rich wave structure
            gradient: RadialGradient(
              colors: [
                Color.lerp(AppTheme.primary, AppTheme.secondary, progress)!
                    .withOpacity(0.04),
                Color.lerp(AppTheme.primary, AppTheme.secondary, progress)!
                    .withOpacity(0.0),
              ],
              stops: const [0.75, 1.0],
            ),
          ),
        ),
      ),
    );
  }
}
