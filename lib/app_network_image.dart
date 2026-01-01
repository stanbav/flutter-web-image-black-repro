// A `CachedNetworkImage` wrapper written the way production apps commonly wrap
// it, so the harness exercises more than the bare provider. Two behaviours here
// are typical of such wrappers and are worth modelling:
//
//  1. **The cache key drops the whole query string.** Signed image URLs carry a
//     fresh signature per request, so keying on the full URL would miss the file
//     cache every time. Stripping the query fixes the *file* cache — but
//     `CachedNetworkImageProvider` equality is based on the URL, so a re-signed
//     URL still mints a brand new `ImageCache` identity, with a new codec and a
//     new `<img>` element, while the previous entry may still be on screen.
//
//  2. **Decode bounds are requested from a single axis.** Only the larger of
//     width/height becomes a `memCache*` hint.

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// A singleton cache manager with a query-stripped cache key and a seven-day
/// stale period.
class AppCacheManager extends CacheManager with ImageCacheManager {
  AppCacheManager._() : super(Config('repro', stalePeriod: const Duration(days: 7)));

  static final instance = AppCacheManager._();

  /// Signed-URL query parameters are stripped before keying.
  String fileCacheKey(String url) => url.split('?').first;
}

@immutable
class CacheDimensions {
  const CacheDimensions({this.width, this.height});

  final int? width;
  final int? height;
}

/// Turns a widget size into a decode hint on one axis only.
///
/// Hinting both axes would distort images whose aspect ratio differs from the
/// box, so only the longer side is constrained and the decoder derives the
/// other. This is why the hint here is single-axis.
CacheDimensions calculateCacheDimensions(BuildContext context, double? width, double? height) {
  if (width == null && height == null) {
    return const CacheDimensions();
  }
  final ratio = MediaQuery.devicePixelRatioOf(context);
  final widthWins = height == null || (width != null && width >= height);
  return widthWins
      ? CacheDimensions(width: (width! * ratio).round())
      : CacheDimensions(height: (height * ratio).round());
}

/// A shared network-image widget of the kind an app would wrap around
/// `CachedNetworkImage`.
class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage({
    super.key,
    required this.url,
    required this.placeholder,
    this.error,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.alignment = Alignment.center,
    // The default under investigation. `HtmlImage` is the package default on
    // web; the harness keeps it settable so both paths can be compared.
    this.imageRenderMethodForWeb = ImageRenderMethodForWeb.HtmlImage,
  });

  final String url;
  final Widget placeholder;
  final Widget? error;
  final BoxFit fit;
  final double? width;
  final double? height;
  final Alignment alignment;
  final ImageRenderMethodForWeb imageRenderMethodForWeb;

  @override
  Widget build(BuildContext context) {
    final cacheDimensions = calculateCacheDimensions(context, width, height);
    final cacheManager = AppCacheManager.instance;
    final cacheKey = cacheManager.fileCacheKey(url);

    return CachedNetworkImage(
      imageUrl: url,
      cacheKey: cacheKey,
      placeholder: (context, url) => placeholder,
      errorWidget: (context, url, exception) {
        _dropFailedEntry(url, cacheKey, cacheDimensions.width, cacheDimensions.height);
        return error ?? placeholder;
      },
      fit: fit,
      width: width,
      height: height,
      memCacheHeight: cacheDimensions.height,
      memCacheWidth: cacheDimensions.width,
      alignment: alignment,
      cacheManager: cacheManager,
      imageRenderMethodForWeb: imageRenderMethodForWeb,
    );
  }
}

/// Keys whose eviction is already in flight. A broken image can rebuild on
/// every frame, and without this each of those builds would queue its own
/// eviction for the same entry.
final _pendingEvictions = <String>{};

void _dropFailedEntry(String url, String key, int? width, int? height) {
  final marker = [key, width, height].join('|');
  if (_pendingEvictions.contains(marker)) {
    return;
  }
  _pendingEvictions.add(marker);

  scheduleMicrotask(() async {
    // The decoded entry is stored under its resize key, so evict through the
    // same wrapper the widget resolves through.
    final provider = CachedNetworkImageProvider(url, cacheKey: key);
    try {
      await ResizeImage.resizeIfNeeded(width, height, provider).evict();
    } finally {
      _pendingEvictions.remove(marker);
    }
  });
}
