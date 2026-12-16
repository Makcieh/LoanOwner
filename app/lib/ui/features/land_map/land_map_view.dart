import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../domain/models/models.dart';
import '../../core/theme/loanowner_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/floating_land_island.dart';
import '../../core/widgets/quick_payment_dialog.dart';
import '../../core/widgets/tactile_components.dart';

class LandMapView extends StatefulWidget {
  const LandMapView({super.key});

  @override
  State<LandMapView> createState() => _LandMapViewState();
}

class _LandMapViewState extends State<LandMapView> {
  int _worldTabIndex = 0; // 0=All/My Lands, 1=Shared, 2=Savings
  String _structureFilter = 'all';
  String _previewStructure = 'farm';

  List<LandPlot> _filterLands(List<LandPlot> all) {
    return all.where((land) {
      if (_worldTabIndex == 1 && land.owners.length <= 1 && land.category != 'shared') {
        return false;
      }
      if (_worldTabIndex == 2 && !land.isSavings) {
        return false;
      }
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
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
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
              Text(
                'Split payments and earn Co-Owner Sync quest XP together.',
                style: tt.bodySmall,
              ),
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
                        final share = (land.totalAmount / (land.owners.length + 1)).round();
                        await controller.assignOwnerToLand(land.id, ct, share);
                        if (ctx.mounted) Navigator.pop(ctx);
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
    final lands = _filterLands(controller.lands);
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
                padding: EdgeInsets.symmetric(
                  horizontal: isDesktop ? 28 : 16,
                  vertical: isDesktop ? 24 : 14,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1200),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!isDesktop) ...[
                          _MobileQuickToolsBar(unreadCount: controller.unreadNotificationsCount),
                          const SizedBox(height: 14),
                        ],
                        if (useThreeMetrics)
                          _WebMetricsRow(summary: summary)
                        else
                          _MobileHeroSummaryCard(summary: summary),
                        const SizedBox(height: 20),

                        // World tabs + Structure chips
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            OrchardSegmentedTabs(
                              labels: isDesktop
                                  ? const ['My Lands', 'Shared With Me', 'Savings']
                                  : const ['My Lands', 'Shared', 'Savings'],
                              selectedIndex: _worldTabIndex,
                              onSelected: (i) => setState(() => _worldTabIndex = i),
                            ),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  OrchardFilterChip(
                                    label: 'All (${controller.lands.length})',
                                    selected: _structureFilter == 'all',
                                    onTap: () => setState(() => _structureFilter = 'all'),
                                  ),
                                  const SizedBox(width: 8),
                                  for (final entry in const [
                                    ('farm', 'Farm'),
                                    ('hotel', 'Hotel'),
                                    ('house', 'House'),
                                    ('orchard', 'Orchard'),
                                  ]) ...[
                                    OrchardFilterChip(
                                      label: entry.$2,
                                      selected: _structureFilter == entry.$1,
                                      onTap: () => setState(() => _structureFilter = entry.$1),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),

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
                                          ? 'Turn any loan or savings goal into a living Farm, House, Hotel, or Orchard plot.'
                                          : 'Try another filter or plant a new land plot.',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                                          ),
                                    ),
                                    const SizedBox(height: 16),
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
                        else if (useTwoColumnGrid)
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: lands.length,
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisSpacing: 20,
                              crossAxisSpacing: 20,
                              mainAxisExtent: 412,
                            ),
                            itemBuilder: (context, index) => _LandPlotCard(
                              land: lands[index],
                              isDesktop: true,
                              onAddOwner: () => _showAssignOwnerSheet(context, lands[index]),
                            ),
                          )
                        else
                          Column(
                            children: [
                              for (final land in lands) ...[
                                _LandPlotCard(
                                  land: land,
                                  isDesktop: false,
                                  onAddOwner: () => _showAssignOwnerSheet(context, land),
                                ),
                                const SizedBox(height: 14),
                              ],
                            ],
                          ),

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
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
        decoration: BoxDecoration(
          color: cs.surface,
          border: Border(bottom: BorderSide(color: cs.outlineVariant)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Land Map Overview', style: tt.headlineLarge),
                  const SizedBox(height: 2),
                  Text(
                    'Track your loan plots, savings orchards, and shared owners in one view.',
                    style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                  ),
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
                Text(
                  '${controller.lands.length} Lands · Level ${controller.user.worldLevel}',
                  style: tt.bodySmall,
                ),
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
          FilledButton.icon(
            onPressed: () => context.go('/create'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            icon: const Icon(Icons.add_location_alt, size: 16),
            label: const Text('Claim Land'),
          ),
        ],
      ),
    );
  }
}

class _MobileQuickToolsBar extends StatelessWidget {
  const _MobileQuickToolsBar({required this.unreadCount});

  final int unreadCount;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          OrchardFilterChip(
            label: 'Log Payment',
            icon: Icons.payments_outlined,
            selected: false,
            onTap: () => context.go('/pay'),
          ),
          const SizedBox(width: 8),
          OrchardFilterChip(
            label: 'Calendar',
            icon: Icons.calendar_month_outlined,
            selected: false,
            onTap: () => context.go('/calendar'),
          ),
          const SizedBox(width: 8),
          OrchardFilterChip(
            label: 'Upgrades',
            icon: Icons.auto_awesome_outlined,
            selected: false,
            onTap: () => context.go('/upgrades'),
          ),
          const SizedBox(width: 8),
          OrchardFilterChip(
            label: 'Insights',
            icon: Icons.insights_outlined,
            selected: false,
            onTap: () => context.go('/insights'),
          ),
          const SizedBox(width: 8),
          OrchardFilterChip(
            label: unreadCount > 0 ? 'Alerts ($unreadCount)' : 'Alerts',
            icon: Icons.notifications_outlined,
            selected: false,
            onTap: () => context.go('/notifications'),
          ),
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
    final nextDue = summary.nextMilestoneDue;

