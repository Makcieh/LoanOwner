import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../domain/models/models.dart';
import '../../core/theme/loanowner_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/floating_land_island.dart';
import '../../core/widgets/tactile_components.dart';

class LandDetailView extends StatefulWidget {
  const LandDetailView({super.key, required this.landId});

  final String landId;

  @override
  State<LandDetailView> createState() => _LandDetailViewState();
}

class _LandDetailViewState extends State<LandDetailView> {
  final _amountController = TextEditingController(text: '2500');
  bool _submitting = false;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _submitQuickPayment(LoanOwnerController controller, LandPlot land) async {
    final amount = int.tryParse(_amountController.text.replaceAll(',', '').trim()) ?? 0;
    if (amount <= 0) return;
    setState(() => _submitting = true);
    final (updated, xp, upgraded) = await controller.logPayment(
      landId: land.id,
      amount: amount,
      method: 'GCash',
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          upgraded
              ? 'Logged ${formatPeso(amount)}! +$xp XP · ${updated.name} reached Stage ${updated.stage}!'
              : 'Logged ${formatPeso(amount)}! Earned +$xp XP.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final land = controller.findLand(widget.landId) ??
        (controller.lands.isNotEmpty ? controller.lands.first : null);

    if (land == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('Land not found'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => context.go('/'),
              child: const Text('Back to Land Map'),
            ),
          ],
        ),
      );
    }

    final payments = controller.paymentsForLand(land.id);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = isDesktopShell(context);
        final useTwoColumn = constraints.maxWidth >= 780;
        return Column(
          children: [
            _LandDetailHeader(land: land, isDesktop: isDesktop),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: isDesktop ? 28 : 16,
                  vertical: isDesktop ? 24 : 16,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1200),
                    child: useTwoColumn
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 11,
                                child: Column(
                                  children: [
                                    _IslandProgressHero(land: land),
                                    const SizedBox(height: 18),
                                    _CoOwnerBreakdownCard(land: land),
                                    if (land.products.isNotEmpty) ...[
                                      const SizedBox(height: 18),
                                      _ProductsBreakdownCard(products: land.products),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 20),
                              Expanded(
                                flex: 10,
                                child: Column(
                                  children: [
                                    _buildInlineLogPaymentCard(context, controller, land),
                                    const SizedBox(height: 18),
                                    _PaymentHistoryCard(payments: payments),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : Column(
                            children: [
                              _IslandProgressHero(land: land),
                              const SizedBox(height: 14),
                              _buildInlineLogPaymentCard(context, controller, land),
                              const SizedBox(height: 14),
                              _CoOwnerBreakdownCard(land: land),
                              if (land.products.isNotEmpty) ...[
                                const SizedBox(height: 14),
                                _ProductsBreakdownCard(products: land.products),
                              ],
                              const SizedBox(height: 14),
                              _PaymentHistoryCard(payments: payments),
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

  Widget _buildInlineLogPaymentCard(
    BuildContext context,
    LoanOwnerController controller,
    LandPlot land,
  ) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return OrchardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text('Log Payment', style: tt.titleLarge),
              Text(
                '${formatPeso(land.remainingAmount)} left',
                style: LoanOwnerTheme.monoSm(context, color: cs.primary),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _amountController,
                  keyboardType: TextInputType.number,
                  style: LoanOwnerTheme.monoMd(context),
                  decoration: const InputDecoration(prefixText: '₱ '),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: _submitting || land.isDone
                    ? null
                    : () => _submitQuickPayment(controller, land),
                icon: const Icon(Icons.add, size: 18),
                label: Text(land.isDone ? 'Paid Off' : 'Add Payment'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => context.go('/pay?landId=${land.id}'),
              icon: const Icon(Icons.receipt_long, size: 16),
              label: const Text('Choose payer, method & receipt note'),
            ),
          ),
        ],
      ),
    );
  }
}

class _LandDetailHeader extends StatelessWidget {
  const _LandDetailHeader({required this.land, required this.isDesktop});

  final LandPlot land;
  final bool isDesktop;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final coNames = land.owners.where((o) => !o.isSelf).map((o) => o.name).join(', ');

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
                Wrap(
                  spacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(land.name, style: isDesktop ? tt.headlineLarge : tt.headlineSmall),
                    StageBadge(stage: land.stage, label: land.stageLabel),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  coNames.isNotEmpty
                      ? '${structureDisplayName(land.structureType)} · Shared with $coNames · Next due ${land.dueDateLabel}'
                      : '${structureDisplayName(land.structureType)} · ${land.owners.length} ${land.owners.length == 1 ? 'Owner' : 'Owners'} · Due ${land.dueDateLabel}',
                  style: tt.bodySmall,
                ),
              ],
            ),
          ),
          if (isDesktop)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLow,
                borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Text(
                '${formatPeso(land.remainingAmount)} remaining',
                style: LoanOwnerTheme.monoMd(context, color: cs.primary),
              ),
            ),
        ],
      ),
    );
  }
}

