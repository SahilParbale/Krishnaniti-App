import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/localization/app_translations.dart';
import '../../core/services/app_update_service.dart';
import '../providers/language_provider.dart';

/// Reusable cross-platform App Update card for Mobile and Desktop Settings.
///
/// Always optional and non-blocking: older app versions continue working
/// normally even if a user skips an update or checks while offline.
class AppUpdateCard extends ConsumerStatefulWidget {
  final bool compact;
  final AppUpdateService? service;

  const AppUpdateCard({
    super.key,
    this.compact = false,
    this.service,
  });

  @override
  ConsumerState<AppUpdateCard> createState() => _AppUpdateCardState();
}

class _AppUpdateCardState extends ConsumerState<AppUpdateCard> {
  AppUpdateService get _service => widget.service ?? AppUpdateService.instance;

  bool _isChecking = false;
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  AppUpdateInfo? _info;
  String? _statusMessage;
  bool _statusIsError = false;

  Future<void> _checkForUpdates(String lang) async {
    if (_isChecking || _isDownloading) return;
    setState(() {
      _isChecking = true;
      _statusMessage = null;
      _statusIsError = false;
    });

    final info = await _service.checkForUpdate();
    if (!mounted) return;

    setState(() {
      _isChecking = false;
      _info = info;
      if (info.status == AppUpdateStatus.upToDate) {
        _statusIsError = false;
        _statusMessage = AppTranslations.pick(
          lang,
          en: 'You are on the latest version (v${info.currentVersion}).',
          mr: 'तुम्ही नवीनतम आवृत्तीवर (v${info.currentVersion}) आहात.',
          hi: 'आप नवीनतम संस्करण (v${info.currentVersion}) पर हैं।',
        );
      } else if (info.status == AppUpdateStatus.updateAvailable) {
        _statusIsError = false;
        _statusMessage = AppTranslations.pick(
          lang,
          en: 'New version v${info.latestVersion} is ready to install.',
          mr: 'नवीन आवृत्ती v${info.latestVersion} स्थापित करण्यासाठी तयार आहे.',
          hi: 'नया संस्करण v${info.latestVersion} इंस्टॉल करने के लिए तैयार है।',
        );
      } else if (info.status == AppUpdateStatus.error) {
        _statusIsError = true;
        _statusMessage = info.errorMessage ??
            AppTranslations.pick(
              lang,
              en: 'Unable to check for updates right now. Older versions continue working normally.',
              mr: 'सध्या अद्यतने तपासता आली नाहीत. जुनी आवृत्ती नेहमीप्रमाणे कार्यरत राहील.',
              hi: 'अभी अपडेट की जांच नहीं हो सकी। पुराना संस्करण सामान्य रूप से काम करता रहेगा।',
            );
      }
    });
  }

