import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';

/// Portada con caché en disco, placeholder y fallback.
class CoverImage extends StatelessWidget {
  const CoverImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
    this.headers = const {},
  });

  final String? url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius borderRadius;

  /// Cabeceras extra requeridas por la fuente (Referer, cookies, etc.).
  final Map<String, String> headers;

  @override
  Widget build(BuildContext context) {
    final imageUrl = url ?? '';
    final httpHeaders = <String, String>{
      'User-Agent': AppConstants.userAgent,
      ...headers,
    };
    final localFile = _localFile(imageUrl);
    return ClipRRect(
      borderRadius: borderRadius,
      child: SizedBox(
        width: width,
        height: height,
        child: imageUrl.isEmpty
            ? const _CoverFallback()
            : localFile != null
            ? Image.file(
                localFile,
                width: width,
                height: height,
                fit: fit,
                errorBuilder: (_, _, _) => const _CoverFallback(),
              )
            : CachedNetworkImage(
                imageUrl: imageUrl,
                httpHeaders: httpHeaders,
                fit: fit,
                fadeInDuration: const Duration(milliseconds: 180),
                placeholder: (_, _) => const _CoverSkeleton(),
                errorWidget: (_, _, _) => const _CoverFallback(),
              ),
      ),
    );
  }

  File? _localFile(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'file') return null;
    return File.fromUri(uri);
  }
}

class _CoverSkeleton extends StatelessWidget {
  const _CoverSkeleton();

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.09),
            Colors.white.withValues(alpha: 0.03),
          ],
        ),
      ),
      child: Icon(
        Icons.auto_stories_outlined,
        color: Colors.white.withValues(alpha: 0.16),
        size: 26,
      ),
    );
  }
}

class _CoverFallback extends StatelessWidget {
  const _CoverFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.10),
            Colors.white.withValues(alpha: 0.025),
          ],
        ),
      ),
      child: Icon(
        Icons.auto_stories_outlined,
        color: Colors.white.withValues(alpha: 0.35),
        size: 30,
      ),
    );
  }
}
