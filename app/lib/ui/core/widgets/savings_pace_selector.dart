import 'package:flutter/material.dart';
import 'tactile_components.dart';

class SavingsPaceSelector extends StatelessWidget {
  const SavingsPaceSelector({super.key, required this.monthly, required this.onChanged});

  final bool monthly;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('How do you want to save?', style: theme.textTheme.labelLarge),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            OrchardFilterChip(
              label: 'Save anytime',
              icon: Icons.savings_outlined,
              selected: !monthly,
              onTap: () => onChanged(false),
            ),
            OrchardFilterChip(
              label: 'Monthly target',
              icon: Icons.calendar_month_outlined,
              selected: monthly,
              onTap: () => onChanged(true),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          monthly
              ? 'Set a monthly amount to aim for. You can still deposit any amount, anytime.'
              : 'Add money whenever you like. No monthly amount or deadline.',
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
