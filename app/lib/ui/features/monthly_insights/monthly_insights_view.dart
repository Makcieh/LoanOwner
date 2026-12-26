import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../domain/models/models.dart';
import '../../core/theme/loanowner_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/tactile_components.dart';

class MonthlyInsightsView extends StatelessWidget {
  const MonthlyInsightsView({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final insights = controller.insights;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = isDesktopShell(context);
        final useWide = constraints.maxWidth >= 740;
        final cs = Theme.of(context).colorScheme;
        final monthShort = insights.periodLabel.split(' ').first;

        return Column(
          children: [
            _InsightsHeader(
              isDesktop: isDesktop,
              periodLabel: insights.periodLabel,
              paceDeltaPercent: insights.paceDeltaPercent,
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (useWide)
                          Row(
                            children: [
                              Expanded(
                                child: MetricSummaryCard(
                                  label: 'Paid in $monthShort',
                                  value: formatPeso(insights.paidInMonth),
                                  valueColor: cs.primary,
                                  subtitle: 'Across ${insights.paidInstallmentsCount} installments',
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: MetricSummaryCard(
                                  label: 'Saved in $monthShort',
                                  value: formatPeso(insights.savedInMonth),
                                  valueColor: cs.secondary,
                                  subtitle: insights.savedInMonth > 0
                                      ? 'Savings orchards growing'
                                      : 'No savings deposits yet',
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: MetricSummaryCard(
                                  label: 'Projected Debt-Free',
                                  value: insights.projectedDebtFreeLabel,
                                  valueColor: cs.tertiary,
                                  subtitle: insights.monthlyPace > 0
                                      ? 'At current ${formatPeso(insights.monthlyPace)}/mo pace'
                                      : 'Log a payment to project',
                                ),
                              ),
                            ],
                          )
                        else ...[
                          Row(
                            children: [
                              Expanded(
                                child: MetricSummaryCard(
                                  label: 'Paid This Month',
                                  value: formatPeso(insights.paidInMonth),
                                  valueColor: cs.primary,
                                  subtitle: 'Across ${insights.paidInstallmentsCount} payments',
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: MetricSummaryCard(
                                  label: 'Saved This Month',
                                  value: formatPeso(insights.savedInMonth),
                                  valueColor: cs.secondary,
                                  subtitle: insights.savedInMonth > 0
                                      ? 'Orchards growing'
                                      : 'No deposits yet',
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          MetricSummaryCard(
                            label: 'Projected Debt-Free',
                            value: insights.projectedDebtFreeLabel,
                            valueColor: cs.tertiary,
                            subtitle: insights.monthlyPace > 0
                                ? 'At current ${formatPeso(insights.monthlyPace)}/mo pace'
                                : 'Log a payment to project',
                          ),
                        ],
                        const SizedBox(height: 20),
                        if (useWide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 12,
                                child: _SixMonthTrendCard(trend: insights.trend, isDesktop: true),
                              ),
                              const SizedBox(width: 20),
                              Expanded(
                                flex: 9,
                                child: _ContributionByLandCard(
                                  contributions: insights.contributionsByLand,
                                ),
                              ),
                            ],
                          )
                        else ...[
                          _SixMonthTrendCard(trend: insights.trend, isDesktop: false),
                          const SizedBox(height: 16),
                          _ContributionByLandCard(contributions: insights.contributionsByLand),
                        ],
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

class _InsightsHeader extends StatelessWidget {
  const _InsightsHeader({
    required this.isDesktop,
    required this.periodLabel,
    required this.paceDeltaPercent,
  });

  final bool isDesktop;
  final String periodLabel;
  final int paceDeltaPercent;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final sign = paceDeltaPercent >= 0 ? '+' : '';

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
                Text('Monthly Insights', style: isDesktop ? tt.headlineLarge : tt.headlineSmall),
                Text(
                  isDesktop
                      ? '$periodLabel payoff velocity, savings growth, and land-by-land contributions.'
                      : '$periodLabel summary',
                  style: tt.bodySmall,
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: paceDeltaPercent < 0 ? cs.errorContainer : cs.secondaryContainer,
              borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
            ),
            child: Text(
              isDesktop ? '$sign$paceDeltaPercent% vs last month' : '$sign$paceDeltaPercent% pace',
              style: LoanOwnerTheme.monoSm(
                context,
                color: paceDeltaPercent < 0 ? cs.onErrorContainer : cs.onSecondaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SixMonthTrendCard extends StatelessWidget {
  const _SixMonthTrendCard({required this.trend, required this.isDesktop});

  final List<MonthlyTrendPoint> trend;
  final bool isDesktop;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final maxTotal = trend.fold<double>(1.0, (m, p) => p.total > m ? p.total : m);

    return OrchardCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  isDesktop ? '6-Month Payoff & Savings Trend' : '6-Month Payoff Trend',
                  style: tt.titleLarge,
                ),
                Text(
                  trend.isEmpty
                      ? 'Last 6 months'
                      : '${trend.first.label}–${trend.last.label}',
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _ChartLegend(color: cs.primary, label: 'Loan Paid'),
              const SizedBox(width: 16),
              _ChartLegend(color: cs.secondary, label: 'Savings'),
            ],
          ),
          const SizedBox(height: 22),
          SizedBox(
            height: 210,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final point in trend)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            formatCompactPeso(point.total),
                            style: LoanOwnerTheme.monoSm(context, color: cs.onSurfaceVariant),
                          ),
                          const SizedBox(height: 6),
                          Expanded(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: FractionallySizedBox(
                                heightFactor: (point.total / maxTotal).clamp(0.08, 1.0),
                                child: Container(
                                  width: isDesktop ? 40 : 28,
                                  clipBehavior: Clip.antiAlias,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    color: cs.surfaceContainer,
                                  ),
                                  child: Column(
                                    children: [
                                      if (point.saved > 0)
                                        Expanded(
                                          flex: (point.saved * 100).round().clamp(1, 100000000),
                                          child: Container(color: cs.secondary),
                                        ),
                                      if (point.paid > 0)
                                        Expanded(
                                          flex: (point.paid * 100).round().clamp(1, 100000000),
                                          child: Container(color: cs.primary),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(point.label, style: tt.labelMedium),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartLegend extends StatelessWidget {
  const _ChartLegend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _ContributionByLandCard extends StatelessWidget {
  const _ContributionByLandCard({required this.contributions});

  final List<LandContribution> contributions;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final maxAmt = contributions.fold<double>(1.0, (m, c) => c.amount > m ? c.amount : m);

    return OrchardCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Contribution by Land', style: tt.titleLarge),
          const SizedBox(height: 14),
          if (contributions.isEmpty)
            Text('Log a payment this month to see land contributions.', style: tt.bodyMedium)
          else
            for (final item in contributions) ...[
              InkWell(
                onTap: () => context.go('/lands/${item.landId}'),
                borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Text(item.landName, style: tt.titleSmall),
                          Text(
                            formatPeso(item.amount),
                            style: LoanOwnerTheme.monoMd(
                              context,
                              color: item.category == 'savings' ? cs.secondary : cs.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    OrchardProgressBar(
                      value: item.amount / maxAmt,
                      color: item.category == 'savings' ? cs.secondary : cs.primary,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
        ],
      ),
    );
  }
}
