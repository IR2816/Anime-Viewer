import 'package:flutter/foundation.dart';

class ImageHelper {
  /// Returns the image URL safe for use on the current platform.
  ///
  /// On Flutter Web, otakudesu.blog and similar anime sites have both:
  ///   - CORS headers missing → browser blocks fetch
  ///   - Hotlink protection → proxy CDNs (wsrv.nl etc.) also get blocked
  ///
  /// Best approach: return URL as-is and let CachedNetworkImage's errorWidget
  /// show a graceful placeholder. No proxy is used because hotlink protection
  /// blocks all known free proxies anyway.
  static String getProxiedUrl(String originalUrl) {
    final clean = originalUrl.trim();
    if (clean.isEmpty) return '';

    final host = Uri.tryParse(clean)?.host.toLowerCase() ?? '';
    if (kIsWeb && _requiresCorsProxy(host)) {
      return 'https://images.weserv.nl/?url=${Uri.encodeComponent(clean)}';
    }
    return clean;
  }

  static bool _requiresCorsProxy(String host) =>
      host == 'otakudesu.blog' || host.endsWith('.otakudesu.blog');

  /// Checks whether a URL is likely a direct playable video stream.
  /// Used by VideoPlayerEmbed to decide between native player vs WebView.
  static bool isDirectStreamUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('.m3u8') ||
        lower.contains('.mp4') ||
        lower.contains('.webm') ||
        lower.contains('.mkv');
  }
}
