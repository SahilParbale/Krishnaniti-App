import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants/app_config.dart';
import 'supabase_service.dart';

enum AppUpdateStatus {
  idle,
  upToDate,
  updateAvailable,
  error,
}

class AppUpdateAsset {
  final int? assetId;
  final String name;
  final String downloadUrl;
  final int sizeBytes;

  const AppUpdateAsset({
    this.assetId,
    required this.name,
    this.downloadUrl = '',
    required this.sizeBytes,
  });

  String get formattedSize {
    if (sizeBytes <= 0) return '';
    final mb = sizeBytes / (1024 * 1024);
    if (mb >= 1) return '${mb.toStringAsFixed(1)} MB';
    final kb = sizeBytes / 1024;
    return '${kb.toStringAsFixed(0)} KB';
  }
}

class AppUpdateInfo {
  final String currentVersion;
  final String latestVersion;
  final String releaseTag;
  final String releaseName;
  final String releaseNotes;
  final String releasePageUrl;
  final DateTime? publishedAt;
  final AppUpdateAsset? platformAsset;
  final AppUpdateStatus status;
  final String? errorMessage;

  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseTag,
    required this.releaseName,
    required this.releaseNotes,
    required this.releasePageUrl,
    required this.status,
    this.publishedAt,
    this.platformAsset,
    this.errorMessage,
  });

  bool get hasUpdate => status == AppUpdateStatus.updateAvailable;
}

class AppUpdateInstallResult {
  final bool success;
  final bool launchedInstaller;
  final bool openedExternalBrowser;
  final String? localFilePath;
  final String message;

  const AppUpdateInstallResult({
    required this.success,
    this.launchedInstaller = false,
    this.openedExternalBrowser = false,
    this.localFilePath,
    required this.message,
  });
}

/// Optional, non-blocking cross-platform updater backed by a private GitHub
/// Releases proxy (`check-app-update` Supabase Edge Function).
///
/// Security & compatibility guarantees:
/// - Source repository stays 100% private; no GitHub token is ever bundled
///   in Mobile, Desktop, or Web builds.
/// - Only authenticated Supabase users can check or request short-lived
///   signed CDN download URLs.
/// - Never forces an update or blocks older app versions from running.
/// - Never clears local auth/draft/session data when updating.
class AppUpdateService {
  AppUpdateService._();

  static final AppUpdateService instance = AppUpdateService._();

  static String get currentVersion => AppConfig.appVersion;
  static String get releasesPageUrl => AppConfig.githubReleasesPageUrl;
  static String get _edgeFunctionUrl =>
      '${AppConfig.supabaseUrl.replaceAll(RegExp(r'/+$'), '')}/functions/v1/check-app-update';

  /// Compares two semantic version strings (e.g. `1.0.4` vs `v1.0.5+5`).
  /// Returns negative if `a < b`, `0` if equal, positive if `a > b`.
  static int compareSemver(String a, String b) {
    final parsedA = _parseVersion(a);
    final parsedB = _parseVersion(b);
    for (var i = 0; i < 3; i++) {
      final diff = parsedA.parts[i].compareTo(parsedB.parts[i]);
      if (diff != 0) return diff;
    }
    if (parsedA.prerelease.isEmpty && parsedB.prerelease.isNotEmpty) return 1;
    if (parsedA.prerelease.isNotEmpty && parsedB.prerelease.isEmpty) return -1;
    return parsedA.prerelease.compareTo(parsedB.prerelease);
  }

