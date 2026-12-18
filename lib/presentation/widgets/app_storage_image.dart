import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../core/services/supabase_service.dart';

class _CachedSignedUrl {
  final String url;
  final DateTime expiresAt;
  const _CachedSignedUrl(this.url, this.expiresAt);
}

/// Renders an image from a Supabase Storage relative path (default `'app-assets'`),
/// a Supabase public/signed storage URL, an HTTP(S) URL, a data/blob URI, or
/// a local file path (mobile/desktop).
///
/// Matches Web's `SecureStorageService.getUrl('app-assets', pathOrUrl)` so
/// assets uploaded from Web, Desktop, or Mobile render seamlessly everywhere.
class AppStorageImage extends StatefulWidget {
  final String? pathOrUrl;
  final String bucket;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final bool isCircle;
  final Color? backgroundColor;
  final Widget? fallback;
  final Widget? loadingWidget;

  const AppStorageImage({
    super.key,
    required this.pathOrUrl,
    this.bucket = 'app-assets',
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.isCircle = false,
    this.backgroundColor,
    this.fallback,
    this.loadingWidget,
  });

  static final Map<String, _CachedSignedUrl> _signedUrlCache = {};

  static void invalidateCache([String? pathOrUrl]) {
    if (pathOrUrl == null || pathOrUrl.trim().isEmpty) {
      _signedUrlCache.clear();
      return;
    }
    final clean = pathOrUrl.trim();
    _signedUrlCache.removeWhere((k, _) => k.endsWith('::$clean'));
  }

  @override
  State<AppStorageImage> createState() => _AppStorageImageState();
}

class _AppStorageImageState extends State<AppStorageImage> {
  Future<String>? _resolvedUrlFuture;
  String? _resolvedKey;

  @override
  void initState() {
    super.initState();
    _prepareFuture();
  }

