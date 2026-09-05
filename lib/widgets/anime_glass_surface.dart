import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../services/storage_service.dart';

/// Reusable glass surface for AnimeTube chrome and prominent panels.
/// Keep blur disabled for long scrolling lists to avoid excessive GPU work.
class AnimeGlassSurface extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final Color color;
  final BoxBorder? border;
  final double blurSigma;
  final List<BoxShadow>? boxShadow;
  final EdgeInsetsGeometry? margin;
  final double? width;
  final double? height;

  const AnimeGlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.padding,
    this.color = AppTheme.glassSurface,
    this.border,
    this.blurSigma = 14,
    this.boxShadow,
    this.margin,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final highContrast = StorageService().getHighContrastEnabled();
    final effectiveBlur =
        highContrast || MediaQuery.disableAnimationsOf(context)
        ? 0.0
        : blurSigma;
    final content = DecoratedBox(
      decoration: BoxDecoration(
        color: highContrast
            ? AppTheme.ytSurfaceElevated.withValues(alpha: 1)
            : color,
        borderRadius: borderRadius,
        border: highContrast
            ? Border.all(color: AppTheme.ytTextSecondary)
            : border ?? Border.all(color: AppTheme.glassBorder, width: 0.8),
        boxShadow: boxShadow,
      ),
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );

    final clipped = ClipRRect(
      borderRadius: borderRadius,
      child: SizedBox(
        width: width,
        height: height,
        child: effectiveBlur <= 0
            ? content
            : BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: effectiveBlur,
                  sigmaY: effectiveBlur,
                ),
                child: content,
              ),
      ),
    );
    return margin == null ? clipped : Padding(padding: margin!, child: clipped);
  }
}
