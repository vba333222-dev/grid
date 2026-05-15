import 'package:sentry_flutter/sentry_flutter.dart';

class SentryLoggerService {
  void warn(String message, {Map<String, dynamic>? tags, Object? error, StackTrace? stackTrace}) {
    Sentry.captureMessage(
      message,
      level: SentryLevel.warning,
      withScope: (scope) {
        tags?.forEach((k, v) => scope.setTag(k, v.toString()));
      },
    );
    if (error != null) {
      Sentry.captureException(
        error,
        stackTrace: stackTrace,
        withScope: (scope) {
          tags?.forEach((k, v) => scope.setTag(k, v.toString()));
        },
      );
    }
  }

  void error(String message, {required Object error, StackTrace? stackTrace, Map<String, dynamic>? tags}) {
    Sentry.captureMessage(
      message,
      level: SentryLevel.error,
      withScope: (scope) {
        tags?.forEach((k, v) => scope.setTag(k, v.toString()));
      },
    );
    Sentry.captureException(
      error,
      stackTrace: stackTrace,
      withScope: (scope) {
        tags?.forEach((k, v) => scope.setTag(k, v.toString()));
      },
    );
  }

  void critical(String message, {required Object error, StackTrace? stackTrace, Map<String, dynamic>? tags}) {
    Sentry.captureMessage(
      message,
      level: SentryLevel.fatal,
      withScope: (scope) {
        tags?.forEach((k, v) => scope.setTag(k, v.toString()));
      },
    );
    Sentry.captureException(
      error,
      stackTrace: stackTrace,
      withScope: (scope) {
        tags?.forEach((k, v) => scope.setTag(k, v.toString()));
      },
    );
  }
}
