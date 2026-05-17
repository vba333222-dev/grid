import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SecurityFeatureFlags {
  final bool enableSqliteEncryption;
  final bool enableSupabaseRlsEnforcement;
  final bool enableSecureLiveKitJwt;
  final bool enableDatadogLogging;
  final bool enableSentryCrashReporting;

  const SecurityFeatureFlags({
    required this.enableSqliteEncryption,
    required this.enableSupabaseRlsEnforcement,
    required this.enableSecureLiveKitJwt,
    required this.enableDatadogLogging,
    required this.enableSentryCrashReporting,
  });

  factory SecurityFeatureFlags.fromEnv() {
    bool getBool(String key, bool defaultValue) {
      if (!dotenv.isInitialized) return defaultValue;
      final val = dotenv.env[key]?.toLowerCase();
      if (val == 'true') return true;
      if (val == 'false') return false;
      return defaultValue;
    }

    return SecurityFeatureFlags(
      // DEFAULT TO FALSE: Preserves legacy plaintext SQLite behavior during Phase 1
      enableSqliteEncryption: getBool('FLAG_ENABLE_SQLITE_ENCRYPTION', false),
      // DEFAULT TO FALSE: Preserves legacy Supabase access during Phase 1
      enableSupabaseRlsEnforcement: getBool('FLAG_ENABLE_SUPABASE_RLS', false),
      // DEFAULT TO FALSE: Preserves legacy LiveKit header auth during Phase 1
      enableSecureLiveKitJwt: getBool('FLAG_ENABLE_SECURE_LIVEKIT_JWT', false),
      enableDatadogLogging: getBool('FLAG_ENABLE_DATADOG_LOGGING', true),
      enableSentryCrashReporting: getBool('FLAG_ENABLE_SENTRY', true),
    );
  }
}

final securityFeatureFlagsProvider = Provider<SecurityFeatureFlags>((ref) {
  return SecurityFeatureFlags.fromEnv();
});
