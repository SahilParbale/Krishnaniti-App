import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/localization/app_translations.dart';
import '../../core/services/supabase_service.dart';
import '../providers/language_provider.dart';
import 'app_modal_sheet.dart';

/// Standardized Image / Document Upload widget across all popups.
/// Directly mirrors Nagarsevak-Managment MultiFileUpload with two unified buttons:
/// [Camera] (कॅमेरा) and [Phone Storage / Gallery] (फोन स्टोरेज / गॅलरी)
/// followed by thumbnail previews with remove (X) capability.
class AppImagePickerField extends StatefulWidget {
  final String? label;
  final bool isRequired;
  final bool isMarathi;
  final bool allowMultiple;
  final List<XFile> initialFiles;
  final String? initialUrl;
  final bool? enableCamera;
  final ValueChanged<List<XFile>> onFilesChanged;
  final VoidCallback? onInitialUrlRemoved;

  const AppImagePickerField({
    super.key,
    this.label,
    this.isRequired = false,
    this.isMarathi = false,
    this.allowMultiple = false,
    this.initialFiles = const [],
    this.initialUrl,
    this.enableCamera,
    required this.onFilesChanged,
    this.onInitialUrlRemoved,
  });

  @override
  State<AppImagePickerField> createState() => _AppImagePickerFieldState();
}

class _AppImagePickerFieldState extends State<AppImagePickerField> {
  final ImagePicker _picker = ImagePicker();
  late List<XFile> _files;
  String? _existingUrl;
  bool _isPicking = false;

  void _addUniqueFiles(List<XFile> incoming) {
    final seenPaths = _files.map((f) => f.path.trim()).toSet();
    for (final file in incoming) {
      final pathKey = file.path.trim();
      if (pathKey.isNotEmpty && !seenPaths.add(pathKey)) {
        continue;
      }
      _files.add(file);
    }
  }

  @override
  void initState() {
    super.initState();
    _files = List.from(widget.initialFiles);
    _existingUrl = widget.initialUrl;
  }

