import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../theme/loanowner_theme.dart';
import 'apk_download_qr.dart';
import 'tactile_components.dart';

const double kDesktopBreakpoint = 900.0;

/// Returns true when the app window is wide enough to render the persistent
/// desktop navigation rail shell (avoiding duplicate mobile brand bars).
bool isDesktopShell(BuildContext context) => MediaQuery.sizeOf(context).width >= kDesktopBreakpoint;

/// Account and theme shortcuts on the mobile map.
class MobileAccountMenuButton extends StatelessWidget {
  const MobileAccountMenuButton({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final isLight = controller.themeMode == ThemeMode.light;
    return PopupMenuButton<String>(
      tooltip: 'Account & theme',
      icon: const Icon(Icons.more_vert),
      onSelected: (value) {
        if (value == 'theme') {
          controller.toggleThemeMode();
        } else if (value == 'sign_out') {
          controller.signOut();
          context.go('/sign-in');
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          value: 'theme',
          child: Row(
            children: [
              Icon(isLight ? Icons.dark_mode_outlined : Icons.light_mode_outlined, size: 18),
              const SizedBox(width: 10),
              Text(isLight ? 'Dark Orchard' : 'Light Orchard'),
            ],
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'sign_out',
          child: Row(
            children: [
              Icon(Icons.logout, size: 18, color: Theme.of(context).colorScheme.error),
              const SizedBox(width: 10),
              Text('Sign Out', style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ),
        ),
      ],
    );
  }
}

const _destinations = [
  (path: '/', label: 'Land Map', icon: Icons.map_outlined, active: Icons.map_rounded),
  (path: '/create', label: 'Create Land', icon: Icons.add_home_work_outlined, active: Icons.add_home_work),
  (path: '/pay', label: 'Log Payment', icon: Icons.payments_outlined, active: Icons.payments_rounded),
  (path: '/quests', label: 'Payoff Quests', icon: Icons.emoji_events_outlined, active: Icons.emoji_events),
  (
    path: '/calendar',
    label: 'Payoff Calendar',
    icon: Icons.calendar_month_outlined,
    active: Icons.calendar_month,
  ),
  (path: '/owners', label: 'Land Owners', icon: Icons.group_outlined, active: Icons.group),
  (path: '/insights', label: 'Monthly Insights', icon: Icons.insights_outlined, active: Icons.insights),
  (path: '/upgrades', label: 'World Upgrades', icon: Icons.auto_awesome_outlined, active: Icons.auto_awesome),
  (
    path: '/notifications',
    label: 'Notifications',
    icon: Icons.notifications_outlined,
    active: Icons.notifications,
  ),
];

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  String get _section => location.startsWith('/lands/') || location.startsWith('/planets/') ? '/' : location;

  Widget _link(BuildContext context, int index, {bool inSheet = false}) {
    final destination = _destinations[index];
    return _RailLink(
      icon: destination.icon,
      activeIcon: destination.active,
      label: destination.label,
      selected: destination.path == _section,
      badgeCount: destination.path == '/notifications'
          ? LoanOwnerScope.of(context).unreadNotificationsCount
          : 0,
      onTap: () {
        if (inSheet) Navigator.pop(context);
        if (location != destination.path) context.go(destination.path);
      },
    );
  }

  void _more(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLowest,
      builder: (sheet) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const SizedBox(width: 12),
                  Expanded(child: Text('World tools', style: Theme.of(sheet).textTheme.headlineSmall)),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(sheet),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              for (var i = 4; i < _destinations.length; i++) _link(context, i, inSheet: true),
              if (ApkDownloadConfig.shouldShowWebQr)
                _RailLink(
                  icon: Icons.qr_code_2,
                  activeIcon: Icons.qr_code_2,
                  label: 'Get Android APK',
                  selected: false,
                  onTap: () {
                    Navigator.pop(sheet);
                    showApkDownloadDialog(context);
                  },
                ),
              const Divider(),
              const _AccountActions(inSheet: true),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final controller = LoanOwnerScope.of(context);
    final user = controller.user;
    if (isDesktopShell(context)) {
      final short = MediaQuery.sizeOf(context).height < 720;
      return Scaffold(
        body: Row(
          children: [
            Container(
              width: 244,
              decoration: BoxDecoration(
                color: cs.surfaceContainerLow,
                border: Border(right: BorderSide(color: cs.outlineVariant)),
              ),
              child: SafeArea(
                child: Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        primary: false,
                        padding: const EdgeInsets.fromLTRB(14, 20, 14, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                              leading: const LoanOwnerLogo(size: 44, borderRadius: 12),
                              title: Text('LoanOwner', style: tt.headlineSmall),
                              subtitle: Text('World Level ${user.worldLevel}', style: tt.bodySmall),
                              onTap: () => context.go('/'),
                            ),
                            const SizedBox(height: 14),
                            FilledButton.icon(
                              onPressed: () => context.go('/pay'),
                              icon: const Icon(Icons.add_rounded, size: 20),
                              label: const Text('Log Payment'),
                            ),
                            const SizedBox(height: 18),
                            for (final i in [0, 1, 4, 5]) _link(context, i),
                            const Divider(height: 26, indent: 12, endIndent: 12),
                            for (final i in [3, 7, 6, 8]) _link(context, i),
                          ],
                        ),
                      ),
                    ),
                    if (ApkDownloadConfig.shouldShowWebQr)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                        child: SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => showApkDownloadDialog(context),
                            icon: const Icon(Icons.qr_code_2, size: 18),
                            label: const Text('Get Android APK'),
                          ),
                        ),
                      ),
                    if (!short)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: OrchardCard(
                          onTap: () => context.go('/quests'),
                          padding: const EdgeInsets.all(14),
                          borderRadius: LoanOwnerRadius.lg,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  OwnerAvatarBubble(initials: user.initials, tone: 'primary', size: 34),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          user.fullName,
                                          style: tt.titleSmall,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text('${user.xp} XP available', style: tt.bodySmall),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              OrchardProgressBar(
                                value: user.levelProgressFraction,
                                height: 6,
                                color: cs.secondary,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${user.xpToNextLevel} XP to level ${user.worldLevel + 1}',
                                style: tt.labelSmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      child: _AccountActions(),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(child: child),
          ],
        ),
      );
    }

    final showBar = MediaQuery.viewInsetsOf(context).bottom == 0;
    final moreSelected = _destinations.skip(4).any((d) => d.path == _section);
    final unread = controller.unreadNotificationsCount;
    return Scaffold(
      body: SafeArea(bottom: !showBar, child: child),
      bottomNavigationBar: !showBar
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                color: cs.surfaceContainerLowest,
                border: Border(top: BorderSide(color: cs.outlineVariant)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                  child: Row(
                    children: [
                      for (var i = 0; i < 4; i++)
                        _MobileNavItem(
                          icon: _destinations[i].icon,
                          activeIcon: _destinations[i].active,
                          label: const ['Map', 'Build', 'Pay', 'Quests'][i],
                          selected: _section == _destinations[i].path,
                          prominent: i == 2,
                          onTap: () {
                            if (_destinations[i].path != location) context.go(_destinations[i].path);
                          },
                        ),
                      _MobileNavItem(
                        icon: Icons.grid_view_outlined,
                        activeIcon: Icons.grid_view_rounded,
                        label: 'More',
                        selected: moreSelected,
                        badge: unread > 0,
                        onTap: () => _more(context),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _AccountActions extends StatelessWidget {
  const _AccountActions({this.inSheet = false});
  final bool inSheet;
  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final light = controller.themeMode == ThemeMode.light;
    return Row(
      children: [
        IconButton(
          tooltip: light ? 'Switch to Dark Orchard' : 'Switch to Light Orchard',
          onPressed: controller.toggleThemeMode,
          icon: Icon(light ? Icons.dark_mode_outlined : Icons.light_mode_outlined, size: 21),
        ),
        const Spacer(),
        TextButton.icon(
          onPressed: () {
            if (inSheet) Navigator.pop(context);
            controller.signOut();
            context.go('/sign-in');
          },
          icon: const Icon(Icons.logout, size: 17),
          label: const Text('Sign Out'),
        ),
      ],
    );
  }
}

class _MobileNavItem extends StatelessWidget {
  const _MobileNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.prominent = false,
    this.badge = false,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final bool prominent;
  final bool badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = selected || prominent ? cs.primary : cs.onSurfaceVariant;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
                  decoration: BoxDecoration(
                    color: prominent
                        ? cs.primary
                        : selected
                        ? cs.surfaceContainerHigh
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                  ),
                  child: Badge(
                    isLabelVisible: badge,
                    child: Icon(
                      selected ? activeIcon : icon,
                      size: 21,
                      color: prominent ? cs.onPrimary : color,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: color,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared page heading aligned to the same content width as the main views.
class OrchardPageHeader extends StatelessWidget {
  const OrchardPageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.action,
    this.backRoute = '/',
    this.backLabel = 'Back to Map',
    this.trailingText,
    this.positive = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Widget? action;
  final String backRoute;
  final String backLabel;
  final String? trailingText;
  final bool positive;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final desktop = isDesktopShell(context);
    final narrow = MediaQuery.sizeOf(context).width < 410;
    final inline = narrow && trailingText != null;
    final compact = MediaQuery.sizeOf(context).height - MediaQuery.viewInsetsOf(context).bottom < 460;
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerLowest,
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: desktop ? 28 : 10,
        vertical: compact
            ? 4
            : desktop
            ? 18
            : 10,
      ),
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1200),
        child: Row(
          children: [
            if (desktop && backRoute == '/')
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
                ),
                child: Icon(icon, color: cs.primary, size: 25),
              )
            else
              IconButton(
                tooltip: backLabel,
                onPressed: () => context.go(backRoute),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
            SizedBox(width: desktop ? 14 : 5),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: desktop ? tt.headlineLarge?.copyWith(fontSize: 28) : tt.headlineSmall,
                      maxLines: compact ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (!compact && subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      inline ? '$subtitle · $trailingText' : subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: (desktop ? tt.bodyMedium : tt.bodySmall)?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
            if (!inline && trailingText != null) ...[
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: desktop ? 220 : 135),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: positive ? cs.secondaryContainer : cs.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                  ),
                  child: Text(
                    trailingText!,
                    style: LoanOwnerTheme.monoSm(
                      context,
                      color: positive ? cs.onSecondaryContainer : cs.primary,
                    ),
                  ),
                ),
              ),
            ],
            if (action != null) ...[const SizedBox(width: 6), action!],
          ],
        ),
      ),
    );
  }
}

class _RailLink extends StatelessWidget {
  const _RailLink({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: selected ? cs.surfaceContainerLowest : Colors.transparent,
      borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
            border: selected ? Border.all(color: cs.outlineVariant) : null,
          ),
          child: Row(
            children: [
              Icon(
                selected ? activeIcon : icon,
                size: 20,
                color: selected ? cs.primary : cs.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(color: selected ? cs.primary : cs.onSurfaceVariant),
                ),
              ),
              if (badgeCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: cs.primary,
                    borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                  ),
                  child: Text(
                    '$badgeCount',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(color: cs.onPrimary),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
