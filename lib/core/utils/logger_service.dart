import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

enum LogLevel { info, warning, error, bleIn, bleOut }

class LogEntry {
  final DateTime timestamp;
  final LogLevel level;
  final String tag;
  final String message;

  LogEntry({
    required this.timestamp,
    required this.level,
    required this.tag,
    required this.message,
  });

  @override
  String toString() {
    final timeStr = DateFormat('HH:mm:ss.SSS').format(timestamp);
    final levelStr = level.toString().split('.').last.toUpperCase();
    return '[$timeStr] [$levelStr] [$tag] $message';
  }

  String toCsvRow() {
    final timeStr = timestamp.toIso8601String();
    final levelStr = level.toString().split('.').last;
    return '"$timeStr","$levelStr","${tag.replaceAll('"', '""')}","${message.replaceAll('"', '""')}"';
  }
}

class LoggerService {
  static final LoggerService _instance = LoggerService._internal();
  factory LoggerService() => _instance;
  LoggerService._internal();

  final List<LogEntry> _logs = [];
  final int _maxLogs = 1000;

  List<LogEntry> get logs => List.unmodifiable(_logs);

  final _listeners = <VoidCallback>[];

  void addListener(VoidCallback listener) {
    _listeners.add(listener);
  }

  void removeListener(VoidCallback listener) {
    _listeners.remove(listener);
  }

  void _notifyListeners() {
    for (final listener in _listeners) {
      listener();
    }
  }

  void log(LogLevel level, String tag, String message) {
    final entry = LogEntry(
      timestamp: DateTime.now(),
      level: level,
      tag: tag,
      message: message,
    );
    
    _logs.insert(0, entry);
    if (_logs.length > _maxLogs) {
      _logs.removeLast();
    }

    if (kDebugMode) {
      print(entry.toString());
    }
    
    _notifyListeners();
  }

  void info(String tag, String message) => log(LogLevel.info, tag, message);
  void warn(String tag, String message) => log(LogLevel.warning, tag, message);
  void error(String tag, String message) => log(LogLevel.error, tag, message);
  void bleIn(String tag, String message) => log(LogLevel.bleIn, tag, message);
  void bleOut(String tag, String message) => log(LogLevel.bleOut, tag, message);

  void clear() {
    _logs.clear();
    _notifyListeners();
  }

  Future<void> exportLogs() async {
    try {
      final directory = await getTemporaryDirectory();
      final file = File('${directory.path}/ble_vitals_logs.csv');
      
      final buffer = StringBuffer();
      buffer.writeln('Timestamp,LogLevel,Tag,Message');
      
      for (final log in _logs.reversed) {
        buffer.writeln(log.toCsvRow());
      }
      
      await file.writeAsString(buffer.toString());
      
      final xFile = XFile(file.path, mimeType: 'text/csv');
      await Share.shareXFiles([xFile], subject: 'BLE Vitals Scanner Logs');
      info('Logger', 'Logs successfully exported to ${file.path}');
    } catch (e) {
      error('Logger', 'Failed to export logs: $e');
    }
  }
}

// Global logger singleton
final appLogger = LoggerService();
