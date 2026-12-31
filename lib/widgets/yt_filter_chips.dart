import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class YtFilterChips extends StatelessWidget {
  final List<String> categories;
  final String selectedCategory;
  final Function(String) onSelected;

  const YtFilterChips({
    super.key,
    required this.categories,
    required this.selectedCategory,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height:
          58 +
          (MediaQuery.textScalerOf(context).scale(12) - 12).clamp(0.0, 36.0) *
              1.5,
      decoration: const BoxDecoration(color: AppTheme.ytBackground),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: categories.length,
        itemBuilder: (context, index) {
          final cat = categories[index];
          final isSelected =
              cat.toLowerCase() == selectedCategory.toLowerCase();

          return Container(
            margin: const EdgeInsets.only(right: 8),
            child: Semantics(
              selected: isSelected,
              button: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => onSelected(cat),
                child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppTheme.ytRed
                        : AppTheme.ytChipBackground,
                    borderRadius: BorderRadius.circular(999),
                    border: isSelected
                        ? null
                        : Border.all(
                            color: AppTheme.ytBorder.withValues(alpha: 0.7),
                            width: 0.7,
                          ),
                  ),
                  child: Center(
                    child: Text(
                      cat,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isSelected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: isSelected
                            ? Colors.white
                            : AppTheme.ytTextSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