  @override
  void didUpdateWidget(covariant AppStorageImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pathOrUrl != widget.pathOrUrl ||
        oldWidget.bucket != widget.bucket) {
      _prepareFuture();
    }
  }

  String _cacheKey(String bucket, String path) => '$bucket::$path';

  void _prepareFuture() {
    final raw = widget.pathOrUrl?.trim() ?? '';
    if (raw.isEmpty) {
      _resolvedUrlFuture = null;
      _resolvedKey = null;
      return;
    }

    if (raw.startsWith('data:') ||
        raw.startsWith('blob:') ||
        _isLocalFilePath(raw)) {
      _resolvedUrlFuture = null;
      _resolvedKey = null;
      return;
    }

    // Legacy Mobile uploads previously stored getPublicUrl('.../storage/v1/object/public/app-assets/...')
    // on a private bucket. Extract and sign those just like relative paths.
    final normalizedPath = _extractSignablePathIfPublicSupabaseUrl(raw) ?? raw;
    final effectiveBucket = _inferBucketFromUrl(raw) ?? widget.bucket;

    if (normalizedPath.startsWith('http://') ||
        normalizedPath.startsWith('https://')) {
      _resolvedUrlFuture = Future<String>.value(normalizedPath);
      _resolvedKey = normalizedPath;
      return;
    }

    final key = _cacheKey(effectiveBucket, normalizedPath);
    final cached = AppStorageImage._signedUrlCache[key];
    if (cached != null && DateTime.now().isBefore(cached.expiresAt)) {
      _resolvedUrlFuture = Future<String>.value(cached.url);
      _resolvedKey = key;
      return;
    }

    _resolvedKey = key;
    _resolvedUrlFuture = SupabaseService.instance
        .getSignedStorageUrl(normalizedPath, bucket: effectiveBucket)
        .then((signed) {
          if (signed.isNotEmpty) {
            AppStorageImage._signedUrlCache[key] = _CachedSignedUrl(
              signed,
              DateTime.now().add(const Duration(minutes: 45)),
            );
          }
          return signed;
        });
  }

  static bool _isLocalFilePath(String path) {
    if (kIsWeb) return false;
    return path.startsWith('file://') ||
        path.startsWith('/') ||
        RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(path);
  }

  static String? _inferBucketFromUrl(String url) {
    final parsed = Uri.tryParse(url);
    if (parsed == null) return null;
    const marker = '/storage/v1/object/public/';
    final idx = parsed.path.indexOf(marker);
    if (idx == -1) return null;
    final remainder = parsed.path.substring(idx + marker.length);
    final parts = remainder.split('/').where((s) => s.isNotEmpty).toList();
    if (parts.length < 2) return null;
    return Uri.decodeComponent(parts.first);
  }

  static String? _extractSignablePathIfPublicSupabaseUrl(String url) {
    if (!url.startsWith('http://') && !url.startsWith('https://')) return null;
    final parsed = Uri.tryParse(url);
    if (parsed == null) return null;
    const marker = '/storage/v1/object/public/';
    final idx = parsed.path.indexOf(marker);
    if (idx == -1) return null;
    final remainder = parsed.path.substring(idx + marker.length);
    final parts = remainder.split('/').where((s) => s.isNotEmpty).toList();
    if (parts.length < 2) return null;
    return parts.sublist(1).map(Uri.decodeComponent).join('/');
  }

  Widget _wrapClip(Widget child) {
    Widget current = child;
    if (widget.backgroundColor != null ||
        widget.width != null ||
        widget.height != null) {
      current = Container(
        width: widget.width,
        height: widget.height,
        color: widget.backgroundColor,
        child: current,
      );
    }
    if (widget.isCircle) {
      return ClipOval(child: current);
    }
    if (widget.borderRadius != null) {
      return ClipRRect(borderRadius: widget.borderRadius!, child: current);
    }
    return current;
  }

  Widget _buildFallback() => _wrapClip(widget.fallback ?? const SizedBox.shrink());

  Widget _buildLoading() {
    return _wrapClip(
      widget.loadingWidget ??
          const Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final raw = widget.pathOrUrl?.trim() ?? '';
    if (raw.isEmpty) return _buildFallback();

    if (raw.startsWith('data:')) {
      try {
        final bytes = UriData.parse(raw).contentAsBytes();
        return _wrapClip(
          Image.memory(
            bytes,
            width: widget.width,
            height: widget.height,
            fit: widget.fit,
            errorBuilder: (_, _, _) => _buildFallback(),
          ),
        );
      } catch (_) {
        return _buildFallback();
      }
    }

    if (raw.startsWith('blob:')) {
      return _wrapClip(
        Image.network(
          raw,
          width: widget.width,
          height: widget.height,
          fit: widget.fit,
          errorBuilder: (_, _, _) => _buildFallback(),
        ),
      );
    }

    if (_isLocalFilePath(raw)) {
      final filePath =
          raw.startsWith('file://') ? (Uri.tryParse(raw)?.toFilePath() ?? raw) : raw;
      final file = File(filePath);
      if (file.existsSync()) {
        return _wrapClip(
          Image.file(
            file,
            width: widget.width,
            height: widget.height,
            fit: widget.fit,
            errorBuilder: (_, _, _) => _buildFallback(),
          ),
        );
      }
      return _buildFallback();
    }

    final future = _resolvedUrlFuture;
    if (future == null) return _buildFallback();

    return FutureBuilder<String>(
      key: ValueKey(_resolvedKey),
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _buildLoading();
        }
        final url = snapshot.data?.trim() ?? '';
        if (url.isEmpty ||
            (!url.startsWith('http://') && !url.startsWith('https://'))) {
          return _buildFallback();
        }
        return _wrapClip(
          Image.network(
            url,
            width: widget.width,
            height: widget.height,
            fit: widget.fit,
            loadingBuilder: (_, child, progress) {
              if (progress == null) return child;
              return _buildLoading();
            },
            errorBuilder: (_, _, _) => _buildFallback(),
          ),
        );
      },
    );
  }
}

