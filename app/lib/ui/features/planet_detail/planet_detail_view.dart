import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../domain/models/models.dart';
import '../../core/theme/loanowner_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/bill_screenshot_import_dialog.dart';
import '../../core/widgets/floating_land_island.dart';
import '../../core/widgets/quick_payment_dialog.dart';
import '../../core/widgets/tactile_components.dart';

class PlanetDetailView extends StatelessWidget {
  const PlanetDetailView({super.key, required this.planetType});

  final String planetType; // sloan | gloan

  String get _cleanType => planetType == 'gloan' ? 'gloan' : 'sloan';

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final planet = controller.planetFor(_cleanType);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final isGLoan = _cleanType == 'gloan';
    final accent = isGLoan ? const Color(0xFF1A73E8) : cs.primary;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = isDesktopShell(context);
        final isWide = constraints.maxWidth >= 780;

        return Column(
          children: [
            // Top bar
            Container(
              padding: EdgeInsets.symmetric(horizontal: isDesktop ? 28 : 16, vertical: 14),
              decoration: BoxDecoration(
                color: cs.surface,
                border: Border(bottom: BorderSide(color: cs.outlineVariant)),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back to Land Map',
                    onPressed: () => context.go('/'),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              planet.name,
                              style: isDesktop ? tt.headlineLarge : tt.headlineSmall,
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                                border: Border.all(color: accent.withValues(alpha: 0.35)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.public, size: 13, color: accent),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Planet · ${planet.lands.length} ${planet.lands.length == 1 ? 'Loan Land' : 'Loan Lands'}',
                                    style: tt.labelSmall?.copyWith(
                                      color: accent,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            StageBadge(stage: planet.stage, label: planet.stageLabel),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(planet.subtitle, style: tt.bodySmall),
                      ],
                    ),
                  ),
                  if (isDesktop) ...[
                    OutlinedButton.icon(
                      onPressed: () => _openScan(context),
                      icon: const Icon(Icons.document_scanner_outlined, size: 17),
                      label: Text('Scan ${isGLoan ? 'GLoan' : 'SLoan'}'),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      onPressed: () => context.go('/create?planet=$_cleanType'),
                      icon: const Icon(Icons.add_location_alt, size: 17),
                      label: const Text('Add Loan Land'),
                    ),
                  ],
                ],
              ),
            ),

            // Body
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
                        // Planet Hero Card
                        _PlanetHeroCard(
                          planet: planet,
                          accent: accent,
                          isWide: isWide,
                          onScan: () => _openScan(context),
                          onAddLoan: () => context.go('/create?planet=$_cleanType'),
                        ),
                        const SizedBox(height: 22),

                        // Inner Loan Lands Section Header
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            runSpacing: 8,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Loan Lands on ${planet.name}',
                                    style: tt.headlineSmall,
                                  ),
                                  Text(
                                    planet.lands.isEmpty
                                        ? 'Scan a screenshot or add a loan to plant your first land on this planet.'
                                        : 'Each loan evolves independently (Stages 1–4) and powers up your entire planet.',
                                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                                  ),
                                ],
                              ),
                              if (!isDesktop)
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () => _openScan(context),
                                      icon: const Icon(Icons.document_scanner_outlined, size: 16),
                                      label: const Text('Scan'),
                                    ),
                                    FilledButton.icon(
                                      onPressed: () => context.go('/create?planet=$_cleanType'),
                                      icon: const Icon(Icons.add, size: 16),
                                      label: const Text('Add Loan'),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        if (planet.lands.isEmpty)
                          OrchardCard(
                            backgroundColor: cs.surfaceContainerLow,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                              child: Column(
                                children: [
                                  Image.asset(
                                    planetStageAssetPath(_cleanType, 1),
                                    height: 150,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, _, _) => Icon(Icons.public, size: 64, color: accent),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    '${planet.name} is ready for landing!',
                                    style: tt.headlineSmall,
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    isGLoan
                                        ? 'Upload your GLoan account screenshot (with Breakdown of Charges expanded) or add a loan manually.'
                                        : 'Upload your SLoan Outstanding Loans or scrolling Loan Details screenshot to auto-plant all your SLoan lands.',
                                    style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 16),
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 10,
                                    alignment: WrapAlignment.center,
                                    children: [
                                      FilledButton.icon(
                                        onPressed: () => _openScan(context),
                                        icon: const Icon(Icons.document_scanner_outlined, size: 18),
                                        label: Text('Scan ${isGLoan ? 'GLoan' : 'SLoan'} Screenshot'),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: () => context.go('/create?planet=$_cleanType'),
                                        icon: const Icon(Icons.add_location_alt, size: 18),
                                        label: const Text('Add Manually'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          )
                        else if (isWide)
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: planet.lands.length,
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisSpacing: 18,
                              crossAxisSpacing: 18,
                              mainAxisExtent: 380,
                            ),
                            itemBuilder: (context, index) => _PlanetInnerLandCard(
                              land: planet.lands[index],
                              accent: accent,
                            ),
                          )
                        else
                          Column(
                            children: [
                              for (final land in planet.lands) ...[
                                _PlanetInnerLandCard(land: land, accent: accent),
                                const SizedBox(height: 14),
                              ],
                            ],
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

  Future<void> _openScan(BuildContext context) async {
    await showBillScreenshotImportDialog(
      context,
      initialProvider: _cleanType,
      initialTab: 0,
    );
  }
}

class _PlanetHeroCard extends StatelessWidget {
  const _PlanetHeroCard({
    required this.planet,
    required this.accent,
    required this.isWide,
    required this.onScan,
    required this.onAddLoan,
  });

  final PlanetSummary planet;
  final Color accent;
  final bool isWide;
  final VoidCallback onScan;
  final VoidCallback onAddLoan;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    final spriteWidget = Center(
      child: Image.asset(
        planet.assetPath,
        height: isWide ? 245 : 200,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => Icon(Icons.public, size: 110, color: accent),
      ),
    );

    final statsPanel = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 10,
          children: [
            _PlanetKpiPill(
              label: 'Remaining Balance',
              value: formatPeso(planet.remainingAmount, alwaysShowCentavos: true),
              valueColor: accent,
            ),
            _PlanetKpiPill(
              label: 'Paid So Far',
              value: '${formatPeso(planet.paidAmount, alwaysShowCentavos: true)} (${planet.progressPercent}%)',
              valueColor: cs.secondary,
            ),
            _PlanetKpiPill(
              label: 'Est. Monthly Total',
              value: planet.monthlyDue > 0
                  ? '${formatPeso(planet.monthlyDue, alwaysShowCentavos: true)}/mo'
                  : 'All Paid',
            ),
            if (planet.nextDueDateLabel != null)
              _PlanetKpiPill(
                label: 'Next Due',
                value: planet.nextDueDateLabel!,
              ),
          ],
        ),
        const SizedBox(height: 14),
        OrchardProgressBar(
          value: planet.progressPercent / 100,
          color: planet.isDone ? cs.secondary : accent,
          height: 12,
        ),
        const SizedBox(height: 14),
        // Planet Evolution Stages preview strip
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: cs.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: Row(
            children: [
              for (final s in const [
                (1, '1. Poor'),
                (2, '2. Developing'),
                (3, '3. Growing'),
                (4, '4. Thriving'),
              ])
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                    decoration: BoxDecoration(
                      color: planet.stage == s.$1
                          ? accent.withValues(alpha: 0.12)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      children: [
                        Image.asset(
                          planetStageAssetPath(planet.planetType, s.$1),
                          height: 44,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const SizedBox(height: 44),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          s.$2,
                          style: tt.labelSmall?.copyWith(
                            fontSize: 10,
                            fontWeight: planet.stage == s.$1 ? FontWeight.w700 : FontWeight.w500,
                            color: planet.stage == s.$1 ? accent : cs.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );

    return OrchardCard(
      backgroundColor: accent.withValues(alpha: 0.06),
      borderColor: accent.withValues(alpha: 0.35),
      padding: EdgeInsets.all(isWide ? 22 : 16),
      child: isWide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(flex: 9, child: spriteWidget),
                const SizedBox(width: 24),
                Expanded(flex: 13, child: statsPanel),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                spriteWidget,
                const SizedBox(height: 14),
                statsPanel,
              ],
            ),
    );
  }
}

class _PlanetKpiPill extends StatelessWidget {
  const _PlanetKpiPill({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 2),
          Text(value, style: LoanOwnerTheme.monoSm(context, color: valueColor)),
        ],
      ),
    );
  }
}

class _PlanetInnerLandCard extends StatelessWidget {
  const _PlanetInnerLandCard({
    required this.land,
    required this.accent,
  });

  final LandPlot land;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final paidInst = land.computedPaidInstallments;

    return OrchardCard(
      onTap: () => context.go('/lands/${land.id}'),
      padding: const EdgeInsets.all(16),
      borderColor: land.isDone ? cs.secondary.withValues(alpha: 0.45) : cs.outlineVariant,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      land.name,
                      style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${land.lenderName.isNotEmpty ? land.lenderName : structureDisplayName(land.structureType)}'
                      '${land.startDate.isNotEmpty ? ' · Started ${formatMonthDayYear(land.startDate)}' : ''}',
                      style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StageBadge(stage: land.stage, label: land.stageLabel, compact: true),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              _MiniTag(
                text: '$paidInst/${land.termMonths} paid',
                bg: cs.secondaryContainer.withValues(alpha: 0.5),
                fg: cs.onSecondaryContainer,
              ),
              if (land.interestRate > 0)
                _MiniTag(
                  text: '${formatRate(land.interestRate)}/mo',
                  bg: cs.surfaceContainer,
                  fg: cs.onSurfaceVariant,
                ),
              if (land.protectionFeeAmount > 0)
                _MiniTag(
                  text: 'Prot. ${formatPeso(land.protectionFeeAmount)}',
                  bg: cs.surfaceContainer,
                  fg: cs.onSurfaceVariant,
                ),
              if (land.overdueBillsCount > 0)
                _MiniTag(
                  text: '${land.overdueBillsCount} Overdue',
                  bg: cs.error,
                  fg: cs.onError,
                ),
            ],
          ),
          const SizedBox(height: 6),
          FloatingLandIsland(
            structureType: land.structureType,
            stage: land.stage,
            owners: land.owners,
            height: 136,
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${formatPeso(land.paidAmount)} / ${formatPeso(land.totalAmount)}',
                style: LoanOwnerTheme.monoSm(context),
              ),
              Text(
                '${land.progressPercent}%',
                style: LoanOwnerTheme.monoSm(context, color: land.isDone ? cs.secondary : accent),
              ),
            ],
          ),
          const SizedBox(height: 6),
          OrchardProgressBar(
            value: land.progressPercent / 100,
            color: land.isDone ? cs.secondary : accent,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      land.isDone
                          ? 'Paid off!'
                          : '${formatPeso(land.nextInstallmentDue, alwaysShowCentavos: true)}/mo',
                      style: LoanOwnerTheme.monoSm(context, color: accent),
                    ),
                    Text(
                      land.isDone
                          ? 'Stage 4 Complete'
                          : 'Due ${land.dueDateLabel} · Every ${formatOrdinalDay(land.billingDay)}',
                      style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (!land.isDone)
                FilledButton.tonalIcon(
                  onPressed: () => showQuickPaymentDialog(context, land),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.payments_outlined, size: 15),
                  label: const Text('Pay'),
                )
              else
                Icon(Icons.verified, color: cs.secondary, size: 22),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.text, required this.bg, required this.fg});

  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: fg,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}
