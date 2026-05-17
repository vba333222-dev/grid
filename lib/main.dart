import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'dart:ui';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:datadog_flutter_plugin/datadog_flutter_plugin.dart';

import 'package:grid_app/src/core/config/security_feature_flags.dart';
import 'package:grid_app/src/core/local_db/database_helper.dart';
import 'package:grid_app/src/core/observability/app_logger.dart';
import 'package:grid_app/src/core/observability/riverpod_observer.dart';
import 'package:grid_app/src/core/observability/sentry_logger_service.dart';
import 'package:grid_app/src/core/observability/datadog_logger_service.dart';

import 'package:grid_app/src/core/constants/app_constants.dart';
import 'package:grid_app/src/core/router/app_router.dart';
import 'package:grid_app/src/core/sync/background/sync_worker_entrypoint.dart';
import 'package:grid_app/src/core/sync/observability/field_validation_instrumentation.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ─── Load Environment Variables ───────────────────────────
  try {
    await dotenv.load(fileName: ".env");
  } catch (e) {
    debugPrint('[ENV] .env file not found, falling back to defaults: $e');
  }

  // ─── Initialize Observability & Feature Flags ─────────────
  final flags = SecurityFeatureFlags.fromEnv();
  final appLogger = AppLoggerImpl(
    SentryLoggerService(),
    DatadogLoggerService(),
    flags,
  );

  final fieldInstrumentation = FieldValidationInstrumentationService(
    DatabaseHelper.instance,
    appLogger,
  );

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    appLogger.error('FlutterError: ${details.exception}', error: details.exception, stackTrace: details.stack);
    fieldInstrumentation.recordFatalCrash('FlutterError.onError', details.exception, details.stack ?? StackTrace.current);
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    appLogger.critical('PlatformDispatcher Error: $error', error: error, stackTrace: stack);
    fieldInstrumentation.recordFatalCrash('PlatformDispatcher.onError', error, stack);
    return true;
  };

  // ─── Initialize Sentry & Datadog (if enabled) ─────────────
  if (flags.enableSentryCrashReporting && dotenv.env['SENTRY_DSN'] != null) {
    await SentryFlutter.init((options) {
      options.dsn = dotenv.env['SENTRY_DSN'];
      options.tracesSampleRate = 1.0;
    });
  }

  if (flags.enableDatadogLogging && dotenv.env['DATADOG_CLIENT_TOKEN'] != null) {
    final configuration = DatadogConfiguration(
      clientToken: dotenv.env['DATADOG_CLIENT_TOKEN']!,
      env: dotenv.env['DATADOG_ENVIRONMENT'] ?? 'production',
      site: DatadogSite.us1,
      nativeCrashReportEnabled: true,
      loggingConfiguration: DatadogLoggingConfiguration(),
    );
    await DatadogSdk.instance.initialize(configuration, TrackingConsent.granted);
  }

  // ─── Initialize Supabase ──────────────────────────────────
  await Supabase.initialize(
    url: AppConstants.supabaseUrl,
    anonKey: AppConstants.supabaseAnonKey,
  );

  // ─── Initialize Background Sync & Maintenance ─────────────
  await BackgroundSyncManager.initialize();
  await BackgroundSyncManager.registerPeriodicSync();
  await BackgroundSyncManager.registerPeriodicTelemetryPruning();
  
  // App-startup hook to prune old telemetry records
  fieldInstrumentation.pruneTelemetry();

  runApp(
    ProviderScope(
      overrides: [
        appLoggerProvider.overrideWithValue(appLogger),
        fieldValidationInstrumentationProvider.overrideWithValue(fieldInstrumentation),
      ],
      observers: [RiverpodLoggingObserver(appLogger)],
      child: const GridApp(),
    ),
  );
}


/// Root application widget.
class GridApp extends ConsumerWidget {
  const GridApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'Grid',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      routerConfig: router,
    );
  }
}