class _IslandProgressHero extends StatelessWidget {
  const _IslandProgressHero({required this.land});

  final LandPlot land;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return OrchardCard(
      backgroundColor: cs.surfaceContainerLow,
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          FloatingLandIsland(
            structureType: land.structureType,
            stage: land.stage,
            owners: land.owners,
            height: 210,
          ),
          const SizedBox(height: 12),
          OrchardProgressBar(
            value: land.progressPercent / 100,
            color: land.isDone || land.isSavings ? cs.secondary : cs.primary,
            height: 12,
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                '${formatPeso(land.paidAmount)} / ${formatPeso(land.totalAmount)} (${land.progressPercent}%)',
                style: LoanOwnerTheme.monoMd(context),
              ),
              Text('Due ${land.dueDateLabel}', style: tt.bodySmall),
            ],
          ),
        ],
      ),
    );
  }
}

class _CoOwnerBreakdownCard extends StatelessWidget {
  const _CoOwnerBreakdownCard({required this.land});

  final LandPlot land;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return OrchardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text('Co-Owner Breakdown', style: tt.titleLarge),
              TextButton.icon(
                onPressed: () => context.go('/owners'),
                icon: const Icon(Icons.group, size: 16),
                label: const Text('Manage'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final owner in land.owners) ...[
            Row(
              children: [
                OwnerAvatarBubble(initials: owner.initials, tone: owner.colorTone, size: 32),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 8,
                        runSpacing: 2,
                        children: [
                          Text(
                            '${owner.name} (${owner.initials})',
                            style: tt.titleSmall,
                          ),
                          Text(
                            '${formatPeso(owner.paidAmount)} / ${formatPeso(owner.shareAmount)}',
                            style: LoanOwnerTheme.monoSm(context),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      OrchardProgressBar(
                        value: owner.progressPercent / 100,
                        color: owner.isSelf ? cs.primary : cs.secondary,
                        height: 8,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _ProductsBreakdownCard extends StatelessWidget {
  const _ProductsBreakdownCard({required this.products});

  final List<LandProduct> products;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return OrchardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Itemized Products', style: tt.titleLarge),
          const SizedBox(height: 10),
          for (final p in products)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(p.name, style: tt.bodyMedium),
                  Text(formatPeso(p.amount), style: LoanOwnerTheme.monoSm(context, color: cs.primary)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PaymentHistoryCard extends StatelessWidget {
  const _PaymentHistoryCard({required this.payments});

  final List<PaymentRecord> payments;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return OrchardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text('Payment History', style: tt.titleLarge),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: cs.surfaceContainer,
                  borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                ),
                child: Text(
                  '${payments.length} ${payments.length == 1 ? 'entry' : 'entries'}',
                  style: tt.labelMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (payments.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No payments logged yet. Log your first payment above to evolve this plot!',
                style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
              ),
            )
          else
            for (final p in payments) ...[
              Row(
                children: [
                  OwnerAvatarBubble(
                    initials: p.caretakerInitials,
                    tone: p.isSelf ? 'primary' : 'secondary',
                    size: 36,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${p.caretakerName} paid', style: tt.titleSmall),
                        Text(
                          '${p.dateLabel} · ${p.method}${p.referenceNote.isNotEmpty ? ' · ${p.referenceNote}' : ''}',
                          style: tt.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '+${formatPeso(p.amount)}',
                    style: LoanOwnerTheme.monoMd(context, color: cs.secondary),
                  ),
                ],
              ),
              if (p != payments.last) const Divider(height: 20),
            ],
        ],
      ),
    );
  }
}
