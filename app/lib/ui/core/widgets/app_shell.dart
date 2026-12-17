import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../theme/loanowner_theme.dart';
import 'apk_download_qr.dart';
import 'tactile_components.dart';

const double kDesktopBreakpoint = 900.0;

/// Returns true when the app window is wide enough to render the persistent
/// desktop navigation rail shell (avoiding duplicate mobile brand bars).
bool isDesktopShell(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= kDesktopBreakpoint;

/// Compact mobile overflow menu exposing Light/Dark theme switching and Sign Out
/// (which otherwise only live inside the desktop navigation rail).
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
              Icon(
                isLight ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
                size: 18,
              ),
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
              Text(
                'Sign Out',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.location,
    required this.child,
  });

  final String location;
  final Widget child;

  int _selectedMainTab() {
    if (location.startsWith('/create')) return 1;
    if (location.startsWith('/owners')) return 2;
    if (location.startsWith('/quests') ||
        location.startsWith('/upgrades') ||
        location.startsWith('/insights')) {
      return 3;
    }
    return 0;
  }

  void _onSelectMainTab(BuildContext context, int index) {
    switch (index) {
      case 0:
        context.go('/');
      case 1:
        context.go('/create');
      case 2:
        context.go('/owners');
      case 3:
        context.go('/quests');
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= kDesktopBreakpoint;
        if (isDesktop) {
          return Scaffold(
            body: Row(
              children: [
                _WebNavigationRail(location: location),
                Expanded(child: child),
              ],
            ),
          );
        }

        final cs = Theme.of(context).colorScheme;
        final selectedIndex = _selectedMainTab();

        return Scaffold(
          body: SafeArea(child: child),
          bottomNavigationBar: Container(
            decoration: BoxDecoration(
              color: cs.surfaceContainerLowest,
              border: Border(top: BorderSide(color: cs.outlineVariant)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _MobileNavItem(
                      icon: Icons.map_outlined,
                      activeIcon: Icons.map,
                      label: 'Map',
                      selected: selectedIndex == 0,
                      onTap: () => _onSelectMainTab(context, 0),
                    ),
                    _MobileNavItem(
                      icon: Icons.add_home_work_outlined,
                      activeIcon: Icons.add_home_work,
                      label: 'Build',
                      selected: selectedIndex == 1,
                      onTap: () => _onSelectMainTab(context, 1),
                    ),
                    _MobileNavItem(
                      icon: Icons.group_outlined,
                      activeIcon: Icons.group,
                      label: 'Owners',
                      selected: selectedIndex == 2,
                      onTap: () => _onSelectMainTab(context, 2),
                    ),
                    _MobileNavItem(
                      icon: Icons.emoji_events_outlined,
                      activeIcon: Icons.emoji_events,
                      label: 'Quests',
                      selected: selectedIndex == 3,
                      onTap: () => _onSelectMainTab(context, 3),
                    ),
                    if (ApkDownloadConfig.shouldShowWebQr)
                      _MobileNavItem(
                        icon: Icons.qr_code_2,
                        activeIcon: Icons.qr_code_2,
                        label: 'APK',
                        selected: false,
                        onTap: () => showApkDownloadDialog(context),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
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
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? cs.surfaceContainerLow : Colors.transparent,
          borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? activeIcon : icon,
              size: 22,
              color: selected ? cs.primary : cs.onSurfaceVariant,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: selected ? cs.primary : cs.onSurfaceVariant,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WebNavigationRail extends StatelessWidget {
  const _WebNavigationRail({required this.location});

  final String location;

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final unread = controller.unreadNotificationsCount;

    return Container(
      width: 260,
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        border: Border(right: BorderSide(color: cs.outlineVariant)),
      ),
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              primary: false,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Brand Mark (Official Stitch Sign-In pixel-art logo)
                  InkWell(
                    onTap: () => context.go('/'),
                    borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                    child: Row(
                      children: [
                        const LoanOwnerLogo(size: 42, borderRadius: 11),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('LoanOwner', style: tt.headlineSmall),
                              Text(
                                'World Level ${controller.user.worldLevel}',
                                style: tt.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Primary Navigation (exact Stitch 4 links)
                  _RailLink(
                    icon: Icons.map_outlined,
                    activeIcon: Icons.map,
                    label: 'Land Map',
                    selected: location == '/' || location.startsWith('/lands/'),
                    onTap: () => context.go('/'),
                  ),
                  const SizedBox(height: 4),
                  _RailLink(
                    icon: Icons.add_home_work_outlined,
                    activeIcon: Icons.add_home_work,
                    label: 'Create Land',
                    selected: location == '/create',
                    onTap: () => context.go('/create'),
                  ),
                  const SizedBox(height: 4),
                  _RailLink(
                    icon: Icons.group_outlined,
                    activeIcon: Icons.group,
                    label: 'Land Owners',
                    selected: location == '/owners',
                    onTap: () => context.go('/owners'),
                  ),
                  const SizedBox(height: 4),
                  _RailLink(
                    icon: Icons.emoji_events_outlined,
                    activeIcon: Icons.emoji_events,
                    label: 'Payoff Quests',
                    selected: location == '/quests',
                    onTap: () => context.go('/quests'),
                  ),

                  const SizedBox(height: 20),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Text(
                      'WORLD TOOLS',
                      style: tt.labelSmall?.copyWith(
                        letterSpacing: 0.9,
                        color: cs.outline,
                      ),
                    ),
                  ),
                  _RailLink(
                    icon: Icons.payments_outlined,
                    activeIcon: Icons.payments,
                    label: 'Log Payment',
                    selected: location.startsWith('/pay'),
                    onTap: () => context.go('/pay'),
                  ),
                  const SizedBox(height: 4),
                  _RailLink(
                    icon: Icons.calendar_month_outlined,
                    activeIcon: Icons.calendar_month,
                    label: 'Payoff Calendar',
                    selected: location == '/calendar',
                    onTap: () => context.go('/calendar'),
                  ),
                  const SizedBox(height: 4),
                  _RailLink(
                    icon: Icons.auto_awesome_outlined,
                    activeIcon: Icons.auto_awesome,
                    label: 'World Upgrades',
                    selected: location == '/upgrades',
                    onTap: () => context.go('/upgrades'),
                  ),
                  const SizedBox(height: 4),
                  _RailLink(
                    icon: Icons.insights_outlined,
                    activeIcon: Icons.insights,
                    label: 'Monthly Insights',
                    selected: location == '/insights',
                    onTap: () => context.go('/insights'),
                  ),
                  const SizedBox(height: 4),
                  _RailLink(
                    icon: Icons.notifications_outlined,
                    activeIcon: Icons.notifications,
                    label: 'Notifications',
                    selected: location == '/notifications',
                    badgeCount: unread,
                    onTap: () => context.go('/notifications'),
                  ),
                ],
              ),
            ),
          ),

          // Active Owners Quick Card + Theme/Account Footer
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              children: [
                OrchardCard(
                  onTap: () => context.go('/owners'),
                  padding: const EdgeInsets.all(14),
                  borderRadius: LoanOwnerRadius.lg,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Active Owners', style: tt.titleSmall),
                          Text(
                            '${controller.caretakers.length}',
                            style: LoanOwnerTheme.monoSm(context, color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final ct in controller.caretakers.take(4))
                            OwnerAvatarBubble(
                              initials: ct.initials,
                              tone: ct.colorTone,
                              size: 30,
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Co-borrowers, borrowers & linked lenders',
                        style: tt.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (ApkDownloadConfig.shouldShowWebQr) ...[
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => showApkDownloadDialog(context),
                      icon: const Icon(Icons.qr_code_2, size: 18),
                      label: const Text('Get Android APK'),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Row(
                  children: [
                    IconButton(
                      tooltip: controller.themeMode == ThemeMode.light
                          ? 'Switch to Dark Orchard'
                          : 'Switch to Light Orchard',
                      onPressed: controller.toggleThemeMode,
                      icon: Icon(
                        controller.themeMode == ThemeMode.light
                            ? Icons.dark_mode_outlined
                            : Icons.light_mode_outlined,
                        size: 20,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () {
                        controller.signOut();
                        context.go('/sign-in');
                      },
                      icon: const Icon(Icons.logout, size: 16),
                      label: const Text('Sign Out'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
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
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: selected ? cs.primary : cs.onSurfaceVariant,
                      ),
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
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: cs.onPrimary,
                        ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
