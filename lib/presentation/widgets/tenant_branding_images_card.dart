import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/localization/app_translations.dart';
import '../../core/services/tenant_branding_helper.dart';
import '../../core/theme/app_colors.dart';
import 'app_storage_image.dart';

/// Shared Profile Photo & Party Logo card rendered inside Complete Profile
/// across Desktop and Mobile.
class TenantBrandingImagesCard extends ConsumerStatefulWidget {
  final String lang;
  final String tenantId;
  final String profileImageUrl;
  final String partyLogoUrl;
  final Map<String, dynamic> rawConfig;
  final void Function({
    required String profileImageUrl,
    required String partyLogoUrl,
    required Map<String, dynamic> updatedConfig,
  })
  onChanged;

  const TenantBrandingImagesCard({
    super.key,
    required this.lang,
    required this.tenantId,
    required this.profileImageUrl,
    required this.partyLogoUrl,
    required this.rawConfig,
    required this.onChanged,
  });

  @override
  ConsumerState<TenantBrandingImagesCard> createState() =>
      _TenantBrandingImagesCardState();
}

class _TenantBrandingImagesCardState
    extends ConsumerState<TenantBrandingImagesCard> {
  String? _uploadingMedia; // 'profile' | 'party'
  Uint8List? _pendingProfileBytes;
  Uint8List? _pendingPartyBytes;

  bool get _isMobileDevice =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<void> _onUploadPressed(bool isProfile) async {
    if (_uploadingMedia != null) return;
    if (!_isMobileDevice) {
      await _pickAndUpload(isProfile, ImageSource.gallery);
      return;
    }

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isProfile
                    ? AppTranslations.pick(
                        widget.lang,
                        en: 'Choose Profile Photo Source',
                        mr: 'प्रोफाईल फोटो स्रोत निवडा',
                        hi: 'प्रोफ़ाइल फ़ोटो स्रोत चुनें',
                      )
                    : AppTranslations.pick(
                        widget.lang,
                        en: 'Choose Party Logo Source',
                        mr: 'पक्ष चिन्ह स्रोत निवडा',
                        hi: 'पार्टी लोगो स्रोत चुनें',
                      ),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.slate900,
                ),
              ),
              const SizedBox(height: 14),
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: AppColors.slate200),
                ),
                leading: const Icon(
                  Icons.camera_alt_rounded,
                  color: AppColors.brandPrimary,
                ),
                title: Text(
                  AppTranslations.pick(
                    widget.lang,
                    en: 'Take Photo (Camera)',
                    mr: 'कॅमेरा',
                    hi: 'कैमरा',
                  ),
                ),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              const SizedBox(height: 10),
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: AppColors.slate200),
                ),
                leading: const Icon(
                  Icons.photo_library_rounded,
                  color: AppColors.brandPrimary,
                ),
                title: Text(
                  AppTranslations.pick(
                    widget.lang,
                    en: 'Choose from Gallery / Files',
                    mr: 'गॅलरी / फाइल्स मधून निवडा',
                    hi: 'गैलरी / फ़ाइल से चुनें',
                  ),
                ),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );

    if (source == null || !mounted) return;
    await _pickAndUpload(isProfile, source);
  }

  Future<void> _pickAndUpload(bool isProfile, ImageSource source) async {
    if (_uploadingMedia != null) return;
    final assetType = isProfile ? 'profile' : 'party';
    final configKey = isProfile ? 'profile_image_url' : 'party_logo_url';

    try {
      final picked = await TenantBrandingHelper.pickImage(source: source);
      if (picked == null || !mounted) return;

      setState(() {
        _uploadingMedia = assetType;
        if (isProfile) {
          _pendingProfileBytes = picked.bytes;
        } else {
          _pendingPartyBytes = picked.bytes;
        }
      });

      final currentUrl =
          isProfile ? widget.profileImageUrl : widget.partyLogoUrl;
      final res = await TenantBrandingHelper.uploadAndSave(
        ref: ref,
        tenantId: widget.tenantId,
        configKey: configKey,
        assetType: assetType,
        bytes: picked.bytes,
        fileName: picked.fileName,
        contentType: picked.contentType,
        previousPathOrUrl: currentUrl,
        baseConfig: widget.rawConfig,
      );

      if (!mounted) return;
      setState(() {
        _uploadingMedia = null;
        if (isProfile) {
          _pendingProfileBytes = null;
        } else {
          _pendingPartyBytes = null;
        }
      });

      widget.onChanged(
        profileImageUrl: isProfile ? res.storagePath : widget.profileImageUrl,
        partyLogoUrl: isProfile ? widget.partyLogoUrl : res.storagePath,
        updatedConfig: res.updatedConfig,
      );

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.brandPrimary,
          content: Text(
            isProfile
                ? AppTranslations.pick(
                    widget.lang,
                    en: 'Profile photo updated successfully',
                    mr: 'प्रोफाइल फोटो यशस्वीरित्या अद्यतनित केला',
                    hi: 'प्रोफ़ाइल फ़ोटो सफलतापूर्वक अपडेट किया गया',
                  )
                : AppTranslations.pick(
                    widget.lang,
                    en: 'Party logo updated successfully',
                    mr: 'पक्ष चिन्ह यशस्वीरित्या अद्यतनित केले',
                    hi: 'पार्टी लोगो सफलतापूर्वक अपडेट किया गया',
                  ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _uploadingMedia = null;
        _pendingProfileBytes = null;
        _pendingPartyBytes = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFDC2626),
          content: Text(
            AppTranslations.pick(
              widget.lang,
              en: 'Failed to upload image: $e',
              mr: 'प्रतिमा अपलोड करण्यात अयशस्वी: $e',
              hi: 'छवि अपलोड करने में विफल: $e',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _handleRemove(bool isProfile) async {
    if (_uploadingMedia != null) return;
    final assetType = isProfile ? 'profile' : 'party';
    final configKey = isProfile ? 'profile_image_url' : 'party_logo_url';
    final previous = isProfile ? widget.profileImageUrl : widget.partyLogoUrl;

    setState(() => _uploadingMedia = assetType);
    try {
      final updated = await TenantBrandingHelper.removeAndClear(
        ref: ref,
        tenantId: widget.tenantId,
        configKey: configKey,
        previousPathOrUrl: previous,
        baseConfig: widget.rawConfig,
      );
      if (!mounted) return;
      setState(() => _uploadingMedia = null);

      widget.onChanged(
        profileImageUrl: isProfile ? '' : widget.profileImageUrl,
        partyLogoUrl: isProfile ? widget.partyLogoUrl : '',
        updatedConfig: updated,
      );

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isProfile
                ? AppTranslations.pick(
                    widget.lang,
                    en: 'Profile photo removed',
                    mr: 'प्रोफाइल फोटो काढून टाकला',
                    hi: 'प्रोफ़ाइल फ़ोटो हटाया गया',
                  )
                : AppTranslations.pick(
                    widget.lang,
                    en: 'Party logo removed',
                    mr: 'पक्ष चिन्ह काढून टाकले',
                    hi: 'पार्टी लोगो हटाया गया',
                  ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploadingMedia = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFDC2626),
          content: Text('Error: $e'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFBAE6FD)),
                ),
                child: const Icon(
                  Icons.photo_library_outlined,
                  color: AppColors.brandPrimary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppTranslations.pick(
                        widget.lang,
                        en: 'Images (Profile Photo & Party Logo)',
                        mr: 'प्रोफाइल फोटो आणि पक्ष चिन्ह',
                        hi: 'छवियाँ (प्रोफ़ाइल फ़ोटो और पार्टी लोगो)',
                      ),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.slate900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppTranslations.pick(
                        widget.lang,
                        en: 'Shown on your portal header, sidebar, dashboard and synced across web & mobile.',
                        mr: 'पोर्टल हेडर, साइडबार आणि डॅशबोर्डवर दिसते आणि वेब व मोबाईलमध्ये सिंक राहते.',
                        hi: 'पोर्टल हेडर, साइडबार और डैशबोर्ड पर दिखता है तथा वेब व मोबाइल में सिंक रहता है।',
                      ),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.slate500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final stackVertically = constraints.maxWidth < 640;
              final isCompact = constraints.maxWidth < 460;
              final profileTile = _buildAssetTile(
                isProfile: true,
                pathOrUrl: widget.profileImageUrl,
                pendingBytes: _pendingProfileBytes,
                isUploading: _uploadingMedia == 'profile',
                isCompact: isCompact,
              );
              final partyTile = _buildAssetTile(
                isProfile: false,
                pathOrUrl: widget.partyLogoUrl,
                pendingBytes: _pendingPartyBytes,
                isUploading: _uploadingMedia == 'party',
                isCompact: isCompact,
              );

              if (stackVertically) {
                return Column(
                  children: [
                    profileTile,
                    const SizedBox(height: 14),
                    partyTile,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: profileTile),
                  const SizedBox(width: 16),
                  Expanded(child: partyTile),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAssetTile({
    required bool isProfile,
    required String pathOrUrl,
    required Uint8List? pendingBytes,
    required bool isUploading,
    bool isCompact = false,
  }) {
    final previewSize = isCompact ? 70.0 : 84.0;
    final logoInnerSize = previewSize - 12.0;
    final hasImage = pathOrUrl.trim().isNotEmpty;
    final title = isProfile
        ? AppTranslations.pick(
            widget.lang,
            en: 'Profile Photo',
            mr: 'प्रोफाइल फोटो',
            hi: 'प्रोफ़ाइल फ़ोटो',
          )
        : AppTranslations.pick(
            widget.lang,
            en: 'Party Logo',
            mr: 'पक्ष चिन्ह (लोगो)',
            hi: 'पार्टी लोगो',
          );
    final hint = isProfile
        ? AppTranslations.pick(
            widget.lang,
            en: 'Square portrait photo (JPG, PNG, WebP)',
            mr: 'चौकोनी फोटो (JPG, PNG, WebP)',
            hi: 'चौकोर फोटो (JPG, PNG, WebP)',
          )
        : AppTranslations.pick(
            widget.lang,
            en: 'Transparent PNG or official party emblem',
            mr: 'पक्षाचे अधिकृत चिन्ह (PNG / JPG)',
            hi: 'पार्टी का आधिकारिक चिह्न (PNG / JPG)',
          );

    return Container(
      padding: EdgeInsets.all(isCompact ? 12 : 16),
      decoration: BoxDecoration(
        color: AppColors.slate50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: hasImage ? const Color(0xFFBAE6FD) : AppColors.slate200,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: previewSize,
                height: previewSize,
                padding: isProfile ? EdgeInsets.zero : const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: isProfile ? const Color(0xFFF0F9FF) : Colors.white,
                  shape: isProfile ? BoxShape.circle : BoxShape.rectangle,
                  borderRadius: isProfile ? null : BorderRadius.circular(12),
                  border: Border.all(
                    color: hasImage
                        ? const Color(0xFF7DD3FC)
                        : AppColors.slate200,
                    width: 1.5,
                  ),
                ),
                child: pendingBytes != null
                    ? (isProfile
                        ? ClipOval(
                            child: Image.memory(
                              pendingBytes,
                              width: previewSize,
                              height: previewSize,
                              fit: BoxFit.cover,
                            ),
                          )
                        : ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.memory(
                              pendingBytes,
                              width: logoInnerSize,
                              height: logoInnerSize,
                              fit: BoxFit.contain,
                            ),
                          ))
                    : AppStorageImage(
                        pathOrUrl: pathOrUrl,
                        bucket: 'app-assets',
                        width: isProfile ? previewSize : logoInnerSize,
                        height: isProfile ? previewSize : logoInnerSize,
                        isCircle: isProfile,
                        borderRadius:
                            isProfile ? null : BorderRadius.circular(8),
                        fit: isProfile ? BoxFit.cover : BoxFit.contain,
                        backgroundColor:
                            isProfile ? const Color(0xFFF0F9FF) : Colors.white,
                        fallback: Icon(
                          isProfile
                              ? Icons.person_outline_rounded
                              : Icons.flag_outlined,
                          size: 34,
                          color: AppColors.brandPrimary,
                        ),
                      ),
              ),
              if (isUploading)
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.72),
                      shape: isProfile ? BoxShape.circle : BoxShape.rectangle,
                      borderRadius:
                          isProfile ? null : BorderRadius.circular(12),
                    ),
                    child: const Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: AppColors.brandPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.slate900,
                        ),
                      ),
                    ),
                    if (hasImage) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE0F2FE),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          AppTranslations.pick(
                            widget.lang,
                            en: 'Set',
                            mr: 'सेट केलेले',
                            hi: 'सेट',
                          ),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF0369A1),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  hint,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.slate500,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.brandPrimary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        minimumSize: const Size(0, 36),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
                      onPressed: isUploading
                          ? null
                          : () => _onUploadPressed(isProfile),
                      icon: const Icon(Icons.upload_rounded, size: 16),
                      label: Text(
                        hasImage
                            ? AppTranslations.pick(
                                widget.lang,
                                en: 'Change',
                                mr: 'बदला',
                                hi: 'बदलें',
                              )
                            : AppTranslations.pick(
                                widget.lang,
                                en: 'Upload',
                                mr: 'अपलोड करा',
                                hi: 'अपलोड करें',
                              ),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (hasImage)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFDC2626),
                          backgroundColor: const Color(0xFFFEF2F2),
                          side: const BorderSide(color: Color(0xFFFCA5A5)),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          minimumSize: const Size(0, 36),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                        onPressed:
                            isUploading ? null : () => _handleRemove(isProfile),
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 16,
                        ),
                        label: Text(
                          AppTranslations.pick(
                            widget.lang,
                            en: 'Remove',
                            mr: 'काढा',
                            hi: 'हटाएँ',
                          ),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
