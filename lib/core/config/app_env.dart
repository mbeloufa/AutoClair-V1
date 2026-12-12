import 'dart:convert';

import 'supabase_embedded_config.g.dart';

abstract final class AppEnv {
  static const environment = String.fromEnvironment('APP_ENV', defaultValue: 'development');
  static const productionHost = String.fromEnvironment('PRODUCTION_SUPABASE_HOST');
  static const _definedSupabaseUrl = String.fromEnvironment('SUPABASE_URL');

  static const _definedSupabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  static const _definedSupabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );

  static const _definedSupabaseGenericKey = String.fromEnvironment(
    'SUPABASE_KEY',
  );

  static const passwordResetRedirect = String.fromEnvironment(
    'PASSWORD_RESET_REDIRECT',
  );

  static String get supabaseUrl =>
      _firstNonEmpty([_definedSupabaseUrl, EmbeddedSupabaseConfig.url]);

  static String get supabasePublishableKey => _firstNonEmpty([
    _definedSupabasePublishableKey,
    _definedSupabaseAnonKey,
    _definedSupabaseGenericKey,
    EmbeddedSupabaseConfig.publishableKey,
  ]);

  static bool get isConfigured => validateClientConfig(
    url: supabaseUrl,
    key: supabasePublishableKey,
    environment: environment,
    expectedProductionHost: productionHost,
    explicitConfig: _definedSupabaseUrl.trim().isNotEmpty &&
        _definedSupabasePublishableKey.trim().isNotEmpty,
    developmentHost: Uri.parse(EmbeddedSupabaseConfig.url).host,
  );

  // Public client configuration only. A production build may never silently
  // fall back to the embedded development project.
  static bool validateClientConfig({
    required String url,
    required String key,
    required String environment,
    required String expectedProductionHost,
    required bool explicitConfig,
    required String developmentHost,
  }) {
    if (environment != 'development' && environment != 'production') return false;
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty ||
        uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) return false;
    final value = key.trim();
    var publicKey = value.startsWith('sb_publishable_') &&
        value.length > 'sb_publishable_'.length;
    if (!publicKey) {
      // Legacy Supabase JWT anon keys are allowed, never service_role.
      try {
        final parts = value.split('.');
        if (parts.length == 3) {
          final payload = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
          publicKey = payload is Map && payload['role'] == 'anon';
        }
      } catch (_) {
        return false;
      }
    }
    if (!publicKey) return false;
    if (environment == 'production') {
      return explicitConfig && expectedProductionHost.isNotEmpty &&
          uri.host == expectedProductionHost.toLowerCase() &&
          uri.host != developmentHost.toLowerCase();
    }
    return true;
  }

  static bool get usesEmbeddedConfiguration =>
      _definedSupabaseUrl.trim().isEmpty &&
      _definedSupabasePublishableKey.trim().isEmpty &&
      _definedSupabaseAnonKey.trim().isEmpty &&
      _definedSupabaseGenericKey.trim().isEmpty &&
      EmbeddedSupabaseConfig.isConfigured;

  static String _firstNonEmpty(List<String> values) {
    for (final value in values) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty) return trimmed;
    }
    return '';
  }
}
