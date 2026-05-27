import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../utils/reminder_lead_schedule.dart';

class ExpiryProgressBar extends StatelessWidget {
  const ExpiryProgressBar({
    super.key,
    required this.daysToExpiry,
    required this.reminderLeadDays,
    this.maxDays = 30,
  });

  final int daysToExpiry;
  final int reminderLeadDays;
  final int maxDays;

  Color get _color {
    if (daysToExpiry < 0) {
      return AppColors.expiryExpired;
    }
    final lead = kAllowedReminderLeadDays.contains(reminderLeadDays)
        ? reminderLeadDays
        : 3;
    final yellowMax = reminderYellowUpperBound(lead);
    if (daysToExpiry <= 1) {
      return AppColors.expiryUrgent;
    }
    if (daysToExpiry <= yellowMax) {
      return AppColors.expirySoon;
    }
    return AppColors.expiryFresh;
  }

  double get _progress {
    if (daysToExpiry < 0) {
      return 0;
    }
    return (daysToExpiry / maxDays).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(
        value: _progress,
        minHeight: 4,
        backgroundColor: _color.withValues(alpha: 0.15),
        valueColor: AlwaysStoppedAnimation<Color>(_color),
      ),
    );
  }
}
