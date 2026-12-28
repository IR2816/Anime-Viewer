import 'package:flutter/material.dart';
import 'package:flutter_sticky_header/flutter_sticky_header.dart';
import 'package:intl/intl.dart';
import '../theme/app_theme.dart';

/// Groups only the already-loaded records; children stay lazy and keyed.
class DatedDownloadList<T> extends StatelessWidget {
  final List<T> items;
  final DateTime Function(T) dateOf;
  final Widget Function(BuildContext, int) itemBuilder;
  const DatedDownloadList({
    super.key,
    required this.items,
    required this.dateOf,
    required this.itemBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final groups = <DateTime, List<int>>{};
    for (var i = 0; i < items.length; i++) {
      final date = dateOf(items[i]).toLocal();
      final day = DateTime(date.year, date.month, date.day);
      (groups[day] ??= []).add(i);
    }
    final days = groups.keys.toList()..sort((a, b) => b.compareTo(a));
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    return CustomScrollView(
      key: const PageStorageKey('download-dates'),
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        for (final day in days)
          SliverStickyHeader(
            header: Semantics(
              header: true,
              child: ColoredBox(
                color: AppTheme.ytBackground,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  child: Text(
                    day == today
                        ? 'Hari ini'
                        : day == yesterday
                        ? 'Kemarin'
                        : DateFormat('dd/MM/yyyy').format(day),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
            sliver: SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: itemBuilder(context, groups[day]![index]),
                  ),
                  childCount: groups[day]!.length,
                ),
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
}
