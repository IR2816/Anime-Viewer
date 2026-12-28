import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import '../theme/app_theme.dart';

class _LoadingShimmer extends StatelessWidget {
  final Widget child;
  const _LoadingShimmer({required this.child});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Memuat konten',
    child: ExcludeSemantics(
      child: MediaQuery.disableAnimationsOf(context)
          ? child
          : Shimmer.fromColors(
              baseColor: AppTheme.ytSurface,
              highlightColor: AppTheme.ytSurfaceElevated,
              child: child,
            ),
    ),
  );
}

class ShimmerSkeleton extends StatelessWidget {
  final double width;
  final double height;
  final double borderRadius;

  const ShimmerSkeleton({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius = 8,
  });

  @override
  Widget build(BuildContext context) {
    return _LoadingShimmer(
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: AppTheme.ytSurface,
          borderRadius: BorderRadius.circular(borderRadius),
        ),
      ),
    );
  }
}

/// Skeleton that mirrors AnimeVideoCard layout to eliminate layout shift on load.
class YtVideoCardSkeleton extends StatelessWidget {
  const YtVideoCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height:
          192 +
          (MediaQuery.textScalerOf(context).scale(14) - 14).clamp(0.0, 28.0) *
              6,
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      decoration: BoxDecoration(
        color: AppTheme.glassSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.glassBorder, width: 0.8),
      ),
      child: _LoadingShimmer(
        child: Row(
          children: [
            // Portrait poster skeleton on left
            Container(
              width: MediaQuery.sizeOf(context).width < 360 ? 96 : 116,
              height: double.infinity,
              decoration: const BoxDecoration(
                color: AppTheme.ytSurfaceElevated,
                borderRadius: BorderRadius.horizontal(
                  left: Radius.circular(20),
                ),
              ),
            ),
            // Right info skeleton
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Provider chip skeleton
                    Container(
                      width: 72,
                      height: 18,
                      decoration: BoxDecoration(
                        color: AppTheme.ytSurfaceElevated,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Title lines
                    Container(
                      width: double.infinity,
                      height: 14,
                      decoration: BoxDecoration(
                        color: AppTheme.ytSurfaceElevated,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: 160,
                      height: 14,
                      decoration: BoxDecoration(
                        color: AppTheme.ytSurfaceElevated,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const Spacer(),
                    // Subtitle / metadata line
                    Container(
                      width: 110,
                      height: 10,
                      decoration: BoxDecoration(
                        color: AppTheme.ytSurfaceElevated,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Action button skeleton
                    Row(
                      children: [
                        Flexible(
                          child: Container(
                            width: 80,
                            height: 18,
                            decoration: BoxDecoration(
                              color: AppTheme.ytSurfaceElevated,
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                        const Spacer(),
                        Container(
                          width: 24,
                          height: 24,
                          decoration: const BoxDecoration(
                            color: AppTheme.ytSurfaceElevated,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton for FeaturedAnime hero card on Home Screen
class FeaturedAnimeSkeleton extends StatelessWidget {
  const FeaturedAnimeSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 16, 14, 6),
    child: _LoadingShimmer(
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppTheme.ytSurface,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 110,
              height: 24,
              color: AppTheme.ytSurfaceElevated,
            ),
            const SizedBox(height: 64),
            Container(
              width: double.infinity,
              height: 24,
              color: AppTheme.ytSurfaceElevated,
            ),
            const SizedBox(height: 8),
            FractionallySizedBox(
              widthFactor: 0.7,
              child: Container(height: 24, color: AppTheme.ytSurfaceElevated),
            ),
            const SizedBox(height: 16),
            Container(
              width: 120,
              height: 48,
              decoration: BoxDecoration(
                color: AppTheme.ytSurfaceElevated,
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class ShortsShelfSkeleton extends StatelessWidget {
  const ShortsShelfSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppTheme.ytSurface,
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 140,
                      height: 16,
                      decoration: BoxDecoration(
                        color: AppTheme.ytSurface,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: 90,
                      height: 10,
                      decoration: BoxDecoration(
                        color: AppTheme.ytSurface,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(
            height: 232,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: 4,
              itemBuilder: (context, index) {
                return Container(
                  width: 144,
                  margin: const EdgeInsets.only(right: 10),
                  child: ShimmerSkeleton(
                    width: 144,
                    height: 232,
                    borderRadius: 18,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
