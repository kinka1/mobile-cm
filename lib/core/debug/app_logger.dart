import 'package:flutter/foundation.dart';

class AppLogger {
  const AppLogger._();

  static void info(String tag, String message) {
    _log('INFO', tag, message);
  }

  static void data(String tag, String label, Object? data) {
    _log('DATA', tag, '$label=${_pretty(data)}');
  }

  static void error(String tag, String message, [Object? error]) {
    _log('ERROR', tag, error == null ? message : '$message | $error');
  }

  static void _log(String level, String tag, String message) {
    if (!kDebugMode) return;
    final output = '[$level][$tag] $message';
    const chunkSize = 900;
    for (var i = 0; i < output.length; i += chunkSize) {
      final end = (i + chunkSize < output.length)
          ? i + chunkSize
          : output.length;
      debugPrint(output.substring(i, end));
    }
  }

  static String _pretty(Object? data) {
    if (data is Map) {
      final entries = data.entries
          .map((entry) => '${entry.key}: ${_pretty(entry.value)}')
          .join(', ');
      return '{$entries}';
    }
    if (data is List) {
      return '[${data.map(_pretty).join(', ')}]';
    }
    return data.toString();
  }
}
