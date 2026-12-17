import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../domain/models/models.dart';
import '../../core/theme/loanowner_theme.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/tactile_components.dart';

class NotificationsView extends StatefulWidget {
  const NotificationsView({super.key});

  @override
  State<NotificationsView> createState() => _NotificationsViewState();
}

class _NotificationsViewState extends State<NotificationsView> {
  String _filter = 'all'; // all | due_soon | co_owners | milestones

  IconData _iconFor(String key) {
    switch (key) {
      case 'schedule':
        return Icons.schedule;
      case 'group':
        return Icons.group_outlined;
      case 'park':
        return Icons.park_outlined;
      case 'event_upcoming':
        return Icons.event_outlined;
      default:
        return Icons.notifications_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final unread = controller.unreadNotificationsCount;
    final prefs = controller.preferences;
    final filtered = controller.notifications.where((n) {
      if (_filter == 'all') return true;
      return n.category == _filter;
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = isDesktopShell(context);
        final useSidePanel = constraints.maxWidth >= 780;
        return Column(
          children: [
            _NotificationsHeader(
              isDesktop: isDesktop,
              unreadCount: unread,
              onMarkAllRead: controller.markAllNotificationsRead,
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
                    child: useSidePanel
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 13,
                                child: _buildFeedColumn(context, controller, filtered),
                              ),
                              const SizedBox(width: 20),
                              SizedBox(
                                width: 340,
                                child: Column(
                                  children: [
                                    _SystemAlertsCard(prefs: prefs, isDesktop: true),
                                    const SizedBox(height: 16),
                                    _AlertPreferencesCard(prefs: prefs, isDesktop: true),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : Column(
                            children: [
                              _buildFeedColumn(context, controller, filtered),
                              const SizedBox(height: 16),
                              _SystemAlertsCard(prefs: prefs, isDesktop: false),
                              const SizedBox(height: 14),
                              _AlertPreferencesCard(prefs: prefs, isDesktop: false),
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

  Widget _buildFeedColumn(
    BuildContext context,
    LoanOwnerController controller,
    List<AppNotification> items,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final entry in const [
                ('all', 'All'),
                ('due_soon', 'Due Soon'),
                ('co_owners', 'Co-Owners'),
                ('milestones', 'Milestones'),
              ]) ...[
                OrchardFilterChip(
                  label: entry.$2,
                  selected: _filter == entry.$1,
                  onTap: () => setState(() => _filter = entry.$1),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (items.isEmpty)
          const OrchardCard(
            child: Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 28, horizontal: 12),
                child: Text(
                  "You're all caught up! Payment reminders and stage milestones will appear here.",
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          )
        else
          for (final n in items) ...[
            _NotificationCard(
              notification: n,
              icon: _iconFor(n.iconKey),
              onTapAction: () async {
                try {
                  await controller.markNotificationRead(n.id);
                } catch (_) {}
                if (!context.mounted) return;
                if (n.actionRoute.isNotEmpty) {
                  context.go(n.actionRoute);
                }
              },
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _NotificationsHeader extends StatelessWidget {
  const _NotificationsHeader({
    required this.isDesktop,
    required this.unreadCount,
    required this.onMarkAllRead,
  });

  final bool isDesktop;
  final int unreadCount;
  final VoidCallback onMarkAllRead;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 28 : 16, vertical: 14),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      child: Row(
        children: [
          if (!isDesktop) ...[
            IconButton(
              onPressed: () => context.go('/'),
              icon: const Icon(Icons.arrow_back),
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isDesktop ? 'Notifications & Reminders' : 'Notifications',
                  style: isDesktop ? tt.headlineLarge : tt.headlineSmall,
                ),
                Text(
                  isDesktop
                      ? '$unreadCount unread updates across your lands and co-owners.'
                      : '$unreadCount unread updates',
                  style: tt.bodySmall,
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: unreadCount > 0 ? onMarkAllRead : null,
            child: const Text('Mark all read'),
          ),
          if (isDesktop) ...[
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => context.go('/'),
              icon: const Icon(Icons.arrow_back, size: 16),
              label: const Text('Back to Map'),
            ),
          ],
        ],
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.notification,
    required this.icon,
    required this.onTapAction,
  });

  final AppNotification notification;
  final IconData icon;
  final VoidCallback onTapAction;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final isUnread = !notification.isRead;

    return OrchardCard(
      onTap: onTapAction,
      backgroundColor: isUnread ? cs.surfaceContainerLow : cs.surfaceContainerLowest,
      borderColor: isUnread ? cs.primary.withValues(alpha: 0.45) : cs.outlineVariant,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (notification.actorInitials.isNotEmpty)
            OwnerAvatarBubble(initials: notification.actorInitials, tone: 'tertiary', size: 40)
          else
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: notification.category == 'milestones'
                    ? cs.secondaryContainer
                    : cs.surfaceContainer,
                borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
              ),
              child: Icon(
                icon,
                color: notification.category == 'milestones'
                    ? cs.onSecondaryContainer
                    : cs.primary,
                size: 20,
              ),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                        border: Border.all(color: cs.outlineVariant),
                      ),
                      child: Text(notification.badgeLabel, style: tt.labelSmall),
                    ),
                    Text(notification.timeLabel, style: tt.bodySmall),
                    if (isUnread)
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(notification.title, style: tt.titleMedium),
                const SizedBox(height: 4),
                Text(
                  notification.body,
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
                if (notification.amountLabel.isNotEmpty || notification.actionLabel.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (notification.amountLabel.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainer,
                            borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                          ),
                          child: Text(
                            notification.amountLabel,
                            style: LoanOwnerTheme.monoSm(context, color: cs.primary),
                          ),
                        ),
                      if (notification.actionLabel.isNotEmpty)
                        FilledButton.tonal(
                          onPressed: onTapAction,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                          child: Text(notification.actionLabel),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SystemAlertsCard extends StatelessWidget {
  const _SystemAlertsCard({required this.prefs, required this.isDesktop});

  final NotificationPreferences prefs;
  final bool isDesktop;

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final enabled = prefs.systemNotificationsEnabled;

    return OrchardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: enabled ? cs.secondaryContainer : cs.surfaceContainer,
                  borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                ),
                child: Icon(
                  Icons.notifications_active_outlined,
                  color: enabled ? cs.onSecondaryContainer : cs.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(isDesktop ? 'In-App Reminder Flag' : 'Reminder Preference', style: tt.titleMedium),
                    Text(
                      'Saves alert preference (OS/browser push coming soon)',
                      style: tt.bodySmall,
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: enabled ? cs.secondaryContainer : cs.surfaceContainer,
                  borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                ),
                child: Text(
                  enabled ? 'On' : 'Off',
                  style: tt.labelMedium?.copyWith(
                    color: enabled ? cs.onSecondaryContainer : cs.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () async {
              try {
                await controller.updatePreferences(
                  prefs.copyWith(systemNotificationsEnabled: !enabled),
                );
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      !enabled
                          ? 'Reminder preference enabled. In-app due alerts appear automatically within 3 days of due dates.'
                          : 'Reminder preference paused.',
                    ),
                  ),
                );
              } catch (_) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Unable to update reminder preference.')),
                );
              }
            },
            icon: const Icon(Icons.notifications, size: 18),
            label: Text(
              enabled ? 'Pause Reminder Preference' : 'Enable Reminder Preference',
            ),
          ),
        ],
      ),
    );
  }
}

class _AlertPreferencesCard extends StatelessWidget {
  const _AlertPreferencesCard({required this.prefs, required this.isDesktop});

  final NotificationPreferences prefs;
  final bool isDesktop;

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final tt = Theme.of(context).textTheme;

    return OrchardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Alert Preferences', style: tt.titleLarge),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              isDesktop ? 'Due-date reminders' : '3-day due-date reminders',
              style: tt.bodyMedium,
            ),
            subtitle: isDesktop ? const Text('3 days before due date') : null,
            value: prefs.notifyDue3Days,
            onChanged: (v) => controller.updatePreferences(prefs.copyWith(notifyDue3Days: v)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              isDesktop ? 'Co-owner payments' : 'Co-owner payment alerts',
              style: tt.bodyMedium,
            ),
            subtitle: isDesktop ? const Text('Instant ping when shares are paid') : null,
            value: prefs.notifyCoOwnerNudge,
            onChanged: (v) => controller.updatePreferences(prefs.copyWith(notifyCoOwnerNudge: v)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Weekly streak nudge', style: tt.bodyMedium),
            subtitle: isDesktop ? const Text('Every Sunday evening') : null,
            value: prefs.notifyWeeklyStreak,
            onChanged: (v) => controller.updatePreferences(prefs.copyWith(notifyWeeklyStreak: v)),
          ),
        ],
      ),
    );
  }
}