  Future<void> _startUpdate(String lang) async {
    final info = _info;
    if (info == null || _isDownloading) return;

    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
      _statusMessage = AppTranslations.pick(
        lang,
        en: 'Preparing update v${info.latestVersion}...',
        mr: 'अद्यतन v${info.latestVersion} तयार होत आहे...',
        hi: 'अपडेट v${info.latestVersion} तैयार हो रहा है...',
      );
      _statusIsError = false;
    });

    final result = await _service.downloadAndInstall(
      info,
      onProgress: (p) {
        if (mounted) setState(() => _downloadProgress = p);
      },
    );

    if (!mounted) return;
    setState(() {
      _isDownloading = false;
      _statusIsError = !result.success;
      _statusMessage = result.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final currentVersion = AppUpdateService.currentVersion;
    final hasUpdate = _info?.hasUpdate == true;
    final isUpToDate = _info?.status == AppUpdateStatus.upToDate;

    final Color badgeBg = hasUpdate
        ? const Color(0xFFDCFCE7)
        : isUpToDate
            ? const Color(0xFFE0F2FE)
            : const Color(0xFFF1F5F9);
    final Color badgeFg = hasUpdate
        ? const Color(0xFF15803D)
        : isUpToDate
            ? const Color(0xFF0369A1)
            : const Color(0xFF475569);
    final String badgeText = hasUpdate
        ? AppTranslations.pick(
            lang,
            en: 'v${_info!.latestVersion} Available',
            mr: 'v${_info!.latestVersion} उपलब्ध',
            hi: 'v${_info!.latestVersion} उपलब्ध',
          )
        : isUpToDate
            ? AppTranslations.pick(
                lang,
                en: 'Up to Date',
                mr: 'अद्ययावत',
                hi: 'अप टू डेट',
              )
            : 'v$currentVersion';

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(widget.compact ? 16 : 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(widget.compact ? 16 : 20),
        border: Border.all(
          color: hasUpdate ? const Color(0xFF86EFAC) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(widget.compact ? 9 : 11),
                decoration: BoxDecoration(
                  color: hasUpdate
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFE0F2FE),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  hasUpdate
                      ? Icons.system_update_alt_rounded
                      : Icons.system_update_rounded,
                  color: hasUpdate
                      ? const Color(0xFF16A34A)
                      : const Color(0xFF0284C7),
                  size: widget.compact ? 20 : 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'App Updates',
                        mr: 'ॲप अद्यतने (Updates)',
                        hi: 'ऐप अपडेट',
                      ),
                      style: TextStyle(
                        fontSize: widget.compact ? 15 : 17,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${AppUpdateService.currentPlatformLabel} • v$currentVersion',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: badgeFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            AppTranslations.pick(
              lang,
              en: 'Install the latest release anytime. Updating is optional—older versions continue working safely without data loss.',
              mr: 'कधीही नवीनतम आवृत्ती स्थापित करा. अद्यतन ऐच्छिक आहे—जुनी आवृत्ती कोणत्याही डेटा नुकसानाशिवाय सुरू राहते.',
              hi: 'कभी भी नवीनतम संस्करण इंस्टॉल करें। अपडेट वैकल्पिक है—पुराना संस्करण बिना किसी डेटा हानि के चलता रहता है।',
            ),
            style: const TextStyle(
              fontSize: 12.5,
              color: Color(0xFF475569),
              height: 1.4,
            ),
          ),
          if (_info != null && hasUpdate && _info!.releaseNotes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 110),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: SingleChildScrollView(
                child: Text(
                  _info!.releaseNotes,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF334155),
                    height: 1.4,
                  ),
                ),
              ),
            ),
          ],
          if (_isDownloading) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: _downloadProgress > 0 ? _downloadProgress : null,
                minHeight: 7,
                backgroundColor: const Color(0xFFE0F2FE),
                color: const Color(0xFF0284C7),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${(_downloadProgress * 100).toStringAsFixed(0)}%',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0369A1),
              ),
            ),
          ],
          if (_statusMessage != null && _statusMessage!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: _statusIsError
                    ? const Color(0xFFFEF2F2)
                    : hasUpdate
                        ? const Color(0xFFF0FDF4)
                        : const Color(0xFFF0F9FF),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _statusIsError
                      ? const Color(0xFFFECACA)
                      : hasUpdate
                          ? const Color(0xFFBBF7D0)
                          : const Color(0xFFBAE6FD),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    _statusIsError
                        ? Icons.info_outline_rounded
                        : hasUpdate
                            ? Icons.new_releases_rounded
                            : Icons.check_circle_outline_rounded,
                    size: 16,
                    color: _statusIsError
                        ? const Color(0xFFDC2626)
                        : hasUpdate
                            ? const Color(0xFF16A34A)
                            : const Color(0xFF0284C7),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _statusMessage!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: _statusIsError
                            ? const Color(0xFF991B1B)
                            : hasUpdate
                                ? const Color(0xFF166534)
                                : const Color(0xFF075985),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (hasUpdate)
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: EdgeInsets.symmetric(
                      horizontal: widget.compact ? 16 : 20,
                      vertical: widget.compact ? 11 : 13,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: _isDownloading ? null : () => _startUpdate(lang),
                  icon: _isDownloading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.download_rounded, size: 18),
                  label: Text(
                    _isDownloading
                        ? AppTranslations.pick(
                            lang,
                            en: 'Downloading...',
                            mr: 'डाउनलोड होत आहे...',
                            hi: 'डाउनलोड हो रहा है...',
                          )
                        : AppTranslations.pick(
                            lang,
                            en: _info?.platformAsset != null &&
                                    _info!.platformAsset!.formattedSize.isNotEmpty
                                ? 'Update Now (${_info!.platformAsset!.formattedSize})'
                                : 'Update Now',
                            mr: 'आता अद्यतन करा',
                            hi: 'अभी अपडेट करें',
                          ),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      hasUpdate ? const Color(0xFFF1F5F9) : const Color(0xFF0284C7),
                  foregroundColor:
                      hasUpdate ? const Color(0xFF0F172A) : Colors.white,
                  elevation: 0,
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.compact ? 16 : 20,
                    vertical: widget.compact ? 11 : 13,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: (_isChecking || _isDownloading)
                    ? null
                    : () => _checkForUpdates(lang),
                icon: _isChecking
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: hasUpdate
                              ? const Color(0xFF0F172A)
                              : Colors.white,
                        ),
                      )
                    : const Icon(Icons.refresh_rounded, size: 18),
                label: Text(
                  _isChecking
                      ? AppTranslations.pick(
                          lang,
                          en: 'Checking...',
                          mr: 'तपासत आहे...',
                          hi: 'जांच हो रही है...',
                        )
                      : AppTranslations.pick(
                          lang,
                          en: 'Check for Updates',
                          mr: 'अद्यतने तपासा',
                          hi: 'अपडेट जांचें',
                        ),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF334155),
                  side: const BorderSide(color: Color(0xFFCBD5E1)),
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.compact ? 14 : 16,
                    vertical: widget.compact ? 11 : 13,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => _service.openUrlExternally(
                  _info?.releasePageUrl ?? AppUpdateService.releasesPageUrl,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: Text(
                  AppTranslations.pick(
                    lang,
                    en: 'Releases',
                    mr: 'रिलीझ पृष्ठ',
                    hi: 'रिलीज़ पेज',
                  ),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