    return OrchardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text('Active Loan Balance', style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: cs.secondaryContainer,
                  borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                ),
                child: Text(
                  '+${formatPeso(summary.savingsTotal)} Saved',
                  style: LoanOwnerTheme.monoSm(context, color: cs.onSecondaryContainer),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            formatPeso(summary.activeLoanBalance),
            style: tt.displayMedium?.copyWith(fontSize: 32),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            runSpacing: 8,
            children: [
              InkWell(
                onTap: () => context.go('/calendar'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Next due', style: tt.bodySmall),
                    Text(
                      nextDue == null
                          ? 'All caught up'
                          : '${nextDue.dueDateLabel} · ${formatPeso(nextDue.amountDue)}',
                      style: LoanOwnerTheme.monoSm(context, color: cs.primary),
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: () => context.go('/insights'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Overall payoff', style: tt.bodySmall),
                    Text(
                      '${summary.overallPayoffPercent}% XP',
                      style: LoanOwnerTheme.monoSm(context, color: cs.secondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          OrchardProgressBar(
            value: summary.overallPayoffPercent / 100,
            color: cs.primary,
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

    return Row(
      children: [
        Expanded(
          child: MetricSummaryCard(
            label: 'Active Loan Balance',
            value: formatPeso(summary.activeLoanBalance),
            subtitle: 'Across ${summary.activeLoanCount} active loan lands',
            onTap: () => context.go('/insights'),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: MetricSummaryCard(
            label: 'Savings Orchard',
            value: formatPeso(summary.savingsTotal),
            valueColor: cs.secondary,
            subtitle: '${summary.savingsPercent}% of ${formatPeso(summary.savingsGoal)} goal',
            onTap: () => context.go('/insights'),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: MetricSummaryCard(
            label: 'Next Milestone Due',
            value: nextDue?.dueDateLabel ?? 'All Paid',
            valueColor: cs.primary,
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

class _LandPlotCard extends StatelessWidget {
  const _LandPlotCard({
    required this.land,
    required this.isDesktop,
    required this.onAddOwner,
  });

  final LandPlot land;
  final bool isDesktop;
  final VoidCallback onAddOwner;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    final Color bgTint;
    final Color borderColor;
    switch (land.stage) {
      case 1:
        bgTint = cs.errorContainer.withValues(alpha: 0.25);
        borderColor = cs.error.withValues(alpha: 0.30);
      case 2:
        bgTint = cs.surfaceContainerLow;
        borderColor = cs.outlineVariant;
      case 3:
        bgTint = cs.tertiaryContainer.withValues(alpha: 0.08);
        borderColor = cs.tertiary.withValues(alpha: 0.25);
      default:
        bgTint = cs.secondaryContainer.withValues(alpha: 0.28);
        borderColor = cs.secondary.withValues(alpha: 0.35);
    }

    return OrchardCard(
      onTap: () => context.go('/lands/${land.id}'),
      backgroundColor: bgTint,
      borderColor: borderColor,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
                        border: Border.all(color: cs.outlineVariant),
                      ),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(land.name, style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                          StageBadge(stage: land.stage, label: land.stageLabel, compact: true),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OwnerAvatarStack(
                owners: land.owners,
                onAddPressed: onAddOwner,
                size: 30,
              ),
            ],
          ),
          const SizedBox(height: 8),
          FloatingLandIsland(
            structureType: land.structureType,
            stage: land.stage,
            owners: land.owners,
            height: isDesktop ? 204 : 196,
          ),
          const SizedBox(height: 8),
          OrchardProgressBar(
            value: land.progressPercent / 100,
            color: land.isDone || land.isSavings ? cs.secondary : cs.primary,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${formatPeso(land.paidAmount)} / ${formatPeso(land.totalAmount)} (${land.progressPercent}%)',
                      style: LoanOwnerTheme.monoSm(context),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${land.owners.length} ${land.owners.length == 1 ? 'person' : 'people'} · ${land.dueDateLabel}',
                      style: tt.bodySmall,
                    ),
                  ],
                ),
              ),
              if (land.isDone)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: cs.secondaryContainer,
                    borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle, size: 16, color: cs.onSecondaryContainer),
                      const SizedBox(width: 6),
                      Text(
                        'Done',
                        style: tt.labelMedium?.copyWith(color: cs.onSecondaryContainer),
                      ),
                    ],
                  ),
                )
              else
                FilledButton.icon(
                  onPressed: () => showQuickPaymentDialog(context, land),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  ),
                  icon: const Icon(Icons.add, size: 16),
                  label: Text(isDesktop ? 'Add Payment' : 'Pay'),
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
            'Click any land to preview all 4 pixel-art development stages from Poor to Done.',
            style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final type in const ['farm', 'house', 'hotel', 'orchard'])
                SizedBox(
                  width: isDesktop ? 260 : 155,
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
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      '${structureDisplayName(selectedStructure)} · Development Stages',
                      style: tt.titleSmall,
                    ),
                    Text(
                      '0% → 100% payoff progression',
                      style: tt.bodySmall?.copyWith(color: cs.primary),
                    ),
                  ],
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
                            Text(
                              stage.$2,
                              textAlign: TextAlign.center,
                              style: tt.labelSmall,
                            ),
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
