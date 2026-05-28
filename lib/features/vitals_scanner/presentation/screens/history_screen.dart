import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:blevitalscanner/core/theme/app_theme.dart';
import '../providers/ble_providers.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  String _formatDuration(Duration d) {
    if (d.inSeconds < 60) return '${d.inSeconds}s';
    final minutes = d.inMinutes;
    final seconds = d.inSeconds.remainder(60);
    return '${minutes}m ${seconds}s';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyState = ref.watch(connectionManagerProvider);
    final history = historyState.connectionHistory;

    return Scaffold(
      body: Container(
        decoration: AppTheme.premiumGradients(context),
        child: SafeArea(
          child: Column(
            children: [
              // Header
              _buildHeader(context, ref, history.isNotEmpty),

              Expanded(
                child: history.isEmpty
                    ? _buildEmptyState()
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        itemCount: history.length,
                        itemBuilder: (context, index) {
                          final session = history[index];
                          final dateStr = DateFormat('MMM dd, yyyy  •  HH:mm').format(session.connectedAt);
                          
                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: AppTheme.glassCardDecoration(),
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        session.deviceName,
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.textPrimary),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: (session.isSimulated ? AppTheme.primary : AppTheme.secondary).withOpacity(0.12),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: (session.isSimulated ? AppTheme.primary : AppTheme.secondary).withOpacity(0.3),
                                          width: 1,
                                        ),
                                      ),
                                      child: Text(
                                        session.isSimulated ? 'SIMULATED' : 'BLE DEVICE',
                                        style: TextStyle(
                                          color: session.isSimulated ? AppTheme.primary : AppTheme.secondary,
                                          fontSize: 8,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  session.deviceId,
                                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 11, fontFamily: 'monospace'),
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    const Icon(Icons.calendar_today, size: 14, color: AppTheme.textMuted),
                                    const SizedBox(width: 6),
                                    Text(
                                      dateStr,
                                      style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                                    ),
                                    const Spacer(),
                                    const Icon(Icons.timer_outlined, size: 14, color: AppTheme.textMuted),
                                    const SizedBox(width: 6),
                                    Text(
                                      _formatDuration(session.sessionDuration),
                                      style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                                const Divider(height: 24),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                                  children: [
                                    _buildMetricBadge(
                                      icon: Icons.favorite,
                                      value: session.avgHeartRate > 0 ? '${session.avgHeartRate} bpm' : '--',
                                      label: 'Avg Heart Rate',
                                      color: AppTheme.danger,
                                    ),
                                    _buildMetricBadge(
                                      icon: Icons.water_drop,
                                      value: session.avgSpo2 > 0 ? '${session.avgSpo2}%' : '--',
                                      label: 'Avg Oxygen',
                                      color: AppTheme.primary,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, WidgetRef ref, bool hasItems) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios, color: AppTheme.primary, size: 24),
                onPressed: () {
                  context.pop();
                },
              ),
              Text(
                'Session History',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          if (hasItems)
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined, color: AppTheme.danger, size: 28),
              tooltip: 'Clear history log',
              onPressed: () {
                // Confirm clear
                showDialog(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Clear History'),
                    content: const Text('Are you sure you want to permanently delete all connection logs? This cannot be undone.'),
                    backgroundColor: AppTheme.surface,
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
                      ),
                      TextButton(
                        onPressed: () {
                          ref.read(connectionManagerProvider.notifier).clearHistory();
                          Navigator.pop(context);
                        },
                        child: const Text('Delete All', style: TextStyle(color: AppTheme.danger)),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildMetricBadge({
    required IconData icon,
    required String value,
    required String label,
    required Color color,
  }) {
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 16),
            const SizedBox(width: 6),
            Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.textPrimary),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: AppTheme.textMuted),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.history_toggle_off, size: 64, color: AppTheme.textMuted.withOpacity(0.3)),
          const SizedBox(height: 16),
          const Text(
            'No Connection History',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          const Padding(
            padding: const EdgeInsets.symmetric(horizontal: 48),
            child: Text(
              'Once you scan and connect to a vitals patch, your live streaming sessions will be archived here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.textMuted, fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
