import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../data/services/cloudflare_api_client.dart';
import '../../../domain/models/models.dart';
import '../../core/theme/loanowner_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/add_product_dialog.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/bill_screenshot_import_dialog.dart';
import '../../core/widgets/floating_land_island.dart';
import '../../core/widgets/quick_payment_dialog.dart';
import '../../core/widgets/tactile_components.dart';
import 'map_due_date.dart';

class LandMapView extends StatefulWidget {
  const LandMapView({super.key});

  @override
  State<LandMapView> createState() => _LandMapViewState();
}

class _LandMapViewState extends State<LandMapView> {
  Timer? _midnight;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refreshDates);
    _scheduleMidnight();
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(tomorrow.difference(now), _refreshDates);
  }

  void _refreshDates() {
    if (!mounted) return;
    setState(() {});
    _scheduleMidnight();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _midnight?.cancel();
    super.dispose();
  }

  int _worldTabIndex = 0; // 0=All, 1=Planets, 2=PayLater, 3=Shared, 4=Savings
  String _structureFilter = 'all';
  String _previewStructure = 'farm';

  List<LandPlot> _landsForTab(List<LandPlot> all) {
    return all.where((land) {
      if (_worldTabIndex == 1 && !land.isOnPlanet) return false;
      if (_worldTabIndex == 2 && !land.isPayLater) return false;
      if (_worldTabIndex == 3 && land.owners.length <= 1 && land.category != 'shared') {
        return false;
      }
      if (_worldTabIndex == 4 && !land.isSavings) return false;
      return true;
    }).toList();
  }

  List<LandPlot> _filterLands(List<LandPlot> tabLands) {
    return tabLands.where((land) {
      if (_structureFilter != 'all' && land.structureType != _structureFilter) {
        return false;
      }
      return true;
    }).toList();
  }

  Future<void> _showAssignOwnerSheet(BuildContext context, LandPlot land) async {
    final controller = LoanOwnerScope.of(context);
    final unassigned = controller.caretakers
        .where((c) => !land.owners.any((o) => o.caretakerId == c.id))
        .toList();

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        final tt = Theme.of(ctx).textTheme;
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Add owner to ${land.name}', style: tt.headlineSmall),
              const SizedBox(height: 6),
              Text('Split payments and earn Co-Owner Sync quest XP together.', style: tt.bodySmall),
              const SizedBox(height: 16),
              if (unassigned.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      const Expanded(child: Text('All caretakers are already on this land.')),
                      FilledButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          context.go('/owners');
                        },
                        child: const Text('Invite New'),
                      ),
                    ],
                  ),
                )
              else
                for (final ct in unassigned)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: OwnerAvatarBubble(initials: ct.initials, tone: ct.colorTone),
                    title: Text(ct.name, style: tt.titleSmall),
                    subtitle: Text(ct.roleTitle, style: tt.bodySmall),
                    trailing: FilledButton.tonal(
                      onPressed: () async {
                        final share = roundPesos(land.totalAmount / (land.owners.length + 1));
                        try {
                          await controller.assignOwnerToLand(land.id, ct, share);
                          if (ctx.mounted) Navigator.pop(ctx);
                        } catch (e) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(e is ApiException ? e.message : 'Unable to assign owner.'),
                            ),
                          );
                        }
                      },
                      child: const Text('+ Add'),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final tabLands = _landsForTab(controller.lands);
    final lands = _filterLands(tabLands);
    final showPlanetsGrouped = (_worldTabIndex == 0 || _worldTabIndex == 1) && _structureFilter == 'all';
    final visiblePlanets = showPlanetsGrouped ? controller.planets : const <PlanetSummary>[];
    final payLaterHubs = lands.where((l) => l.isPayLater).toList();
    final regularLands = lands.where((l) => !l.isPayLater && !(showPlanetsGrouped && l.isOnPlanet)).toList();
    final summary = controller.summary;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = isDesktopShell(context);
        final useTwoColumnGrid = constraints.maxWidth >= 720;
        final useThreeMetrics = constraints.maxWidth >= 680;
        return Column(
          children: [
            _LandMapTopBar(isDesktop: isDesktop),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: isDesktop ? 28 : 16, vertical: isDesktop ? 24 : 14),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1200),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (controller.lands.isNotEmpty) ...[
                          if (useThreeMetrics)
                            _WebMetricsRow(summary: summary)
                          else
                            _MobileHeroSummaryCard(summary: summary),
                          const SizedBox(height: 18),
                          Wrap(
                            spacing: 12,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text('Your lands', style: Theme.of(context).textTheme.headlineSmall),
                              DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: _structureFilter,
                                  isDense: true,
                                  icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                    color: Theme.of(context).colorScheme.primary,
                                  ),
                                  borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                                  items: [
                                    for (final entry in const [
                                      ('all', 'All structures'),
                                      ('spaylater', 'Bazaar'),
                                      ('farm', 'Farm'),
                                      ('hotel', 'Hotel'),
                                      ('house', 'House'),
                                      ('orchard', 'Orchard'),
                                    ])
                                      DropdownMenuItem(value: entry.$1, child: Text(entry.$2)),
                                  ],
                                  onChanged: (value) => setState(() => _structureFilter = value ?? 'all'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: OrchardSegmentedTabs(
                              labels: const ['All', 'Planets', 'PayLater', 'Shared', 'Savings'],
                              selectedIndex: _worldTabIndex,
                              onSelected: (i) => setState(() {
                                _worldTabIndex = i;
                                _structureFilter = 'all';
                              }),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        // Floating Land Plots Feed / Grid
                        if (lands.isEmpty)
                          OrchardCard(
                            backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
                                child: Column(
                                  children: [
                                    const FloatingLandIsland(
                                      structureType: 'farm',
                                      stage: 1,
                                      height: 150,
                                      showCaretakers: false,
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      controller.lands.isEmpty
                                          ? 'Your world is ready — claim your first land!'
                                          : 'No lands match this filter yet.',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context).textTheme.headlineSmall,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      controller.lands.isEmpty
                                          ? 'Start with a loan or savings goal. Your land grows with every payment.'
                                          : 'Try another filter or plant a new land plot.',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    if (controller.lands.isNotEmpty)
                                      OutlinedButton.icon(
                                        onPressed: () => setState(() {
                                          _worldTabIndex = 0;
                                          _structureFilter = 'all';
                                        }),
                                        icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                                        label: const Text('Clear filters'),
                                      )
                                    else
                                      FilledButton.icon(
                                        onPressed: () => context.go('/create'),
                                        icon: const Icon(Icons.add_location_alt, size: 18),
                                        label: const Text('Claim New Land'),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          )
                        else ...[
                          // Loan Planets (SLoan Planet & GLoan Planet — each holding multiple loan lands!)
                          if (visiblePlanets.isNotEmpty) ...[
                            if (visiblePlanets.length == 2 && useTwoColumnGrid)
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: _PlanetBannerCard(planet: visiblePlanets[0], compact: true),
                                  ),
                                  const SizedBox(width: 20),
                                  Expanded(
                                    child: _PlanetBannerCard(planet: visiblePlanets[1], compact: true),
                                  ),
                                ],
                              )
                            else
                              for (final planet in visiblePlanets) ...[
                                _PlanetBannerCard(planet: planet, compact: !useTwoColumnGrid),
                                if (planet != visiblePlanets.last) const SizedBox(height: 16),
                              ],
                            if (payLaterHubs.isNotEmpty || regularLands.isNotEmpty)
                              const SizedBox(height: 20),
                          ],

                          // Each PayLater provider has a separate marketplace.
                          for (final hub in payLaterHubs) ...[
                            _PayLaterHubBannerCard(
                              land: hub,
                              isWide: constraints.maxWidth >= 780,
                              onAddOwner: () => _showAssignOwnerSheet(context, hub),
                            ),
                            if (regularLands.isNotEmpty || hub != payLaterHubs.last)
                              const SizedBox(height: 20),
                          ],
                          if (regularLands.isNotEmpty)
                            LayoutBuilder(
                              builder: (context, box) {
                                final width = useTwoColumnGrid ? (box.maxWidth - 18) / 2 : box.maxWidth;
                                return Wrap(
                                  spacing: 18,
                                  runSpacing: 16,
                                  children: [
                                    for (final land in regularLands)
                                      SizedBox(
                                        width: width,
                                        child: _LandPlotCard(
                                          land: land,
                                          isDesktop: useTwoColumnGrid,
                                          onAddOwner: () => _showAssignOwnerSheet(context, land),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                        ],

                        const SizedBox(height: 28),

                        // Possible Lands to Develop previewer (from Stitch Web & Create Land)
                        _PossibleLandsShowcase(
                          selectedStructure: _previewStructure,
                          isDesktop: isDesktop,
                          onSelectStructure: (s) => setState(() => _previewStructure = s),
                        ),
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

class _LandMapTopBar extends StatelessWidget {
  const _LandMapTopBar({required this.isDesktop});

  final bool isDesktop;

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final unread = controller.unreadNotificationsCount;

    if (isDesktop) {
      return OrchardPageHeader(
        title: 'Land Map Overview',
        subtitle:
            'Level ${controller.user.worldLevel} · ${controller.lands.length} ${controller.lands.length == 1 ? 'land' : 'lands'} · ${controller.user.streakDays} day streak',
        icon: Icons.map_outlined,
        action: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Notifications',
              onPressed: () => context.go('/notifications'),
              icon: Badge.count(
                count: unread,
                isLabelVisible: unread > 0,
                child: const Icon(Icons.notifications_outlined),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: () => context.go('/create'),
              icon: const Icon(Icons.add_location_alt, size: 18),
              label: const Text('Claim New Land'),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      child: Row(
        children: [
          const LoanOwnerLogo(size: 38, borderRadius: 10),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('LoanOwner', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                Text('Level ${controller.user.worldLevel} · ${controller.user.xp} XP', style: tt.bodySmall),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => context.go('/notifications'),
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'Claim New Land',
            onPressed: () => context.go('/create'),
            icon: const Icon(Icons.add_rounded),
          ),
          const MobileAccountMenuButton(),
        ],
      ),
    );
  }
}

class _MobileHeroSummaryCard extends StatelessWidget {
  const _MobileHeroSummaryCard({required this.summary});
  final PortfolioSummary summary;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final due = summary.nextMilestoneDue;
    final date = MapDueDate.fromIso(due?.dueDate);
    final accent = date?.accent(cs) ?? cs.primary;
    return OrchardCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => context.go('/insights'),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('Active loan balance', style: tt.titleSmall)),
                      Icon(Icons.insights_rounded, color: cs.primary, size: 20),
                      Icon(Icons.chevron_right_rounded, color: cs.primary, size: 20),
                    ],
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(formatPeso(summary.activeLoanBalance), style: tt.displayLarge),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      Text(
                        '${summary.overallPayoffPercent}% paid off',
                        style: tt.labelLarge?.copyWith(color: cs.primary),
                      ),
                      Text(
                        '${formatPeso(summary.savingsTotal)} saved',
                        style: tt.labelLarge?.copyWith(color: cs.secondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  OrchardProgressBar(value: summary.overallPayoffPercent / 100, height: 8),
                ],
              ),
            ),
          ),
          Material(
            color: date == null ? cs.surfaceContainerLow : accent.withValues(alpha: .10),
            child: ListTile(
              onTap: () => context.go('/calendar'),
              leading: Icon(date?.icon ?? Icons.calendar_month_outlined, color: accent),
              title: Text(
                date == null
                    ? (due == null ? 'No upcoming payments' : 'Check due date')
                    : '${date.label} · ${date.formatted}',
                style: tt.titleMedium?.copyWith(color: accent, fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                due == null ? 'View calendar' : '${due.landName} · ${formatPeso(due.amountDue)}',
                style: tt.bodySmall,
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
            ),
          ),
        ],
      ),
    );
  }
}

class _WebMetricsRow extends StatelessWidget {
  const _WebMetricsRow({required this.summary});

  final PortfolioSummary summary;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final nextDue = summary.nextMilestoneDue;
    final date = MapDueDate.fromIso(nextDue?.dueDate);

    return Row(
      children: [
        Expanded(
          child: MetricSummaryCard(
            icon: Icons.account_balance_wallet_outlined,
            label: 'Active Loan Balance',
            value: formatPeso(summary.activeLoanBalance),
            subtitle: '${summary.activeLoanCount} active · ${summary.overallPayoffPercent}% paid off',
            onTap: () => context.go('/insights'),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: MetricSummaryCard(
            icon: Icons.savings_outlined,
            label: 'Savings Orchard',
            value: formatPeso(summary.savingsTotal),
            valueColor: cs.secondary,
            subtitle: summary.savingsGoal > 0
                ? '${summary.savingsPercent}% of ${formatPeso(summary.savingsGoal)} goal'
                : 'No savings goal yet',
            onTap: () => context.go('/insights'),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: MetricSummaryCard(
            icon: date?.icon ?? Icons.calendar_month_outlined,
            label: date?.label ?? 'Next due',
            value: date?.formatted ?? (nextDue == null ? 'All Paid' : 'Check date'),
            valueColor: date?.accent(cs) ?? (nextDue == null ? cs.secondary : cs.onSurface),
            highlighted: date != null,
            subtitle: nextDue == null
                ? 'No pending installments'
                : '${nextDue.landName} · ${formatPeso(nextDue.amountDue)} due',
            onTap: () => context.go('/calendar'),
          ),
        ),
      ],
    );
  }
}

class _PlanetBannerCard extends StatelessWidget {
  const _PlanetBannerCard({required this.planet, required this.compact});

  final PlanetSummary planet;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final isGLoan = planet.planetType == 'gloan';
    final accent = isGLoan ? const Color(0xFF1A73E8) : cs.primary;

    final infoColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.public, size: 13, color: accent),
                  const SizedBox(width: 4),
                  Text(
                    'Planet · ${planet.lands.length} ${planet.lands.length == 1 ? 'Loan' : 'Loans'}',
                    style: tt.labelSmall?.copyWith(color: accent, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            StageBadge(stage: planet.stage, label: planet.stageLabel, compact: true),
            if (planet.overdueBillsCount > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: cs.error,
                  borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                ),
                child: Text(
                  '${planet.overdueBillsCount} Overdue',
                  style: tt.labelSmall?.copyWith(color: cs.onError, fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(planet.name, style: compact ? tt.headlineSmall : tt.headlineMedium),
        const SizedBox(height: 2),
        Text(
          '${planet.activeLoansCount} active'
          '${planet.paidOffLoansCount > 0 ? ' · ${planet.paidOffLoansCount} paid off' : ''}',
          style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        if (MapDueDate.fromIso(planet.nextDueDate) case final date?) ...[
          const SizedBox(height: 10),
          MapDueBanner(date),
        ],
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cs.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 2,
                children: [
                  Text('Planet balance', style: tt.bodySmall),
                  Text(
                    '${formatPeso(planet.remainingAmount, alwaysShowCentavos: true)} left',
                    style: LoanOwnerTheme.monoSm(context, color: accent),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '${formatPeso(planet.paidAmount)} / ${formatPeso(planet.totalAmount)} (${planet.progressPercent}%)',
                style: LoanOwnerTheme.monoSm(context),
              ),
              const SizedBox(height: 8),
              OrchardProgressBar(
                value: planet.progressPercent / 100,
                color: planet.isDone ? cs.secondary : accent,
                height: 10,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(
              onPressed: () => context.go('/planets/${planet.planetType}'),
              icon: const Icon(Icons.explore_outlined, size: 16),
              label: const Text('Open Planet'),
            ),
            OutlinedButton.icon(
              onPressed: () =>
                  showBillScreenshotImportDialog(context, initialProvider: planet.planetType, initialTab: 0),
              icon: const Icon(Icons.document_scanner_outlined, size: 16),
              label: const Text('Scan Loan'),
            ),
          ],
        ),
      ],
    );

    return OrchardCard(
      onTap: () => context.go('/planets/${planet.planetType}'),
      backgroundColor: accent.withValues(alpha: 0.06),
      borderColor: accent.withValues(alpha: 0.35),
      padding: EdgeInsets.all(compact ? 16 : 22),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Image.asset(
                    planet.assetPath,
                    height: 175,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => Icon(Icons.public, size: 84, color: accent),
                  ),
                ),
                const SizedBox(height: 10),
                infoColumn,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 9,
                  child: Center(
                    child: Image.asset(
                      planet.assetPath,
                      height: 230,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => Icon(Icons.public, size: 96, color: accent),
                    ),
                  ),
                ),
                const SizedBox(width: 22),
                Expanded(flex: 12, child: infoColumn),
              ],
            ),
    );
  }
}

class _PayLaterHubBannerCard extends StatelessWidget {
  const _PayLaterHubBannerCard({required this.land, required this.isWide, required this.onAddOwner});

  final LandPlot land;
  final bool isWide;
  final VoidCallback onAddOwner;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    final Color bgTint;
    final Color borderColor;
    switch (land.stage) {
      case 1:
        bgTint = cs.errorContainer.withValues(alpha: 0.22);
        borderColor = cs.primary.withValues(alpha: 0.45);
      case 2:
        bgTint = cs.surfaceContainerLow;
        borderColor = cs.primary.withValues(alpha: 0.45);
      case 3:
        bgTint = cs.tertiaryContainer.withValues(alpha: 0.09);
        borderColor = cs.primary.withValues(alpha: 0.5);
      default:
        bgTint = cs.secondaryContainer.withValues(alpha: 0.26);
        borderColor = cs.secondary.withValues(alpha: 0.5);
    }

    final stmtDate = land.computedStatementDate;
    final ordersCount = land.products.length;
    final headerChips = Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        PlanTypeBadge(planType: 'spaylater', isZeroInterest: land.isZeroInterest),
        StageBadge(stage: land.stage, label: land.stageLabel),
        if (land.overdueBillsCount > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: cs.error,
              borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
            ),
            child: Text(
              '${land.overdueBillsCount} Overdue · ${formatPeso(land.overdueAmount)}',
              style: tt.labelSmall?.copyWith(color: cs.onError, fontWeight: FontWeight.w700),
            ),
          ),
      ],
    );

    final statsPanel = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(land.payLaterLabel, style: tt.labelLarge?.copyWith(color: cs.primary)),
                  Text(land.name, style: isWide ? tt.headlineMedium : tt.headlineSmall),
                  const SizedBox(height: 2),
                  Text(
                    '$ordersCount ${ordersCount == 1 ? 'order' : 'orders'} · ${land.owners.length} ${land.owners.length == 1 ? 'person' : 'people'}',
                    style: tt.bodySmall,
                  ),
                ],
              ),
            ),
            OwnerAvatarStack(owners: land.owners, onAddPressed: onAddOwner, size: 32),
          ],
        ),
        const SizedBox(height: 10),
        headerChips,
        if (MapDueDate.fromIso(land.isDone ? null : land.dueDate) case final date?) ...[
          const SizedBox(height: 10),
          MapDueBanner(date),
        ],
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 2,
                  children: [
                    Text('Combined balance', style: tt.bodySmall),
                    Text(
                      '${formatPeso(land.remainingAmount)} left',
                      style: LoanOwnerTheme.monoSm(context, color: cs.primary),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${formatPeso(land.paidAmount)} / ${formatPeso(land.totalAmount)} (${land.progressPercent}%)',
                style: LoanOwnerTheme.monoMd(context),
              ),
              const SizedBox(height: 8),
              OrchardProgressBar(
                value: land.progressPercent / 100,
                color: land.isDone ? cs.secondary : cs.primary,
                height: 11,
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      land.isDone
                          ? 'Paid in full'
                          : land.monthlyDue > 0
                              ? '${formatPeso(land.monthlyDue)}/mo · up to ${termLabel(land.termMonths, isSpayLater: land.isSpayLater)}'
                              : '${formatPeso(land.nextInstallmentDue)} due',
                      style: LoanOwnerTheme.monoSm(context, color: cs.primary),
                    ),
                    if (stmtDate != null && !land.isDone)
                      Text(
                        'Bill ready ${formatMonthDay(stmtDate)}',
                        style: tt.labelSmall?.copyWith(color: cs.tertiary),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (land.owners.length > 1) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final o in land.owners)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: Text(
                    '${o.isSelf ? 'You' : o.name}: ${formatPeso(o.shareAmount)}',
                    style: tt.labelSmall,
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => showAddProductDialog(context, land),
              icon: const Icon(Icons.add_shopping_cart, size: 17),
              label: const Text('Add Order'),
            ),
            if (land.supportsBillScan) OutlinedButton.icon(
              onPressed: () => showBillScreenshotImportDialog(
                context,
                targetLand: land,
                initialProvider: land.billScanProvider,
                initialTab: 0,
              ),
              icon: const Icon(Icons.document_scanner_outlined, size: 17),
              label: const Text('Scan Bill'),
            ),
            if (land.isDone)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: cs.secondaryContainer,
                  borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle, size: 16, color: cs.onSecondaryContainer),
                    const SizedBox(width: 6),
                    Text('All Paid', style: tt.labelMedium?.copyWith(color: cs.onSecondaryContainer)),
                  ],
                ),
              )
            else
              FilledButton.icon(
                onPressed: () => showQuickPaymentDialog(context, land),
                icon: const Icon(Icons.payments_outlined, size: 17),
                label: Text(isWide ? 'Add Payment' : 'Pay'),
              ),
          ],
        ),
      ],
    );

    return OrchardCard(
      onTap: () => context.go('/lands/${land.id}'),
      backgroundColor: bgTint,
      borderColor: borderColor,
      padding: EdgeInsets.all(isWide ? 24 : 16),
      child: isWide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 12,
                  child: Column(
                    children: [
                      FloatingLandIsland(
                        structureType: 'spaylater',
                        stage: land.stage,
                        owners: land.owners,
                        height: 300,
                        maxCaretakers: 6,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(flex: 10, child: statsPanel),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FloatingLandIsland(
                  structureType: 'spaylater',
                  stage: land.stage,
                  owners: land.owners,
                  height: 236,
                  maxCaretakers: 6,
                ),
                const SizedBox(height: 12),
                statsPanel,
              ],
            ),
    );
  }
}

