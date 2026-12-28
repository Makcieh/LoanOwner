import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme/loanowner_theme.dart';

/// A bill is due on a calendar day, regardless of the time of day.
class MapDueDate {
  const MapDueDate._(this.date, this.days);

  final DateTime date;
  final int days;

  static MapDueDate? fromIso(String? iso, {DateTime? now}) {
    if (iso == null || iso.length < 10) return null;
    final day = iso.substring(0, 10);
    final date = DateTime.tryParse('${day}T00:00:00Z');
    if (date == null || date.toIso8601String().substring(0, 10) != day) return null;
    final today = now ?? DateTime.now();
    // Compare UTC midnights of local dates so daylight saving cannot shift a label.
    final start = DateTime.utc(today.year, today.month, today.day);
    return MapDueDate._(date, date.difference(start).inDays);
  }

  String get formatted => DateFormat('MMM d, yyyy', 'en_US').format(date);

  String get label => switch (days) {
    < -1 => '${-days} days overdue',
    -1 => '1 day overdue',
    0 => 'Due today',
    1 => 'Due tomorrow',
    <= 7 => 'Due in $days days',
    _ => 'Next due',
  };

  Color accent(ColorScheme cs) => switch (days) {
    < 0 => cs.error,
    <= 3 => cs.primary,
    _ => cs.tertiary,
  };

  IconData get icon => switch (days) {
    < 0 => Icons.error_outline_rounded,
    <= 3 => Icons.alarm_rounded,
    _ => Icons.calendar_month_outlined,
  };
}

class MapDueBanner extends StatelessWidget {
  const MapDueBanner(this.due, {super.key});

  final MapDueDate due;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = due.accent(theme.colorScheme);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Color.alphaBlend(accent.withValues(alpha: .10), theme.colorScheme.surfaceContainerLowest),
        borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
        border: Border.all(color: accent.withValues(alpha: .32)),
      ),
      child: Row(
        children: [
          Icon(due.icon, size: 18, color: accent),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 2,
              children: [
                Text(due.label, style: theme.textTheme.labelLarge?.copyWith(color: accent)),
                Text(due.formatted, style: theme.textTheme.titleSmall?.copyWith(
                  color: accent, fontWeight: FontWeight.w800,
                )),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
