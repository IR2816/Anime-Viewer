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
          64 +
          (MediaQuery.textScalerOf(context).scale(12) - 12).clamp(0.0, 36.0) *
              1.5,
      decoration: BoxDecoration(
        color: AppTheme.ytBackground,
        border: Border(
          bottom: BorderSide(
            color: AppTheme.ytBorder.withValues(alpha: 0.55),
            width: 0.6,
          ),
        ),
      ),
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
                borderRadius: BorderRadius.circular(12),
                onTap: () => onSelected(cat),
                child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppTheme.ytTextPrimary
                        : AppTheme.ytChipBackground,
                    borderRadius: BorderRadius.circular(12),
                    border: isSelected
                        ? null
                        : Border.all(color: AppTheme.ytBorder, width: 0.7),
                  ),
                  child: Center(
                    child: Text(
                      cat,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.w500,
                        color: isSelected
                            ? AppTheme.ytChipSelectedText
                            : AppTheme.ytTextPrimary,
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