class _LandPlotCard extends StatelessWidget {
  const _LandPlotCard({required this.land, required this.isDesktop, required this.onAddOwner});

  final LandPlot land;
  final bool isDesktop;
  final VoidCallback onAddOwner;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    final accent = land.isDone || land.isSavings ? cs.secondary : cs.primary;
    return OrchardCard(
      onTap: () => context.go('/lands/${land.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(land.name, style: tt.titleLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 8),
              OwnerAvatarStack(owners: land.owners, onAddPressed: onAddOwner, size: 30),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              StageBadge(stage: land.stage, label: land.stageLabel, compact: true),
              PlanTypeBadge(planType: land.planType, isZeroInterest: land.isZeroInterest, compact: true),
            ],
          ),
          if (MapDueDate.fromIso(land.isDone || land.isSavings ? null : land.dueDate) case final date?) ...[
            const SizedBox(height: 10),
            MapDueBanner(date),
          ],
          const SizedBox(height: 12),
          DecoratedBox(
            decoration: BoxDecoration(
              color: land.isSavings ? cs.secondaryContainer.withValues(alpha: .2) : cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
            ),
            child: FloatingLandIsland(
              structureType: land.structureType,
              stage: land.stage,
              owners: land.owners,
              height: isDesktop ? 166 : 152,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                '${formatPeso(land.paidAmount)} of ${formatPeso(land.totalAmount)}',
                style: LoanOwnerTheme.monoSm(context),
              ),
              Text('${land.progressPercent}%', style: LoanOwnerTheme.monoSm(context, color: accent)),
            ],
          ),
          const SizedBox(height: 7),
          OrchardProgressBar(value: land.progressPercent / 100, color: accent, height: 8),
          const SizedBox(height: 12),
          if (land.isDone)
            Text(
              land.isSavings ? 'Goal reached' : 'Paid in full',
              style: tt.titleSmall?.copyWith(color: cs.secondary),
            )
          else
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${formatPeso(land.remainingAmount)} left', style: tt.titleSmall),
                      Text(
                        land.isSavings
                            ? land.isFlexibleSavings ? 'Save anytime' : '${formatPeso(land.monthlyDue)}/mo target'
                            : land.termMonths > 1 && land.monthlyDue > 0
                                ? '${formatPeso(land.monthlyDue)}/mo · ${land.computedPaidInstallments}/${land.termMonths} paid'
                                : '${formatPeso(land.nextInstallmentDue)} due',
                        style: tt.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => showQuickPaymentDialog(context, land),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  icon: const Icon(Icons.add, size: 16),
                  label: Text(
                    land.isSavings
                        ? 'Save'
                        : isDesktop
                        ? 'Add Payment'
                        : 'Pay',
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _PossibleLandsShowcase extends StatelessWidget {
  const _PossibleLandsShowcase({
    required this.selectedStructure,
    required this.isDesktop,
    required this.onSelectStructure,
  });

  final String selectedStructure;
  final bool isDesktop;
  final ValueChanged<String> onSelectStructure;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return OrchardCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Possible Lands to Develop', style: tt.headlineSmall),
          const SizedBox(height: 4),
          Text(
            'Select a land to see how it grows as you make payments.',
            style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final columns = width >= 840
                  ? 5
                  : width >= 560
                  ? 3
                  : width >= 240
                  ? 2
                  : 1;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final type in const ['spaylater', 'farm', 'house', 'hotel', 'orchard'])
                    SizedBox(
                      width: (width - (columns - 1) * 12) / columns,
                      child: OrchardCard(
                        onTap: () => onSelectStructure(type),
                        padding: const EdgeInsets.all(12),
                        borderRadius: LoanOwnerRadius.lg,
                        backgroundColor: selectedStructure == type
                            ? cs.surfaceContainerLow
                            : cs.surfaceContainerLowest,
                        borderColor: selectedStructure == type ? cs.primary : cs.outlineVariant,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Center(
                              child: Image.asset(
                                landStageAssetPath(type, 4),
                                height: 76,
                                fit: BoxFit.contain,
                                errorBuilder: (_, _, _) => const SizedBox(height: 76),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(structureDisplayName(type), style: tt.titleSmall),
                            Text(structureSubtitle(type), style: tt.bodySmall),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        '${structureDisplayName(selectedStructure)} · Development Stages',
                        style: tt.titleSmall,
                      ),
                      Text('0% → 100% payoff progression', style: tt.bodySmall?.copyWith(color: cs.primary)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (final stage in const [
                      (1, 'Stage 1 · Poor'),
                      (2, 'Stage 2 · Developing'),
                      (3, 'Stage 3 · Growing'),
                      (4, 'Stage 4 · Done'),
                    ])
                      Expanded(
                        child: Column(
                          children: [
                            Image.asset(
                              landStageAssetPath(selectedStructure, stage.$1),
                              height: isDesktop ? 92 : 64,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => const SizedBox(height: 64),
                            ),
                            const SizedBox(height: 6),
                            Text(stage.$2, textAlign: TextAlign.center, style: tt.labelSmall),
                          ],
                        ),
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
