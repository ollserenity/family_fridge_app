import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../constants/category_icons.dart';
import '../models/product.dart';
import '../theme/app_colors.dart';
import '../utils/reminder_lead_schedule.dart';
import 'expiry_progress_bar.dart';

class ProductCard extends StatelessWidget {
  const ProductCard({
    super.key,
    required this.product,
    required this.reminderLeadDays,
    required this.onRecipesTap,
    required this.warningText,
  });

  final Product product;
  final int reminderLeadDays;
  final VoidCallback onRecipesTap;
  final String? warningText;

  Color _expiryColor(int days, int lead) {
    if (days < 0) {
      return AppColors.expiryExpired;
    }
    final yellowMax = reminderYellowUpperBound(lead);
    if (days <= 1) {
      return AppColors.expiryUrgent;
    }
    if (days <= yellowMax) {
      return AppColors.expirySoon;
    }
    return AppColors.expiryFresh;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = product.daysToExpiry;
    final lead = kAllowedReminderLeadDays.contains(reminderLeadDays)
        ? reminderLeadDays
        : 3;
    final dateLabel = DateFormat('dd.MM.yyyy').format(product.expiryDate);
    final statusColor = _expiryColor(days, lead);
    final canShowRecipes = days >= 0;
    final hasNotes = product.notes != null && product.notes!.trim().isNotEmpty;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    CategoryIcons.iconFor(product.category),
                    size: 22,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              product.name,
                              style: theme.textTheme.titleMedium,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (hasNotes)
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Icon(
                                Icons.push_pin_outlined,
                                size: 16,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                      Text(
                        product.category,
                        style: theme.textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
                Text(
                  '×${product.quantity}',
                  style: theme.textTheme.labelLarge,
                ),
                if (canShowRecipes)
                  IconButton(
                    onPressed: onRecipesTap,
                    icon: const Icon(Icons.menu_book_outlined, size: 22),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Рецепты',
                  ),
              ],
            ),
            const SizedBox(height: 10),
            ExpiryProgressBar(
              daysToExpiry: days,
              reminderLeadDays: lead,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  dateLabel,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            if (warningText != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.expiryUrgent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  warningText!,
                  style: const TextStyle(
                    color: AppColors.expiryUrgent,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
