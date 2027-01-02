import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/localization/app_translations.dart';
import '../../core/services/app_update_service.dart';
import '../providers/language_provider.dart';

/// Clean, executive-ready App Update card for Mobile & Desktop Settings.
///
/// Intentionally hides developer links, URLs, and technical details so office
/// leaders and staff only see version status, plain release highlights, and
/// one-tap in-place updating.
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

class _AppUpdateCardState extends ConsumerState<AppUpdateCard>
    with WidgetsBindingObserver {
  AppUpdateService get _service => widget.service ?? AppUpdateService.instance;

  bool _isChecking = false;
  bool _isDownloading = false;
  bool _awaitingInstallPermission = false;
  double _downloadProgress = 0.0;
  AppUpdateInfo? _info;
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _awaitingInstallPermission &&
        !_isDownloading) {
      _resumeInstallAfterPermission();
    }
  }

  Future<void> _resumeInstallAfterPermission() async {
    _awaitingInstallPermission = false;
    final canInstall = await _service.canInstallAndroidUpdates();
    if (!mounted || !canInstall || _info == null) return;
    final lang = ref.read(appLanguageProvider);
    await _startUpdate(lang);
  }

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
          en: 'Your Krishnaniti office portal is up to date (v${info.currentVersion}).',
          mr: 'तुमचे कृष्णनीती कार्यालयीन ॲप अद्ययावत आहे (v${info.currentVersion}).',
          hi: 'आपका कृष्णनीति कार्यालय ऐप अप टू डेट है (v${info.currentVersion})।',
        );
      } else if (info.status == AppUpdateStatus.updateAvailable) {
        _statusIsError = false;
        _statusMessage = AppTranslations.pick(
          lang,
          en: 'New version v${info.latestVersion} is ready. Your existing records and login will stay safe.',
          mr: 'नवीन आवृत्ती v${info.latestVersion} तयार आहे. तुमची सर्व माहिती व लॉगिन सुरक्षित राहतील.',
          hi: 'नया संस्करण v${info.latestVersion} तैयार है। आपका डेटा और लॉगिन सुरक्षित रहेंगे।',
        );
      } else if (info.status == AppUpdateStatus.error) {
        _statusIsError = true;
        _statusMessage = info.errorMessage ??
            AppTranslations.pick(
              lang,
              en: 'Unable to check right now. Your current version keeps working normally.',
              mr: 'सध्या अद्यतन तपासता आले नाही. सध्याची आवृत्ती नेहमीप्रमाणे कार्यरत राहील.',
              hi: 'अभी जांच नहीं हो सकी। वर्तमान संस्करण सामान्य रूप से काम करता रहेगा।',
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
        en: 'Preparing your update to v${info.latestVersion}...',
        mr: 'आवृत्ती v${info.latestVersion} चे अद्यतन तयार होत आहे...',
        hi: 'संस्करण v${info.latestVersion} का अपडेट तैयार हो रहा है...',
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
      _awaitingInstallPermission = result.needsInstallPermission;
      _statusIsError = !result.success && !result.needsInstallPermission;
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
            en: 'Update Ready',
            mr: 'अद्यतन उपलब्ध',
            hi: 'अपडेट उपलब्ध',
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
                        mr: 'ॲप अद्यतने',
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
              en: 'Keep your office portal updated with the latest improvements. Updates install directly on this app and keep all records safe.',
              mr: 'तुमचे कार्यालयीन ॲप नवीन सुधारणांसह अद्ययावत ठेवा. अद्यतन थेट या ॲपवर स्थापित होते आणि तुमची सर्व माहिती सुरक्षित राहते.',
              hi: 'अपने कार्यालय ऐप को नवीनतम सुधारों के साथ अपडेट रखें। अपडेट सीधे इसी ऐप पर इंस्टॉल होता है और आपका सारा डेटा सुरक्षित रहता है।',
            ),
            style: const TextStyle(
              fontSize: 12.5,
              color: Color(0xFF475569),
              height: 1.4,
            ),
          ),
          if (_info != null && hasUpdate && _info!.releaseNotes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              AppTranslations.pick(
                lang,
                en: "What's New in v${_info!.latestVersion}",
                mr: 'आवृत्ती v${_info!.latestVersion} मधील नवीन बदल',
                hi: 'संस्करण v${_info!.latestVersion} में नया क्या है',
              ),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 6),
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
                    height: 1.45,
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
              AppTranslations.pick(
                lang,
                en: 'Downloading update… ${(_downloadProgress * 100).toStringAsFixed(0)}%',
                mr: 'अद्यतन डाउनलोड होत आहे… ${(_downloadProgress * 100).toStringAsFixed(0)}%',
                hi: 'अपडेट डाउनलोड हो रहा है… ${(_downloadProgress * 100).toStringAsFixed(0)}%',
              ),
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
                      : const Icon(Icons.system_update_alt_rounded, size: 18),
                  label: Text(
                    _isDownloading
                        ? AppTranslations.pick(
                            lang,
                            en: 'Updating...',
                            mr: 'अद्यतन होत आहे...',
                            hi: 'अपडेट हो रहा है...',
                          )
                        : AppTranslations.pick(
                            lang,
                            en: 'Update Now',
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
            ],
          ),
        ],
      ),
    );
  }
}
