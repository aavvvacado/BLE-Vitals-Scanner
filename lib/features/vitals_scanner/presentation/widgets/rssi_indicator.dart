import 'package:flutter/material.dart';
import 'package:blevitalscanner/core/theme/app_theme.dart';

class RssiIndicator extends StatelessWidget {
  final int rssi;
  final double size;

  const RssiIndicator({
    super.key,
    required this.rssi,
    this.size = 18.0,
  });

  Color _getColor() {
    if (rssi >= -60) return AppTheme.success;
    if (rssi >= -75) return AppTheme.accent;
    if (rssi >= -90) return AppTheme.warning;
    return AppTheme.danger;
  }

  int _getFilledBars() {
    if (rssi >= -60) return 4;
    if (rssi >= -70) return 3;
    if (rssi >= -80) return 2;
    if (rssi >= -90) return 1;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final filledBars = _getFilledBars();
    final color = _getColor();
    
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        ...List.generate(4, (index) {
          final barHeight = size * (0.3 + (index * 0.23));
          final isFilled = index < filledBars;
          
          return Container(
            width: size * 0.2,
            height: barHeight,
            margin: const EdgeInsets.only(left: 2.0),
            decoration: BoxDecoration(
              color: isFilled ? color : AppTheme.textMuted.withOpacity(0.3),
              borderRadius: BorderRadius.circular(size * 0.08),
              boxShadow: isFilled
                  ? [
                      BoxShadow(
                        color: color.withOpacity(0.4),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
          );
        }),
        const SizedBox(width: 8),
        Text(
          '$rssi dBm',
          style: TextStyle(
            color: color,
            fontSize: size * 0.72,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
