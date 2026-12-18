import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../core/services/supabase_service.dart';

/// Renders a newspaper clipping image from a signed/external URL, a Supabase
/// storage relative path (`app-assets` bucket), or a local file path.
class NewspaperClippingImage extends StatefulWidget {
  final String imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget placeholder;

  const NewspaperClippingImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    required this.placeholder,
  });

  @override
  State<NewspaperClippingImage> createState() => _NewspaperClippingImageState();
}

class _NewspaperClippingImageState extends State<NewspaperClippingImage> {
  Future<String>? _signedUrlFuture;

  @override
  void initState() {
    super.initState();
    _initFuture();
  }

  @override
  void didUpdateWidget(covariant NewspaperClippingImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _initFuture();
    }
  }

  static bool _needsSignedResolution(String url) {
    if (url.contains('/storage/v1/object/sign/') && url.contains('token=')) {
      return false;
    }
    if (url.contains('/storage/v1/object/public/')) {
      return true;
    }
    return !(url.startsWith('http://') ||
        url.startsWith('https://') ||
        url.startsWith('data:') ||
        url.startsWith('blob:'));
  }

  void _initFuture() {
    final clean = widget.imageUrl.trim();
    if (clean.isEmpty || !_needsSignedResolution(clean)) {
      _signedUrlFuture = null;
      return;
    }
    if (!kIsWeb && !clean.contains('/storage/')) {
      try {
        if (File(clean).existsSync()) {
          _signedUrlFuture = null;
          return;
        }
      } catch (_) {}
    }
    _signedUrlFuture = SupabaseService.instance.getSignedStorageUrl(
      clean,
      bucket: 'app-assets',
    );
  }

  Widget _loadingBox() => SizedBox(
        width: widget.width,
        height: widget.height,
        child: const Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          ),
        ),
      );

  Widget _buildNetworkImage(String url) {
    return Image.network(
      url,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) return child;
        return _loadingBox();
      },
      errorBuilder: (_, _, _) => widget.placeholder,
    );
  }

  @override
  Widget build(BuildContext context) {
    final clean = widget.imageUrl.trim();
    if (clean.isEmpty) return widget.placeholder;

    if (!kIsWeb &&
        !clean.startsWith('http://') &&
        !clean.startsWith('https://') &&
        !clean.startsWith('data:') &&
        !clean.startsWith('blob:')) {
      try {
        final file = File(clean);
        if (file.existsSync()) {
          return Image.file(
            file,
            width: widget.width,
            height: widget.height,
            fit: widget.fit,
            errorBuilder: (_, _, _) => widget.placeholder,
          );
        }
      } catch (_) {}
    }

    if (_signedUrlFuture != null) {
      return FutureBuilder<String>(
        future: _signedUrlFuture,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return _loadingBox();
          }
          final resolved = snap.data?.trim() ?? '';
          if (resolved.isEmpty ||
              (!resolved.startsWith('http://') &&
                  !resolved.startsWith('https://') &&
                  !resolved.startsWith('data:') &&
                  !resolved.startsWith('blob:'))) {
            return widget.placeholder;
          }
          return _buildNetworkImage(resolved);
        },
      );
    }

    return _buildNetworkImage(clean);
  }
}