  @override
  void didUpdateWidget(covariant AppImagePickerField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialFiles != oldWidget.initialFiles) {
      _files = List.from(widget.initialFiles);
    }
    if (widget.initialUrl != oldWidget.initialUrl) {
      _existingUrl = widget.initialUrl;
    }
  }

  String? _pickingSource;

  Future<void> _pick(ImageSource source) async {
    if (_isPicking) return;
    setState(() {
      _isPicking = true;
      _pickingSource = source == ImageSource.camera ? 'camera' : 'gallery';
    });
    try {
      final isDesktopPlatform = kIsWeb || (!kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux));
      if (source == ImageSource.gallery || isDesktopPlatform) {
        List<PlatformFile> platformFiles = const [];
        var usedFilePicker = false;
        try {
          // Use FilePicker to allow images and PDF / document files matching web MultiFileUpload
          const supportedExtensions = [
            'jpg', 'jpeg', 'png', 'webp', 'heic', 'gif',
            'mp4', 'mov', 'webm', 'mkv',
            'mp3', 'm4a', 'wav',
            'pdf', 'doc', 'docx', 'xlsx', 'xls', 'txt',
          ];
          if (widget.allowMultiple) {
            platformFiles = await FilePicker.pickFiles(
              type: FileType.custom,
              allowedExtensions: supportedExtensions,
            );
          } else {
            final single = await FilePicker.pickFile(
              type: FileType.custom,
              allowedExtensions: supportedExtensions,
            );
            platformFiles = single != null ? [single] : const [];
          }
          usedFilePicker = true;
        } catch (_) {
          // Fall back to image_picker only when FilePicker itself throws.
        }

        if (usedFilePicker) {
          if (platformFiles.isNotEmpty) {
            final newXFiles = platformFiles.map((f) => f.xFile).toList();
            if (newXFiles.isNotEmpty && mounted) {
              setState(() {
                if (widget.allowMultiple) {
                  _addUniqueFiles(newXFiles);
                } else {
                  _files = [newXFiles.first];
                  _existingUrl = null;
                }
              });
              widget.onFilesChanged(List<XFile>.from(_files));
            }
          }
          return;
        }
      }

      final picked = await _picker.pickImage(source: source);
      if (picked != null && mounted) {
        setState(() {
          if (widget.allowMultiple) {
            _addUniqueFiles([picked]);
          } else {
            _files = [picked];
            _existingUrl = null;
          }
        });
        widget.onFilesChanged(List<XFile>.from(_files));
      }
    } catch (_) {
      if (mounted) {
        final lang = appLanguageValueNotifier.value;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppTranslations.pick(
                lang,
                en: 'Failed to pick file or document',
                mr: 'फाईल किंवा फोटो निवडताना त्रुटी आली',
                hi: 'फ़ाइल या फ़ोटो चुनने में त्रुटि हुई',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isPicking = false;
          _pickingSource = null;
        });
      } else {
        _isPicking = false;
        _pickingSource = null;
      }
    }
  }

  void _removeFile(int index) {
    if (index < 0 || index >= _files.length) return;
    setState(() {
      _files.removeAt(index);
    });
    widget.onFilesChanged(List<XFile>.from(_files));
  }

  void _removeExistingUrl() {
    setState(() {
      _existingUrl = null;
    });
    widget.onInitialUrlRemoved?.call();
  }

  Widget _buildDeleteBadge(VoidCallback onTap, String lang) {
    return Tooltip(
      message: AppTranslations.pick(lang, en: 'Delete photo', mr: 'फोटो हटवा', hi: 'फ़ोटो हटाएं'),
      child: Material(
        color: const Color(0xFFEF4444),
        shape: const CircleBorder(
          side: BorderSide(color: Colors.white, width: 1.5),
        ),
        elevation: 2,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: const SizedBox(
            width: 24,
            height: 24,
            child: Icon(Icons.close_rounded, size: 14, color: Colors.white),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: appLanguageValueNotifier,
      builder: (context, activeLang, _) {
        final lang = (activeLang == 'en' && widget.isMarathi) ? 'mr' : activeLang;
        final hasImages = _files.isNotEmpty || (_existingUrl != null && _existingUrl!.isNotEmpty);
        final isDesktopPlatform = kIsWeb || (!kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux));
        final allowCamera = (widget.enableCamera ?? !isDesktopPlatform) && !isDesktopPlatform;
        final sizeLimit = AppTranslations.formatDigits('50MB', lang);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.label != null && widget.label!.isNotEmpty)
              AppFieldLabel(
                label: widget.label!,
                isRequired: widget.isRequired,
                optionalHint: AppTranslations.pick(lang, en: 'Optional', mr: 'ऐच्छिक', hi: 'वैकल्पिक'),
              ),

            // Attachment Selector: Desktop Dropzone (No Camera on PC) vs Mobile Buttons
            if (!allowCamera)
              Material(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: _isPicking ? null : () => _pick(ImageSource.gallery),
                  borderRadius: BorderRadius.circular(12),
                  hoverColor: const Color(0xFFEFF6FF),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: _isPicking
                                ? const SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: Color(0xFF0284C7),
                                    ),
                                  )
                                : const Icon(
                                    Icons.cloud_upload_outlined,
                                    size: 24,
                                    color: Color(0xFF0284C7),
                                  ),
                          ),
                        const SizedBox(height: 8),
                        Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Click to upload or browse photos / files',
                            mr: 'अपलोड करण्यासाठी क्लिक करा किंवा निवडा',
                            hi: 'अपलोड करने के लिए क्लिक करें या फ़ाइल चुनें',
                          ),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF334155),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.allowMultiple
                              ? AppTranslations.pick(
                                  lang,
                                  en: 'Select one or more photos or documents (Max $sizeLimit)',
                                  mr: 'एकापेक्षा जास्त फोटो/कागदपत्रे निवडा (कमाल $sizeLimit)',
                                  hi: 'एक या अधिक फ़ोटो या दस्तावेज़ चुनें (अधिकतम $sizeLimit)',
                                )
                              : AppTranslations.pick(
                                  lang,
                                  en: 'Select photo or document (Max $sizeLimit)',
                                  mr: 'फोटो किंवा कागदपत्र निवडा (कमाल $sizeLimit)',
                                  hi: 'फ़ोटो या दस्तावेज़ चुनें (अधिकतम $sizeLimit)',
                                ),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              // Mobile: Two side-by-side action buttons: Camera & Phone Storage
              Row(
                children: [
                  // 1. Camera Button
                  Expanded(
                    child: Material(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        onTap: _isPicking ? null : () => _pick(ImageSource.camera),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFCBD5E1)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: const BoxDecoration(
                                  color: Color(0xFFEFF6FF),
                                  shape: BoxShape.circle,
                                ),
                                child: (_isPicking && _pickingSource == 'camera')
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Color(0xFF0284C7),
                                        ),
                                      )
                                    : const Icon(
                                        Icons.camera_alt_outlined,
                                        size: 18,
                                        color: Color(0xFF0284C7),
                                      ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      AppTranslations.pick(lang, en: 'Camera', mr: 'कॅमेरा', hi: 'कैमरा'),
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1E293B),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      AppTranslations.pick(lang, en: 'Take photo', mr: 'फोटो काढा', hi: 'फ़ोटो लें'),
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: Color(0xFF64748B),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),

                  // 2. Phone Storage / Gallery Button
                  Expanded(
                    child: Material(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        onTap: _isPicking ? null : () => _pick(ImageSource.gallery),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFCBD5E1)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: const BoxDecoration(
                                  color: Color(0xFFECFDF5),
                                  shape: BoxShape.circle,
                                ),
                                child: (_isPicking && _pickingSource == 'gallery')
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Color(0xFF059669),
                                        ),
                                      )
                                    : const Icon(
                                        Icons.photo_library_outlined,
                                        size: 18,
                                        color: Color(0xFF059669),
                                      ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      AppTranslations.pick(lang, en: 'Phone Storage', mr: 'फोन स्टोरेज', hi: 'फ़ोन स्टोरेज'),
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1E293B),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      AppTranslations.pick(lang, en: 'From gallery', mr: 'गॅलरी निवडा', hi: 'गैलरी से चुनें'),
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: Color(0xFF64748B),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),

        // Previews of selected images
        if (hasImages) ...[
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(top: 10, right: 8, bottom: 2),
            child: Row(
              children: [
                // Existing URL preview
                if (_existingUrl != null && _existingUrl!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: 68,
                            height: 68,
                            color: const Color(0xFFF1F5F9),
                            child: FutureBuilder<String>(
                              future: SupabaseService.instance.getSignedStorageUrl(_existingUrl!, bucket: 'documents'),
                              builder: (context, snap) {
                                if (snap.connectionState == ConnectionState.waiting &&
                                    !_existingUrl!.startsWith('http')) {
                                  return const Center(
                                    child: SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    ),
                                  );
                                }
                                final loadUrl = (snap.hasData && snap.data!.isNotEmpty) ? snap.data! : _existingUrl!;
                                return Image.network(
                                  loadUrl,
                                  fit: BoxFit.cover,
                                  loadingBuilder: (context, child, loadingProgress) {
                                    if (loadingProgress == null) return child;
                                    return const Center(
                                      child: SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      ),
                                    );
                                  },
                                  errorBuilder: (_, _, _) => const Center(
                                    child: Icon(Icons.broken_image_rounded, size: 24, color: Color(0xFF94A3B8)),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        Positioned(
                          top: -8,
                          right: -8,
                          child: _buildDeleteBadge(_removeExistingUrl, lang),
                        ),
                      ],
                    ),
                  ),

                // Newly picked local files
                ..._files.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final file = entry.value;
                  final isPdf = file.name.toLowerCase().endsWith('.pdf');

                  return Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: 68,
                            height: 68,
                            color: isPdf ? const Color(0xFFFEF2F2) : const Color(0xFFF1F5F9),
                            child: isPdf
                                ? Center(
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        const Icon(Icons.picture_as_pdf_rounded, size: 24, color: Color(0xFFDC2626)),
                                        const SizedBox(height: 2),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 4),
                                          child: Text(
                                            file.name,
                                            style: const TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF991B1B)),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                : kIsWeb
                                    ? FutureBuilder<Uint8List>(
                                        future: file.readAsBytes(),
                                        builder: (context, snap) {
                                          if (snap.hasData && snap.data!.isNotEmpty) {
                                            return Image.memory(
                                              snap.data!,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, _, _) => const Center(
                                                child: Icon(Icons.insert_drive_file_rounded, size: 22, color: Color(0xFF0284C7)),
                                              ),
                                            );
                                          }
                                          return const Center(
                                            child: SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(strokeWidth: 2),
                                            ),
                                          );
                                        },
                                      )
                                    : Image.file(
                                        File(file.path),
                                        fit: BoxFit.cover,
                                        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                                          if (wasSynchronouslyLoaded || frame != null) return child;
                                          return const Center(
                                            child: SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Color(0xFF0284C7),
                                              ),
                                            ),
                                          );
                                        },
                                        errorBuilder: (_, _, _) => Center(
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              const Icon(Icons.insert_drive_file_rounded, size: 22, color: Color(0xFF0284C7)),
                                              Text(
                                                file.name,
                                                style: const TextStyle(fontSize: 8, color: Color(0xFF475569)),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                          ),
                        ),
                        Positioned(
                          top: -8,
                          right: -8,
                          child: _buildDeleteBadge(() => _removeFile(idx), lang),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ],
    );
      },
    );
  }
}
