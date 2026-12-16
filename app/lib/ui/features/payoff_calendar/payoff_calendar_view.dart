import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../domain/models/models.dart';
import '../../core/theme/loanowner_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/tactile_components.dart';

class PayoffCalendarView extends StatelessWidget {
  const PayoffCalendarView({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final events = controller.calendarEvents;
    final upcoming = controller.upcomingDueDates;
    final prefs = controller.preferences;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = isDesktopShell(context);
        final useSideColumn = constraints.maxWidth >= 780;
        return Column(
          children: [
            _CalendarHeader(
              isDesktop: isDesktop,
              dueCount: upcoming.length,
              dueTotal: controller.dueTotalInMonth,
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: isDesktop ? 28 : 16,
                  vertical: isDesktop ? 24 : 16,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1200),
                    child: useSideColumn
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 13,
                                child: _MonthlyCalendarCard(events: events, isDesktop: true),
                              ),
                              const SizedBox(width: 20),
                              Expanded(
                                flex: 8,
                                child: Column(
                                  children: [
                                    _UpcomingDueCard(upcoming: upcoming),
                                    const SizedBox(height: 16),
                                    _DueRemindersCard(prefs: prefs),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : Column(
                            children: [
                              _MonthlyCalendarCard(events: events, isDesktop: false),
                              const SizedBox(height: 16),
                              _UpcomingDueCard(upcoming: upcoming),
                              const SizedBox(height: 16),
                              _DueRemindersCard(prefs: prefs),
                              const SizedBox(height: 24),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CalendarHeader extends StatelessWidget {
  const _CalendarHeader({
    required this.isDesktop,
    required this.dueCount,
    required this.dueTotal,
  });

  final bool isDesktop;
  final int dueCount;
  final int dueTotal;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final now = DateTime.now();
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    final monthTitle = '${months[now.month - 1]} ${now.year}';

    return Container(
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 28 : 16, vertical: 14),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: () => context.go('/'),
            icon: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Payoff Calendar', style: isDesktop ? tt.headlineLarge : tt.headlineSmall),
                Text(
                  isDesktop
                      ? 'Track upcoming loan installments, co-owner reminders, and payoff milestones.'
                      : '$monthTitle · $dueCount due dates',
                  style: tt.bodySmall,
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: Text(
              '${formatPeso(dueTotal)} due',
              style: LoanOwnerTheme.monoSm(context, color: cs.primary),
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthlyCalendarCard extends StatelessWidget {
  const _MonthlyCalendarCard({required this.events, required this.isDesktop});

  final List<CalendarEvent> events;
  final bool isDesktop;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final now = DateTime.now();
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    const shortMonths = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final monthTitle = '${months[now.month - 1]} ${now.year}';
    final todayLabel = 'Today (${shortMonths[now.month - 1]} ${now.day})';

    final firstOfMonth = DateTime(now.year, now.month, 1);
    final leadingBlanks = firstOfMonth.weekday % 7; // Sunday = 0
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final prevMonthDays = DateTime(now.year, now.month, 0).day;

    final cells = <(int day, bool inMonth)>[
      for (var i = leadingBlanks - 1; i >= 0; i--) (prevMonthDays - i, false),
      for (var d = 1; d <= daysInMonth; d++) (d, true),
    ];
    var nextDay = 1;
    while (cells.length % 7 != 0) {
      cells.add((nextDay++, false));
    }

    final eventsByDay = <int, List<CalendarEvent>>{};
    for (final e in events) {
      eventsByDay.putIfAbsent(e.day, () => []).add(e);
    }

    final weekdays = isDesktop
        ? const ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
        : const ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa'];

    return OrchardCard(
      padding: EdgeInsets.all(isDesktop ? 20 : 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              Text(monthTitle, style: tt.titleLarge),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  _LegendDot(color: cs.primary, label: isDesktop ? todayLabel : 'Due date'),
                  if (isDesktop) ...[
                    _LegendDot(color: cs.error, label: 'Due Date'),
                    _LegendDot(color: cs.secondary, label: 'Paid'),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              for (final dayName in weekdays)
                Expanded(
                  child: Center(
                    child: Text(
                      dayName,
                      style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: cells.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              mainAxisExtent: isDesktop ? 76 : 46,
            ),
            itemBuilder: (context, index) {
              final (day, inMonth) = cells[index];
              final isToday = inMonth && day == now.day;
              final dayEvents = inMonth ? (eventsByDay[day] ?? const <CalendarEvent>[]) : const <CalendarEvent>[];
              final hasDue = dayEvents.any((e) => e.type == 'due');
              final hasPaid = dayEvents.any((e) => e.type == 'paid');

              return InkWell(
                onTap: dayEvents.isEmpty
                    ? null
                    : () => context.go('/lands/${dayEvents.first.landId}'),
                borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                child: Container(
                  padding: EdgeInsets.all(isDesktop ? 6 : 4),
                  decoration: BoxDecoration(
                    color: isToday
                        ? cs.primary.withValues(alpha: 0.14)
                        : hasDue
                            ? cs.errorContainer.withValues(alpha: 0.35)
                            : hasPaid
                                ? cs.secondaryContainer.withValues(alpha: 0.35)
                                : cs.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                    border: Border.all(
                      color: isToday
                          ? cs.primary
                          : hasDue
                              ? cs.error.withValues(alpha: 0.4)
                              : cs.outlineVariant.withValues(alpha: inMonth ? 0.8 : 0.3),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$day',
                        style: LoanOwnerTheme.monoSm(
                          context,
                          color: !inMonth
                              ? cs.outline.withValues(alpha: 0.5)
                              : isToday
                                  ? cs.primary
                                  : cs.onSurface,
                        ),
                      ),
                      if (isDesktop && isToday)
                        Text('Today', style: tt.labelSmall?.copyWith(color: cs.primary, fontSize: 10)),
                      if (isDesktop && dayEvents.isNotEmpty)
                        Expanded(
                          child: Align(
                            alignment: Alignment.bottomLeft,
                            child: Text(
                              dayEvents.first.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tt.labelSmall?.copyWith(
                                fontSize: 10,
                                color: hasDue ? cs.error : cs.secondary,
                              ),
                            ),
                          ),
                        )
                      else if (!isDesktop && (hasDue || hasPaid))
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Row(
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: hasDue ? cs.primary : cs.secondary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _UpcomingDueCard extends StatelessWidget {
  const _UpcomingDueCard({required this.upcoming});

  final List<UpcomingDueItem> upcoming;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return OrchardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Upcoming Due Dates', style: tt.titleLarge),
          const SizedBox(height: 12),
          if (upcoming.isEmpty)
            Text(
              'No upcoming due dates yet. Claim a land to start tracking due dates.',
              style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            )
          else
          for (final item in upcoming) ...[
            InkWell(
              onTap: () => context.go('/pay?landId=${item.landId}'),
              borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Container(
                      width: 50,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                        border: Border.all(color: cs.outlineVariant),
                      ),
                      child: Column(
                        children: [
                          Text(
                            item.dueDateLabel.split(' ').first.toUpperCase(),
                            style: tt.labelSmall?.copyWith(color: cs.primary),
                          ),
                          Text(
                            item.dueDateLabel.split(' ').last,
                            style: LoanOwnerTheme.monoMd(context),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.landName, style: tt.titleSmall),
                          Text(
                            item.sharedWithInitials.isNotEmpty
                                ? 'Stage ${item.stage} · Shared with ${item.sharedWithInitials.join(', ')}'
                                : 'Stage ${item.stage} · ${item.stageLabel}',
                            style: tt.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Text(
                      formatPeso(item.amountDue),
                      style: LoanOwnerTheme.monoMd(context, color: cs.primary),
                    ),
                  ],
                ),
              ),
            ),
            if (item != upcoming.last) const Divider(height: 16),
          ],
        ],
      ),
    );
  }
}

class _DueRemindersCard extends StatelessWidget {
  const _DueRemindersCard({required this.prefs});

  final NotificationPreferences prefs;

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final tt = Theme.of(context).textTheme;
    return OrchardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Due Reminders', style: tt.titleLarge),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Notify 3 days before due date', style: tt.bodyMedium),
            value: prefs.notifyDue3Days,
            onChanged: (v) => controller.updatePreferences(
              prefs.copyWith(notifyDue3Days: v ?? true),
            ),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Co-owner payment nudge', style: tt.bodyMedium),
            value: prefs.notifyCoOwnerNudge,
            onChanged: (v) => controller.updatePreferences(
              prefs.copyWith(notifyCoOwnerNudge: v ?? true),
            ),
          ),
        ],
      ),
    );
  }
}