  static ({List<int> parts, String prerelease}) _parseVersion(String raw) {
    var clean = raw.trim();
    if (clean.startsWith('v') || clean.startsWith('V')) {
      clean = clean.substring(1);
    }
    final plusIdx = clean.indexOf('+');
    if (plusIdx != -1) {
      clean = clean.substring(0, plusIdx);
    }
    String prerelease = '';
    final dashIdx = clean.indexOf('-');
    if (dashIdx != -1) {
      prerelease = clean.substring(dashIdx + 1).trim();
      clean = clean.substring(0, dashIdx);
    }
    final segments = clean.split('.');
    final parts = List<int>.generate(3, (i) {
      if (i >= segments.length) return 0;
      return int.tryParse(segments[i].replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    });
    return (parts: parts, prerelease: prerelease);
  }

  /// Selects the best downloadable asset for the target platform.
  static AppUpdateAsset? pickPlatformAsset(
    List<AppUpdateAsset> assets, {
    String? platformOverride,
  }) {
    if (assets.isEmpty) return null;
    final platform = (platformOverride ?? _currentPlatformKey()).toLowerCase();

    AppUpdateAsset? findByMatcher(bool Function(String lowerName) match) {
      for (final asset in assets) {
        if (match(asset.name.toLowerCase())) return asset;
      }
      return null;
    }

    switch (platform) {
      case 'windows':
        return findByMatcher((n) => n.endsWith('-setup.exe')) ??
            findByMatcher((n) => n.endsWith('.exe')) ??
            findByMatcher((n) => n.contains('windows') && n.endsWith('.zip'));
      case 'macos':
        return findByMatcher((n) => n.endsWith('.dmg'));
      case 'android':
        return findByMatcher((n) => n.endsWith('.apk'));
      case 'ios':
        return findByMatcher((n) => n.endsWith('.ipa'));
      case 'linux':
        return findByMatcher((n) =>
            n.endsWith('.appimage') ||
            n.endsWith('.deb') ||
            (n.contains('linux') && n.endsWith('.tar.gz')));
      default:
        return null;
    }
  }

  static String _currentPlatformKey() {
    if (kIsWeb) return 'web';
    if (Platform.isWindows) return 'windows';
    if (Platform.isMacOS) return 'macos';
    if (Platform.isAndroid) return 'android';
    if (Platform.isIOS) return 'ios';
    if (Platform.isLinux) return 'linux';
    return 'unknown';
  }

  static String get currentPlatformLabel {
    switch (_currentPlatformKey()) {
      case 'windows':
        return 'Windows (.exe)';
      case 'macos':
        return 'macOS (.dmg)';
      case 'android':
        return 'Android (.apk)';
      case 'ios':
        return 'iOS (.ipa)';
      case 'web':
        return 'Web';
      case 'linux':
        return 'Linux';
      default:
        return 'App';
    }
  }

  String? _resolveAccessToken(String? override) {
    final direct = override?.trim();
    if (direct != null && direct.isNotEmpty) return direct;
    try {
      return SupabaseService.instance.client.auth.currentSession?.accessToken;
    } catch (_) {
      return null;
    }
  }

  Map<String, String> _edgeHeaders(String accessToken) => {
        'Authorization': 'Bearer $accessToken',
        'apikey': AppConfig.supabaseAnonKey,
        'Content-Type': 'application/json',
      };

  /// Queries the authenticated `check-app-update` Supabase Edge Function for
  /// the latest private GitHub Release. Fails softly without throwing.
  Future<AppUpdateInfo> checkForUpdate({
    http.Client? client,
    String? currentVersionOverride,
    String? platformOverride,
    String? accessTokenOverride,
  }) async {
    final activeVersion = (currentVersionOverride ?? currentVersion).trim();
    final accessToken = _resolveAccessToken(accessTokenOverride);

    if (accessToken == null || accessToken.isEmpty) {
      return AppUpdateInfo(
        currentVersion: activeVersion,
        latestVersion: activeVersion,
        releaseTag: '',
        releaseName: '',
        releaseNotes: '',
        releasePageUrl: releasesPageUrl,
        status: AppUpdateStatus.error,
        errorMessage: 'Please sign in first to check for updates.',
      );
    }

    final effectiveClient = client ?? http.Client();
    final shouldCloseClient = client == null;

    try {
      final response = await effectiveClient
          .post(
            Uri.parse(_edgeFunctionUrl),
            headers: _edgeHeaders(accessToken),
            body: jsonEncode({'action': 'latest'}),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 401) {
        return AppUpdateInfo(
          currentVersion: activeVersion,
          latestVersion: activeVersion,
          releaseTag: '',
          releaseName: '',
          releaseNotes: '',
          releasePageUrl: releasesPageUrl,
          status: AppUpdateStatus.error,
          errorMessage: 'Session expired. Please sign in again to check updates.',
        );
      }

      if (response.statusCode == 404 || response.statusCode == 503) {
        String serverMsg =
            'Update service is not configured yet. Older versions keep working normally.';
        try {
          final errJson = jsonDecode(response.body);
          if (errJson is Map && errJson['error'] != null) {
            serverMsg = errJson['error'].toString();
          }
        } catch (_) {}
        return AppUpdateInfo(
          currentVersion: activeVersion,
          latestVersion: activeVersion,
          releaseTag: '',
          releaseName: '',
          releaseNotes: '',
          releasePageUrl: releasesPageUrl,
          status: AppUpdateStatus.error,
          errorMessage: serverMsg,
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return AppUpdateInfo(
          currentVersion: activeVersion,
          latestVersion: activeVersion,
          releaseTag: '',
          releaseName: '',
          releaseNotes: '',
          releasePageUrl: releasesPageUrl,
          status: AppUpdateStatus.error,
          errorMessage:
              'Unable to reach update service (HTTP ${response.statusCode}).',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return AppUpdateInfo(
          currentVersion: activeVersion,
          latestVersion: activeVersion,
          releaseTag: '',
          releaseName: '',
          releaseNotes: '',
          releasePageUrl: releasesPageUrl,
          status: AppUpdateStatus.error,
          errorMessage: 'Unexpected response format from update service.',
        );
      }

      final tagName = (decoded['tag_name']?.toString() ?? '').trim();
      final cleanLatest = tagName.replaceFirst(RegExp(r'^[vV]'), '');
      final releaseName = (decoded['name']?.toString() ?? tagName).trim();
      final releaseNotes = (decoded['body']?.toString() ?? '').trim();
      final htmlUrl =
          (decoded['html_url']?.toString() ?? releasesPageUrl).trim();
      final publishedAt = DateTime.tryParse(
        decoded['published_at']?.toString() ?? '',
      );

      final rawAssets = decoded['assets'];
      final parsedAssets = <AppUpdateAsset>[];
      if (rawAssets is List) {
        for (final item in rawAssets) {
          if (item is! Map) continue;
          final name = item['name']?.toString().trim() ?? '';
          final id = item['id'] is int
              ? item['id'] as int
              : int.tryParse(item['id']?.toString() ?? '');
          final url = item['browser_download_url']?.toString().trim() ?? '';
          final size = item['size'] is int
              ? item['size'] as int
              : int.tryParse(item['size']?.toString() ?? '') ?? 0;
          if (name.isNotEmpty && ((id != null && id > 0) || url.isNotEmpty)) {
            parsedAssets.add(
              AppUpdateAsset(
                assetId: id,
                name: name,
                downloadUrl: url,
                sizeBytes: size,
              ),
            );
          }
        }
      }

      final platformAsset = pickPlatformAsset(
        parsedAssets,
        platformOverride: platformOverride,
      );

      final isNewer =
          cleanLatest.isNotEmpty && compareSemver(activeVersion, cleanLatest) < 0;

      return AppUpdateInfo(
        currentVersion: activeVersion,
        latestVersion: cleanLatest.isNotEmpty ? cleanLatest : activeVersion,
        releaseTag: tagName,
        releaseName: releaseName,
        releaseNotes: releaseNotes,
        releasePageUrl: htmlUrl.isNotEmpty ? htmlUrl : releasesPageUrl,
        publishedAt: publishedAt,
        platformAsset: platformAsset,
        status: isNewer
            ? AppUpdateStatus.updateAvailable
            : AppUpdateStatus.upToDate,
      );
    } catch (_) {
      return AppUpdateInfo(
        currentVersion: activeVersion,
        latestVersion: activeVersion,
        releaseTag: '',
        releaseName: '',
        releaseNotes: '',
        releasePageUrl: releasesPageUrl,
        status: AppUpdateStatus.error,
        errorMessage: 'Unable to check for updates. Check your internet connection.',
      );
    } finally {
      if (shouldCloseClient) effectiveClient.close();
    }
  }

  /// Requests a short-lived signed CDN download URL for a private release asset.
  Future<String?> resolveSignedDownloadUrl(
    AppUpdateAsset asset, {
    http.Client? client,
    String? accessTokenOverride,
  }) async {
    if (asset.assetId == null || asset.assetId! <= 0) {
      return asset.downloadUrl.isNotEmpty ? asset.downloadUrl : null;
    }

    final accessToken = _resolveAccessToken(accessTokenOverride);
    if (accessToken == null || accessToken.isEmpty) return null;

    final effectiveClient = client ?? http.Client();
    final shouldCloseClient = client == null;
    try {
      final res = await effectiveClient
          .post(
            Uri.parse(_edgeFunctionUrl),
            headers: _edgeHeaders(accessToken),
            body: jsonEncode({
              'action': 'download_url',
              'asset_id': asset.assetId,
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode < 200 || res.statusCode >= 300) return null;
      final decoded = jsonDecode(res.body);
      if (decoded is Map && decoded['download_url'] != null) {
        final url = decoded['download_url'].toString().trim();
        return url.isNotEmpty ? url : null;
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      if (shouldCloseClient) effectiveClient.close();
    }
  }

  /// Downloads and launches the platform update safely without deleting user data.
  /// On Android/iOS/Web, opens the signed download URL in the system browser.
  Future<AppUpdateInstallResult> downloadAndInstall(
    AppUpdateInfo info, {
    void Function(double progress)? onProgress,
    http.Client? client,
    String? accessTokenOverride,
  }) async {
    final asset = info.platformAsset;
    if (asset == null) {
      final opened = await openUrlExternally(info.releasePageUrl);
      return AppUpdateInstallResult(
        success: opened,
        openedExternalBrowser: opened,
        message: opened
            ? (kIsWeb
                ? 'Opened latest release notes. Refresh the browser to load the newest web build.'
                : 'Opened releases page in browser.')
            : 'No installer found for this platform.',
      );
    }

    final signedUrl = await resolveSignedDownloadUrl(
      asset,
      client: client,
      accessTokenOverride: accessTokenOverride,
    );

    if (signedUrl == null || signedUrl.isEmpty) {
      return const AppUpdateInstallResult(
        success: false,
        message:
            'Could not generate a secure download link. Ensure you are signed in and try again.',
      );
    }

    // Android, iOS, or Web -> open short-lived signed CDN URL externally
    if (kIsWeb || (!Platform.isWindows && !Platform.isMacOS)) {
      final opened = await openUrlExternally(signedUrl);
      if (opened) {
        return const AppUpdateInstallResult(
          success: true,
          openedExternalBrowser: true,
          message:
              'Secure download started in browser. Install it to update without losing your data.',
        );
      }
      return const AppUpdateInstallResult(
        success: false,
        message: 'Could not open download link. Please try again.',
      );
    }

    // Desktop (Windows .exe/.zip or macOS .dmg): stream download with progress & launch
    final effectiveClient = client ?? http.Client();
    final shouldCloseClient = client == null;
    try {
      final tempRoot = await getTemporaryDirectory();
      final updateDir =
          Directory('${tempRoot.path}${Platform.pathSeparator}krishnaniti_updates');
      if (!await updateDir.exists()) {
        await updateDir.create(recursive: true);
      }

      final safeName = asset.name.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
      final file = File('${updateDir.path}${Platform.pathSeparator}$safeName');

      final request = http.Request('GET', Uri.parse(signedUrl));
      final streamed =
          await effectiveClient.send(request).timeout(const Duration(minutes: 5));

      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        return AppUpdateInstallResult(
          success: false,
          message: 'Download failed (HTTP ${streamed.statusCode}). Please try again.',
        );
      }

      final totalBytes = streamed.contentLength ?? asset.sizeBytes;
      var receivedBytes = 0;
      final sink = file.openWrite();
      try {
        await for (final chunk in streamed.stream) {
          sink.add(chunk);
          receivedBytes += chunk.length;
          if (totalBytes > 0 && onProgress != null) {
            onProgress((receivedBytes / totalBytes).clamp(0.0, 1.0));
          }
        }
      } finally {
        await sink.flush();
        await sink.close();
      }

      final downloadedLength = await file.length();
      if (downloadedLength == 0 ||
          (asset.sizeBytes > 0 && downloadedLength != asset.sizeBytes)) {
        return const AppUpdateInstallResult(
          success: false,
          message: 'Downloaded file was incomplete. Please try again.',
        );
      }

      if (onProgress != null) onProgress(1.0);

      if (Platform.isWindows) {
        if (safeName.toLowerCase().endsWith('.exe')) {
          await Process.start(
            file.path,
            const ['/NORESTART'],
            mode: ProcessStartMode.detached,
          );
          return AppUpdateInstallResult(
            success: true,
            launchedInstaller: true,
            localFilePath: file.path,
            message: 'Installer started! Follow the setup window to finish updating.',
          );
        }
        await Process.start(
          'explorer.exe',
          ['/select,', file.path],
          mode: ProcessStartMode.detached,
        );
        return AppUpdateInstallResult(
          success: true,
          launchedInstaller: true,
          localFilePath: file.path,
          message: 'Update ZIP downloaded and revealed in Explorer.',
        );
      }

      if (Platform.isMacOS) {
        await Process.start('open', [file.path], mode: ProcessStartMode.detached);
        return AppUpdateInstallResult(
          success: true,
          launchedInstaller: true,
          localFilePath: file.path,
          message:
              'DMG opened! Drag Krishnaniti into Applications to complete the update.',
        );
      }

      return AppUpdateInstallResult(
        success: true,
        localFilePath: file.path,
        message: 'Update downloaded.',
      );
    } catch (_) {
      return const AppUpdateInstallResult(
        success: false,
        message: 'Download failed. Please try again.',
      );
    } finally {
      if (shouldCloseClient) effectiveClient.close();
    }
  }

  Future<bool> openUrlExternally(String url) async {
    try {
      final uri = Uri.tryParse(url.trim());
      if (uri == null) return false;
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
