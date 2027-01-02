import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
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
  final bool needsInstallPermission;
  final String? localFilePath;
  final String message;

  const AppUpdateInstallResult({
    required this.success,
    this.launchedInstaller = false,
    this.needsInstallPermission = false,
    this.localFilePath,
    required this.message,
  });
}

/// Optional, non-blocking in-place app updater for Mobile & Desktop.
///
/// Design guarantees:
/// - Keeps source code and releases private behind the signed-in server proxy.
/// - Presents clean, non-technical office-ready release highlights (no repo URLs
///   or developer metadata).
/// - On Android: downloads the update inside the app and triggers the native
///   in-place installer on the existing app (preserving login & records).
/// - On Windows: runs the installer silently in place with `/CLOSEAPPLICATIONS`
///   and automatically relaunches Krishnaniti when done.
/// - On macOS: downloads and opens the `.dmg` to replace the app cleanly.
/// - Never forces an update or breaks older versions.
class AppUpdateService {
  AppUpdateService._();

  static final AppUpdateService instance = AppUpdateService._();

  static const MethodChannel _androidUpdaterChannel =
      MethodChannel('in.krishnaniti.app/updater');

  /// Checks whether this Android device allows Krishnaniti to install in-place
  /// app updates directly without needing a browser download.
  Future<bool> canInstallAndroidUpdates() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      return await _androidUpdaterChannel
              .invokeMethod<bool>('canInstallPackages') ??
          false;
    } catch (_) {
      return false;
    }
  }

  static String get currentVersion => AppConfig.appVersion;
  static String get _edgeFunctionUrl =>
      '${AppConfig.supabaseUrl.replaceAll(RegExp(r'/+$'), '')}/functions/v1/check-app-update';

  /// Strips URLs, markdown links, GitHub autolinks, and commit references so
  /// only clean, human-readable "What's New" lines are shown inside the office app.
  static String sanitizeReleaseNotes(String raw) {
    if (raw.trim().isEmpty) return '';
    final cleanedLines = <String>[];
    for (var line in raw.split('\n')) {
      line = line.trim();
      if (line.isEmpty) continue;
      final lower = line.toLowerCase();
      if (lower.contains('full changelog') ||
          lower.contains('what\'s changed') ||
          lower.startsWith('http://') ||
          lower.startsWith('https://')) {
        continue;
      }
      // Strip markdown links [text](url) -> text
      line = line.replaceAllMapped(
        RegExp(r'\[([^\]]+)\]\([^)]+\)'),
        (m) => m.group(1) ?? '',
      );
      // Strip "by @user in <url>" suffixes and raw URLs
      line = line.replaceAll(
        RegExp(r'\s+by\s+@\S+\s+in\s+\S+', caseSensitive: false),
        '',
      );
      line = line.replaceAll(RegExp(r'https?://\S+'), '');
      // Strip leading markdown heading markers
      line = line.replaceFirst(RegExp(r'^#{1,6}\s*'), '');
      // Clean bullet prefix
      if (line.startsWith('* ') || line.startsWith('- ')) {
        line = '• ${line.substring(2).trim()}';
      }
      line = line.replaceAll('**', '').trim();
      if (line.isNotEmpty &&
          line != '•' &&
          !line.toLowerCase().contains('github.com')) {
        cleanedLines.add(line);
      }
    }
    return cleanedLines.join('\n');
  }

  /// Compares two semantic version strings (e.g. `1.0.4` vs `v1.0.5+5`).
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
        return 'Windows Desktop';
      case 'macos':
        return 'macOS Desktop';
      case 'android':
        return 'Android App';
      case 'ios':
        return 'iOS App';
      case 'web':
        return 'Web Portal';
      case 'linux':
        return 'Linux Desktop';
      default:
        return 'Krishnaniti';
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

  /// Queries the authenticated server update service. Fails softly without throwing.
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
        releasePageUrl: '',
        status: AppUpdateStatus.error,
        errorMessage: 'Please sign in to check for updates.',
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
          releasePageUrl: '',
          status: AppUpdateStatus.error,
          errorMessage: 'Please sign in again to check for updates.',
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return AppUpdateInfo(
          currentVersion: activeVersion,
          latestVersion: activeVersion,
          releaseTag: '',
          releaseName: '',
          releaseNotes: '',
          releasePageUrl: '',
          status: AppUpdateStatus.error,
          errorMessage:
              'Updates could not be checked right now. Your office app continues working normally.',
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
          releasePageUrl: '',
          status: AppUpdateStatus.error,
          errorMessage:
              'Updates could not be checked right now. Please try again shortly.',
        );
      }

      final tagName = (decoded['tag_name']?.toString() ?? '').trim();
      final cleanLatest = tagName.replaceFirst(RegExp(r'^[vV]'), '');
      final releaseName = (decoded['name']?.toString() ?? tagName).trim();
      final cleanNotes =
          sanitizeReleaseNotes(decoded['body']?.toString() ?? '');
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
        releaseNotes: cleanNotes,
        releasePageUrl: '',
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
        releasePageUrl: '',
        status: AppUpdateStatus.error,
        errorMessage:
            'No connection to update service. Please check your internet and try again.',
      );
    } finally {
      if (shouldCloseClient) effectiveClient.close();
    }
  }

  /// Requests a short-lived signed download URL for an update package.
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

  /// Downloads and performs an in-place update inside the app for Android,
  /// Windows, and macOS while preserving all user data and login state.
  Future<AppUpdateInstallResult> downloadAndInstall(
    AppUpdateInfo info, {
    void Function(double progress)? onProgress,
    http.Client? client,
    String? accessTokenOverride,
  }) async {
    final asset = info.platformAsset;
    if (asset == null) {
      return const AppUpdateInstallResult(
        success: false,
        message: 'No update package is ready for this device yet.',
      );
    }

    if (kIsWeb) {
      return const AppUpdateInstallResult(
        success: true,
        message: 'Please refresh the browser window to load the latest version.',
      );
    }

    if (Platform.isIOS) {
      final signedUrl = await resolveSignedDownloadUrl(
        asset,
        client: client,
        accessTokenOverride: accessTokenOverride,
      );
      if (signedUrl == null || signedUrl.isEmpty) {
        return const AppUpdateInstallResult(
          success: false,
          message:
              'Could not start the update right now. Please sign in and try again.',
        );
      }
      final opened = await openUrlExternally(signedUrl);
      return AppUpdateInstallResult(
        success: opened,
        message: opened
            ? 'Update started. Install it to keep your existing records and login.'
            : 'Could not start the update on this device.',
      );
    }

    // Android, Windows, macOS: download inside the app with live progress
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

      // Clean out older cached update packages while keeping the exact current
      // version file if already downloaded (e.g. while enabling Android permission).
      try {
        await for (final entity in updateDir.list()) {
          if (entity is File && entity.path != file.path) {
            await entity.delete();
          }
        }
      } catch (_) {}

      final alreadyDownloaded = await file.exists() &&
          asset.sizeBytes > 0 &&
          (await file.length()) == asset.sizeBytes;

      if (!alreadyDownloaded) {
        final signedUrl = await resolveSignedDownloadUrl(
          asset,
          client: effectiveClient,
          accessTokenOverride: accessTokenOverride,
        );

        if (signedUrl == null || signedUrl.isEmpty) {
          return const AppUpdateInstallResult(
            success: false,
            message:
                'Could not start the update right now. Please sign in and try again.',
          );
        }

        final request = http.Request('GET', Uri.parse(signedUrl));
        final streamed =
            await effectiveClient.send(request).timeout(const Duration(minutes: 5));

        if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
          return const AppUpdateInstallResult(
            success: false,
            message: 'Update download failed. Please check your connection and try again.',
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
            message: 'The update package was incomplete. Please try again.',
          );
        }
      }

      if (onProgress != null) onProgress(1.0);

      // Android: native in-place APK update on the existing installed app
      if (Platform.isAndroid) {
        final canInstall = await _androidUpdaterChannel
                .invokeMethod<bool>('canInstallPackages') ??
            false;
        if (!canInstall) {
          await _androidUpdaterChannel
              .invokeMethod<bool>('openInstallPermissionSettings');
          return AppUpdateInstallResult(
            success: false,
            needsInstallPermission: true,
            localFilePath: file.path,
            message:
                'Update ready. Enable "Allow from this source" once for Krishnaniti, then return and tap Update Now to install.',
          );
        }

        await _androidUpdaterChannel.invokeMethod<bool>(
          'installApk',
          {'filePath': file.path},
        );
        return AppUpdateInstallResult(
          success: true,
          launchedInstaller: true,
          localFilePath: file.path,
          message:
              'Tap "Update" to upgrade your existing Krishnaniti app in place, then tap "Open" to restart. All your records and login stay safe.',
        );
      }

      // Windows: zero-click silent in-place update + automatic relaunch
      if (Platform.isWindows) {
        if (safeName.toLowerCase().endsWith('.exe')) {
          await Process.start(
            file.path,
            const [
              '/SP-',
              '/VERYSILENT',
              '/SUPPRESSMSGBOXES',
              '/CLOSEAPPLICATIONS',
              '/FORCECLOSEAPPLICATIONS',
              '/NORESTART',
            ],
            mode: ProcessStartMode.detached,
          );
          Timer(const Duration(milliseconds: 500), () => exit(0));
          return AppUpdateInstallResult(
            success: true,
            launchedInstaller: true,
            localFilePath: file.path,
            message:
                'Updating Krishnaniti automatically… the app will close and reopen on the new version.',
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
          message: 'Update package ready in Explorer.',
        );
      }

      // macOS: silent mount + replace existing .app in place + auto-relaunch
      if (Platform.isMacOS) {
        final appBundleMatch = RegExp(r'^(.+\.app)/Contents/MacOS/').firstMatch(
          Platform.resolvedExecutable,
        );
        final targetAppPath = appBundleMatch?.group(1);
        final isWritableTarget = targetAppPath != null &&
            await Directory(File(targetAppPath).parent.path).exists();

        if (targetAppPath != null && isWritableTarget) {
          final scriptFile = File(
            '${updateDir.path}${Platform.pathSeparator}apply_macos_update.sh',
          );
          final escapedDmg = file.path.replaceAll("'", "'\"'\"'");
          final escapedTarget = targetAppPath.replaceAll("'", "'\"'\"'");
          final mntPath = '${updateDir.path}${Platform.pathSeparator}mnt';
          final escapedMnt = mntPath.replaceAll("'", "'\"'\"'");
          final currentPid = pid;

          final script = '''#!/usr/bin/env bash
set -e
APP_PID=$currentPid
DMG_PATH='$escapedDmg'
TARGET_APP='$escapedTarget'
MNT_DIR='$escapedMnt'

while kill -0 "\$APP_PID" 2>/dev/null; do
  sleep 0.3
done

mkdir -p "\$MNT_DIR"
if hdiutil attach "\$DMG_PATH" -nobrowse -quiet -mountpoint "\$MNT_DIR"; then
  NEW_APP=""
  for candidate in "\$MNT_DIR"/*.app; do
    if [ -d "\$candidate" ]; then
      NEW_APP="\$candidate"
      break
    fi
  done
  if [ -n "\$NEW_APP" ]; then
    rm -rf "\$TARGET_APP.bak"
    if mv "\$TARGET_APP" "\$TARGET_APP.bak" 2>/dev/null; then
      if cp -R "\$NEW_APP" "\$TARGET_APP"; then
        rm -rf "\$TARGET_APP.bak"
      else
        mv "\$TARGET_APP.bak" "\$TARGET_APP"
      fi
    fi
  fi
  hdiutil detach "\$MNT_DIR" -quiet || true
fi
rm -f "\$DMG_PATH"
open -n "\$TARGET_APP" || open "\$TARGET_APP"
rm -f "\$0"
''';
          await scriptFile.writeAsString(script);
          await Process.run('chmod', ['+x', scriptFile.path]);
          await Process.start(
            '/bin/bash',
            [scriptFile.path],
            mode: ProcessStartMode.detached,
          );
          Timer(const Duration(milliseconds: 500), () => exit(0));
          return AppUpdateInstallResult(
            success: true,
            launchedInstaller: true,
            localFilePath: file.path,
            message:
                'Updating Krishnaniti automatically… the app will close and reopen on the new version.',
          );
        }

        await Process.start('open', [file.path], mode: ProcessStartMode.detached);
        return AppUpdateInstallResult(
          success: true,
          launchedInstaller: true,
          localFilePath: file.path,
          message:
              'Update ready. Drag Krishnaniti to Applications and choose Replace to keep all your data.',
        );
      }

      return AppUpdateInstallResult(
        success: true,
        localFilePath: file.path,
        message: 'Update ready.',
      );
    } catch (_) {
      return const AppUpdateInstallResult(
        success: false,
        message: 'Update could not be completed. Please try again.',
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
