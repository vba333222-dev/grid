import 'package:datadog_flutter_plugin/datadog_flutter_plugin.dart';

class DatadogLoggerService {
  DatadogLogger? get _logger => DatadogSdk.instance.logs?.createLogger(
        DatadogLoggerConfiguration(name: 'GridAppLogger'),
      );

  void debug(String message, {Map<String, dynamic>? tags}) {
    _logger?.debug(message, attributes: tags ?? {});
  }

  void info(String message, {Map<String, dynamic>? tags}) {
    _logger?.info(message, attributes: tags ?? {});
  }

  void warn(String message, {Map<String, dynamic>? tags, Object? error, StackTrace? stackTrace}) {
    _logger?.warn(message, errorMessage: error?.toString(), errorKind: error?.runtimeType.toString(), errorStackTrace: stackTrace, attributes: tags ?? {});
  }

  void error(String message, {required Object error, StackTrace? stackTrace, Map<String, dynamic>? tags}) {
    _logger?.error(message, errorMessage: error.toString(), errorKind: error.runtimeType.toString(), errorStackTrace: stackTrace, attributes: tags ?? {});
  }

  void critical(String message, {required Object error, StackTrace? stackTrace, Map<String, dynamic>? tags}) {
    _logger?.error('[CRITICAL] $message', errorMessage: error.toString(), errorKind: error.runtimeType.toString(), errorStackTrace: stackTrace, attributes: {
      ...?tags,
      'severity': 'critical',
    });
  }
}
