import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:blevitalscanner/core/theme/app_theme.dart';
import '../../domain/models/vital_data.dart';

class VitalsChart extends StatelessWidget {
  final List<VitalData> dataPoints;

  const VitalsChart({
    super.key,
    required this.dataPoints,
  });

  @override
  Widget build(BuildContext context) {
    if (dataPoints.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.query_stats, size: 48, color: AppTheme.primary.withOpacity(0.4)),
            const SizedBox(height: 12),
            const Text(
              'Waiting for streaming data...',
              style: TextStyle(color: AppTheme.textSecondary, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      );
    }

    // Convert vital history data to FlSpot coordinates
    final spots = <FlSpot>[];
    for (int i = 0; i < dataPoints.length; i++) {
      spots.add(FlSpot(i.toDouble(), dataPoints[i].ecgValue));
    }

    // Ensure we always have at least a window of 40 points visually
    final minX = 0.0;
    final maxX = spots.length > 40 ? (spots.length - 1).toDouble() : 40.0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: LineChart(
        LineChartData(
          minX: minX,
          maxX: maxX,
          minY: -2.0,
          maxY: 2.0,
          gridData: FlGridData(
            show: true,
            drawVerticalLine: true,
            horizontalInterval: 0.5,
            verticalInterval: 5,
            getDrawingHorizontalLine: (value) {
              return FlLine(
                color: AppTheme.surfaceLight.withOpacity(0.4),
                strokeWidth: 1,
              );
            },
            getDrawingVerticalLine: (value) {
              return FlLine(
                color: AppTheme.surfaceLight.withOpacity(0.4),
                strokeWidth: 1,
              );
            },
          ),
          titlesData: const FlTitlesData(
            show: false, // Turn off labels for pure clinical-aesthetic waveform
          ),
          borderData: FlBorderData(
            show: false,
          ),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              color: AppTheme.primary,
              barWidth: 3,
              isStrokeCapRound: true,
              dotData: const FlDotData(
                show: false,
              ),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  colors: [
                    AppTheme.primary.withOpacity(0.25),
                    AppTheme.primary.withOpacity(0.0),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ],
          lineTouchData: const LineTouchData(enabled: false),
        ),
        duration: Duration.zero, // Disable animate to make updates super responsive
      ),
    );
  }
}
