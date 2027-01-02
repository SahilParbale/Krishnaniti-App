/// Copy this file to `app_config.dart` and fill in your Supabase project values.
/// `app_config.dart` is git-ignored so environment keys are not pushed to GitHub.
class AppConfig {
  AppConfig._();

  static const String appName = 'Nagarsevak Management';
  static const String appVersion = '1.0.0';

  // Supabase Configuration
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://YOUR_PROJECT_REF.supabase.co',
  );
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'YOUR_SUPABASE_ANON_KEY',
  );

  // Default Tenant UUID
  static const String defaultTenantId = String.fromEnvironment(
    'DEFAULT_TENANT_ID',
    defaultValue: 'YOUR_DEFAULT_TENANT_UUID',
  );

  // Phase 2: Cloudflare R2 Distributed Media Storage
  static const bool enableCloudflareR2 = bool.fromEnvironment(
    'ENABLE_R2',
    defaultValue: true,
  );
  static const String r2PublicBaseUrl = String.fromEnvironment(
    'R2_PUBLIC_BASE_URL',
    defaultValue: '',
  );

  // Baileys WhatsApp Bot & Communication Server
  static const String botBaseUrl = String.fromEnvironment(
    'BOT_URL',
    defaultValue: 'https://nagarsevak-managment-f6qf.onrender.com',
  );
}
