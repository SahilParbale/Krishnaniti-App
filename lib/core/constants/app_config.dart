class AppConfig {
  AppConfig._();

  static const String appName = 'Krishnaniti';
  static const String appVersion = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '1.0.15',
  );
  static const String appBuildNumber = String.fromEnvironment(
    'APP_BUILD_NUMBER',
    defaultValue: '15',
  );
  static const String githubReleaseRepo = 'SahilParbale/Krishnaniti-App';
  static const String githubReleasesPageUrl =
      'https://github.com/SahilParbale/Krishnaniti-App/releases';

  // Supabase Configuration
  static const String supabaseUrl = 'https://qdvciisgxvupvrjygedr.supabase.co';
  static const String supabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InFkdmNpaXNneHZ1cHZyanlnZWRyIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjkwODkzNjAsImV4cCI6MjA4NDY2NTM2MH0.FEoUycRHAu7NxqfUosHO0_dVwB1DKdXHLGsxChpw8V0';

  // Default Tenant UUID (Krishnaniti tenant)
  static const String defaultTenantId = 'bf4c7152-6006-41b5-9c7d-84c76ea67da4';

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
