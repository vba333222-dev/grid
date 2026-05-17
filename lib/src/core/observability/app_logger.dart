import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'sentry_logger_service.dart';
import 'datadog_logger_service.dart';
import '../config/security_feature_flags.dart';

abstract class AppLogger {
  void debug(String message, {Map<String, dynamic>? tags});
  void info(String message, {Map<String, dynamic>? tags});
  void warn(String message, {Map<String, dynamic>? tags, Object? error, StackTrace? stackTrace});
  void error(String message, {required Object error, StackTrace? stackTrace, Map<String, dynamic>? tags});
  void critical(String message, {required Object error, StackTrace? stackTrace, Map<String, dynamic>? tags});
  void logSyncEvent(String syncId, String operation, String status, {Map<String, dynamic>? metadata});
}

class AppLoggerImpl implements AppLogger {
  final SentryLoggerService _sentryService;
  final DatadogLoggerService _datadogService;
  final SecurityFeatureFlags _flags;

  AppLoggerImpl(this._sentryService, this._datadogService, this._flags);

  @override
  void debug(String message, {Map<String, dynamic>? tags}) {
    if (kDebugMode) print('[DEBUG] $message $tags');
    if (_flags.enableDatadogLogging) _datadogService.debug(message, tags: tags);
  }

  @override
  void info(String message, {Map<String, dynamic>? tags}) {
    if (kDebugMode) print('[INFO] $message $tags');
    if (_flags.enableDatadogLogging) _datadogService.info(message, tags: tags);
  }

  @override
  void warn(String message, {Map<String, dynamic>? tags, Object? error, StackTrace? stackTrace}) {
    if (kDebugMode) print('[WARN] $message $error $stackTrace');
    if (_flags.enableDatadogLogging) _datadogService.warn(message, tags: tags, error: error, stackTrace: stackTrace);
    if (_flags.enableSentryCrashReporting) _sentryService.warn(message, tags: tags, error: error, stackTrace: stackTrace);
  }

  @override
  void error(String message, {required Object error, StackTrace? stackTrace, Map<String, dynamic>? tags}) {
    if (kDebugMode) print('[ERROR] $message $error $stackTrace');
    if (_flags.enableDatadogLogging) _datadogService.error(message, error: error, stackTrace: stackTrace, tags: tags);
    if (_flags.enableSentryCrashReporting) _sentryService.error(message, error: error, stackTrace: stackTrace, tags: tags);
  }

  @override
  void critical(String message, {required Object error, StackTrace? stackTrace, Map<String, dynamic>? tags}) {
    if (kDebugMode) print('[CRITICAL] $message $error $stackTrace');
    if (_flags.enableDatadogLogging) _datadogService.critical(message, error: error, stackTrace: stackTrace, tags: tags);
    if (_flags.enableSentryCrashReporting) _sentryService.critical(message, error: error, stackTrace: stackTrace, tags: tags);
  }

  @override
  void logSyncEvent(String syncId, String operation, String status, {Map<String, dynamic>? metadata}) {
    final enrichment = {
      'sync_id': syncId,
      'operation': operation,
      'status': status,
      if (metadata != null) ...metadata,
    };
    info('Sync Event: $operation [$status]', tags: enrichment);
  }
}

final appLoggerProvider = Provider<AppLogger>((ref) {
  final flags = ref.watch(securityFeatureFlagsProvider);
  return AppLoggerImpl(
    SentryLoggerService(),
    DatadogLoggerService(),
    flags,
  );
});
