import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../data/services/cloudflare_api_client.dart';
import '../../../domain/models/models.dart';
import '../../core/theme/loanowner_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/add_product_dialog.dart';
import '../../core/widgets/all_paid_button.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/bill_screenshot_import_dialog.dart';
import '../../core/widgets/floating_land_island.dart';
import '../../core/widgets/loan_owner_field.dart';
import '../../core/widgets/monthly_bills_section.dart';
import '../../core/widgets/savings_pace_selector.dart';
import '../../core/widgets/tactile_components.dart';

class LandDetailView extends StatefulWidget {
  const LandDetailView({super.key, required this.landId});

  final String landId;

  @override
  State<LandDetailView> createState() => _LandDetailViewState();
}

class _LandDetailViewState extends State<LandDetailView> {
  final _amountController = TextEditingController();
  String? _initializedForLandId;
  String? _selectedPayerId;
  String? _productOwnerFilter;
  String _selectedMethod = 'GCash';
  bool _submitting = false;
  bool _showAllSchedule = false;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  void _syncDefaultsForLand(LandPlot land) {
    final key = '${land.id}/${land.defaultPayerId}/${land.monthlyDue}';
    if (_initializedForLandId == key) return;
    _initializedForLandId = key;
    _selectedPayerId = land.defaultPayerId;
    _productOwnerFilter = null;
    _selectedMethod = land.isSpayLater ? 'ShopeePay' : 'GCash';
    if (!land.isDone) {
      final suggested = land.nextInstallmentDue;
      _amountController.text = suggested > 0 ? formatPesoInput(suggested) : '';
    } else {
      _amountController.clear();
    }
  }

  Future<void> _submitQuickPayment(LoanOwnerController controller, LandPlot land) async {
    final amount = parsePesos(_amountController.text);
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a payment amount above ₱0.')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      final (updated, xp, upgraded) = await controller.logPayment(
        landId: land.id,
        caretakerId: _selectedPayerId,
        amount: amount,
        method: _selectedMethod,
      );
      if (!mounted) return;
      final applied = roundPesos(math.min(amount, land.remainingAmount));
      _amountController.text = updated.isDone || updated.isFlexibleSavings
          ? '' : formatPesoInput(updated.nextInstallmentDue);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            upgraded
                ? 'Logged ${formatPeso(applied)}! +$xp XP · ${updated.name} reached Stage ${updated.stage}!'
                : 'Logged ${formatPeso(applied)}! Earned +$xp XP.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiException
          ? e.message
          : e is StateError
              ? e.message
              : 'Unable to log payment right now.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _confirmDeleteLand(LoanOwnerController controller, LandPlot land) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${land.name}?'),
        content: const Text(
          'This removes the land plot, its installment schedule, and its payment records. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            child: const Text('Delete Land'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await controller.deleteLand(land.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Deleted ${land.name}.')),
      );
      context.go('/');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is ApiException ? e.message : 'Unable to delete land.')),
      );
    }
  }

  Future<void> _showEditLandDialog(LoanOwnerController controller, LandPlot land) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => _EditLandDialog(land: land),
    );
  }

  Future<void> _confirmDeleteProduct(
    LoanOwnerController controller,
    LandPlot land,
    LandProduct product,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${product.name}?'),
        content: Text(
          'This removes ${product.name} (${formatPeso(product.effectiveTotalAmount)}) and automatically recalculates ${land.name}\'s total and ${product.caretakerName}\'s share.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await controller.deleteProductFromLand(land.id, product.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Removed ${product.name} and updated totals.')),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiException
          ? e.message
          : e is StateError
              ? e.message
              : 'Unable to remove product.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _confirmDeletePayment(LoanOwnerController controller, PaymentRecord p) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete payment?'),
        content: Text(
          'Undo ${formatPeso(p.amount)} logged on ${p.dateLabel}? The land balance, next due date, and +${p.xpEarned} XP will be reversed.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await controller.deletePayment(p.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Payment deleted and balance updated.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is ApiException ? e.message : 'Unable to delete payment.')),
      );
    }
  }

  Future<void> _showAssignOwnerSheet(LoanOwnerController controller, LandPlot land) async {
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
              const SizedBox(height: 12),
              if (unassigned.isEmpty)
                Row(
                  children: [
                    const Expanded(child: Text('All caretakers are already assigned here.')),
                    FilledButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        context.go('/owners');
                      },
                      child: const Text('Invite New'),
                    ),
                  ],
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
                          if (!mounted) return;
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

  Future<void> _removeOwner(LoanOwnerController controller, LandPlot land, LandOwnerShare owner) async {
    try {
      await controller.removeOwnerFromLand(land.id, owner.caretakerId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Removed ${owner.name} from ${land.name}.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is ApiException ? e.message : 'Unable to remove owner.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final land = controller.findLand(widget.landId);

    if (land == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.landscape_outlined, size: 52, color: Theme.of(context).colorScheme.outline),
              const SizedBox(height: 12),
              Text('Land not found', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 6),
              Text(
                'This land may have been deleted or the link is invalid.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => context.go('/'),
                child: const Text('Back to Land Map'),
              ),
            ],
          ),
        ),
      );
    }

    _syncDefaultsForLand(land);
    final payments = controller.paymentsForLand(land.id);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = isDesktopShell(context);
        final useTwoColumn = constraints.maxWidth >= 780;
        return Column(
          children: [
            _LandDetailHeader(
              land: land,
              isDesktop: isDesktop,
              onEdit: () => _showEditLandDialog(controller, land),
              onDelete: () => _confirmDeleteLand(controller, land),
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
                                    if (land.isSpayLater || land.hasMonthlyBills) ...[
                                      MonthlyBillsCard(
                                        land: land,
                                        onScanBill: () => showBillScreenshotImportDialog(
                                          context,
                                          targetLand: land,
                                          initialProvider: land.isSpayLater
                                              ? 'spaylater'
                                              : land.isGLoanPlanet
                                                  ? 'gloan'
                                                  : 'sloan',
                                        ),
                                        onAddManualBill: () => showAddMonthlyBillDialog(context, land),
                                      ),
                                      const SizedBox(height: 18),
                                    ],
                                    _ProductsBreakdownCard(
                                      land: land,
                                      ownerFilter: _productOwnerFilter,
                                      onFilterChanged: (id) =>
                                          setState(() => _productOwnerFilter = id),
                                      onAddProduct: () => showAddProductDialog(context, land),
                                      onScanBill: () => showBillScreenshotImportDialog(
                                        context,
                                        targetLand: land,
                                        initialProvider: land.isSpayLater
                                            ? 'spaylater'
                                            : land.isGLoanPlanet
                                                ? 'gloan'
                                                : 'sloan',
                                      ),
                                      onDeleteProduct: (p) =>
                                          _confirmDeleteProduct(controller, land, p),
                                    ),
                                    const SizedBox(height: 18),
                                    _CoOwnerBreakdownCard(
                                      land: land,
                                      onAddOwner: () => _showAssignOwnerSheet(controller, land),
                                      onRemoveOwner: (o) => _removeOwner(controller, land, o),
                                    ),
                                    const SizedBox(height: 18),
                                    _InstallmentPlanCard(
                                      land: land,
                                      showAll: _showAllSchedule,
                                      onToggleShowAll: () =>
                                          setState(() => _showAllSchedule = !_showAllSchedule),
                                    ),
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
                                    _PaymentHistoryCard(
                                      payments: payments,
                                      onDelete: (p) => _confirmDeletePayment(controller, p),
                                    ),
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
                              if (land.isSpayLater || land.hasMonthlyBills) ...[
                                MonthlyBillsCard(
                                  land: land,
                                  onScanBill: () => showBillScreenshotImportDialog(
                                    context,
                                    targetLand: land,
                                    initialProvider: land.isSpayLater
                                        ? 'spaylater'
                                        : land.isGLoanPlanet
                                            ? 'gloan'
                                            : 'sloan',
                                  ),
                                  onAddManualBill: () => showAddMonthlyBillDialog(context, land),
                                ),
                                const SizedBox(height: 14),
                              ],
                              _ProductsBreakdownCard(
                                land: land,
                                ownerFilter: _productOwnerFilter,
                                onFilterChanged: (id) => setState(() => _productOwnerFilter = id),
                                onAddProduct: () => showAddProductDialog(context, land),
                                onScanBill: () => showBillScreenshotImportDialog(
                                  context,
                                  targetLand: land,
                                  initialProvider: land.isSpayLater
                                      ? 'spaylater'
                                      : land.isGLoanPlanet
                                          ? 'gloan'
                                          : 'sloan',
                                ),
                                onDeleteProduct: (p) =>
                                    _confirmDeleteProduct(controller, land, p),
                              ),
                              const SizedBox(height: 14),
                              _CoOwnerBreakdownCard(
                                land: land,
                                onAddOwner: () => _showAssignOwnerSheet(controller, land),
                                onRemoveOwner: (o) => _removeOwner(controller, land, o),
                              ),
                              const SizedBox(height: 14),
                              _InstallmentPlanCard(
                                land: land,
                                showAll: _showAllSchedule,
                                onToggleShowAll: () =>
                                    setState(() => _showAllSchedule = !_showAllSchedule),
                              ),
                              const SizedBox(height: 14),
                              _PaymentHistoryCard(
                                payments: payments,
                                onDelete: (p) => _confirmDeletePayment(controller, p),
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

  Widget _buildInlineLogPaymentCard(
    BuildContext context,
    LoanOwnerController controller,
    LandPlot land,
  ) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final entered = parsePesos(_amountController.text);

    return OrchardCard(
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
                Text(land.isSavings ? 'Log Deposit' : 'Log Payment', style: tt.titleLarge),
                Text(
                  '${formatPeso(land.remainingAmount)} left',
                  style: LoanOwnerTheme.monoSm(context, color: cs.primary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _amountController,
                  enabled: !land.isDone,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: LoanOwnerTheme.monoMd(context),
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(prefixText: '₱ '),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: _submitting || land.isDone || entered <= 0
                    ? null
                    : () => _submitQuickPayment(controller, land),
                icon: const Icon(Icons.add, size: 18),
                label: Text(
                  land.isDone
                      ? (land.isSavings ? 'Goal Reached' : 'Paid Off')
                      : (land.isSavings ? 'Add Deposit' : 'Add Payment'),
                ),
              ),
            ],
          ),
          if (!land.isDone) ...[
            if (land.owners.length > 1 || land.isSpayLater) ...[
              const SizedBox(height: 10),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  Text(land.isSavings ? 'Who deposited?' : 'Who paid?', style: tt.labelMedium),
                  if (land.isSpayLater) AllPaidButton(
                    land: land,
                    method: _selectedMethod,
                    enabled: !_submitting,
                    onSaved: (updated) => setState(() {
                      _selectedPayerId = updated.defaultPayerId;
                      _amountController.text = updated.isDone ? '' : formatPesoInput(updated.nextInstallmentDue);
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final o in land.owners) ...[
                      OrchardFilterChip(
                        label: o.isSelf ? 'You (${o.initials})' : o.name,
                        selected: (_selectedPayerId ??
                                land.owners.where((x) => x.isSelf).firstOrNull?.caretakerId) ==
                            o.caretakerId,
                        onTap: () => setState(() {
                          _selectedPayerId = o.caretakerId;
                          final ownerLeft = roundPesos(math.max(0.0, o.shareAmount - o.paidAmount));
                          if (!land.isSavings && !o.isSelf && ownerLeft > 0) {
                            _amountController.text = formatPesoInput(ownerLeft);
                          }
                        }),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (land.monthlyDue > 0 && land.nextInstallmentDue < land.remainingAmount)
                  OrchardFilterChip(
                    label: land.isSavings
                        ? 'Monthly (${formatPeso(land.nextInstallmentDue)})'
                        : '1 Month (${formatPeso(land.nextInstallmentDue)})',
                    selected: (entered - land.nextInstallmentDue).abs() < 0.01,
                    onTap: () => setState(() => _amountController.text = formatPesoInput(land.nextInstallmentDue)),
                  ),
                OrchardFilterChip(
                  label: land.isSavings
                      ? 'Complete Goal (${formatPeso(land.remainingAmount)})'
                      : 'Pay Full (${formatPeso(land.remainingAmount)})',
                  selected: entered == land.remainingAmount,
                  onTap: () => setState(() => _amountController.text = '${land.remainingAmount}'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final m in const ['GCash', 'ShopeePay', 'Maya', 'Bank Transfer', 'Cash']) ...[
                    OrchardFilterChip(
                      label: m,
                      selected: _selectedMethod == m,
                      onTap: () => setState(() => _selectedMethod = m),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => context.go('/pay?landId=${land.id}'),
              icon: const Icon(Icons.receipt_long, size: 16),
              label: const Text('Choose payer & receipt reference'),
            ),
          ),
        ],
      ),
    );
  }
}

class _InstallmentPlanCard extends StatelessWidget {
  const _InstallmentPlanCard({
    required this.land,
    required this.showAll,
    required this.onToggleShowAll,
  });

  final LandPlot land;
  final bool showAll;
  final VoidCallback onToggleShowAll;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final schedule = land.schedule;
    final visibleRows = showAll || schedule.length <= 6 ? schedule : schedule.take(6).toList();
    final paidCount = land.computedPaidInstallments;

    return OrchardCard(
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
                  land.isSpayLater
                      ? 'SPayLater Plan & Bills'
                      : land.isSavings
                          ? 'Savings Plan'
                          : 'Repayment Plan',
                  style: tt.titleLarge,
                ),
                PlanTypeBadge(planType: land.planType, isZeroInterest: land.isZeroInterest),
              ],
            ),
          ),
          if (land.isSpayLater && land.shopName.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.storefront_outlined, size: 15, color: cs.primary),
                const SizedBox(width: 6),
                Text(land.shopName, style: tt.labelLarge?.copyWith(color: cs.primary)),
              ],
            ),
          ],
          if (land.lenderName.isNotEmpty ||
              land.startDate.isNotEmpty ||
              land.externalLoanId.isNotEmpty ||
              land.protectionFeeAmount > 0 ||
              land.penaltiesAmount > 0) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (land.lenderName.isNotEmpty)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.account_balance_outlined, size: 14),
                    label: Text(land.lenderName, style: tt.labelSmall),
                  ),
                if (land.startDate.isNotEmpty)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.event_outlined, size: 14),
                    label: Text('Started ${formatMonthDayYear(land.startDate)}', style: tt.labelSmall),
                  ),
                if (land.externalLoanId.isNotEmpty)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.tag, size: 14),
                    label: Text('ID: ${land.externalLoanId}', style: tt.labelSmall),
                  ),
                if (land.protectionFeeAmount > 0)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.verified_user_outlined, size: 14),
                    label: Text(
                      'Protection ${formatPeso(land.protectionFeeAmount)}${land.protectionFeeRate > 0 ? ' (${formatRate(land.protectionFeeRate)}/mo)' : ''}',
                      style: tt.labelSmall,
                    ),
                  ),
                if (land.penaltiesAmount > 0)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    avatar: Icon(Icons.warning_amber_outlined, size: 14, color: cs.error),
                    label: Text(
                      'Penalties ${formatPeso(land.penaltiesAmount)}',
                      style: tt.labelSmall?.copyWith(color: cs.error),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: Column(
              children: [
                _DetailMetricRow(
                  label: land.isSpayLater
                      ? 'Amount financed'
                      : land.isSavings
                          ? 'Goal target'
                          : 'Principal borrowed',
                  value: formatPeso(land.effectivePrincipal),
                ),
                if (land.isSpayLater && land.shippingFee > 0)
                  _DetailMetricRow(label: 'Shipping fee', value: '+${formatPeso(land.shippingFee)}'),
                if (land.isSpayLater && land.voucherDiscount > 0)
                  _DetailMetricRow(
                    label: 'Voucher / coins',
                    value: '-${formatPeso(land.voucherDiscount)}',
                    valueColor: cs.secondary,
                  ),
                if (!land.isSavings) ...[
                  _DetailMetricRow(
                    label: 'Term',
                    value: termLabel(land.termMonths, isSpayLater: land.isSpayLater),
                  ),
                  _DetailMetricRow(
                    label: land.monthlyDueOverride ? 'Monthly due (custom)' : 'Monthly due',
                    value: land.monthlyDue > 0 ? '${formatPeso(land.monthlyDue)} / mo' : '—',
                    valueColor: cs.primary,
                  ),
                  if (land.isZeroInterest)
                    _DetailMetricRow(label: 'Interest', value: '0% Promo', valueColor: cs.secondary)
                  else if (land.totalInterestAmount > 0 || land.interestRate > 0)
                    _DetailMetricRow(
                      label: 'Interest (${formatRate(land.interestRate)}/mo)',
                      value: '+${formatPeso(land.totalInterestAmount)}',
                    ),
                  if (land.processingFeeAmount > 0)
                    _DetailMetricRow(
                      label: land.processingFeeMode == 'deducted'
                          ? 'Upfront fee (${formatRate(land.processingFeeRate)}, deducted)'
                          : 'Processing fee (${formatRate(land.processingFeeRate)}, spread)',
                      value: formatPeso(land.processingFeeAmount),
                    ),
                  if (land.processingFeeMode == 'deducted' && land.processingFeeAmount > 0)
                    _DetailMetricRow(
                      label: 'Net cash received',
                      value: formatPeso(land.netDisbursed),
                      valueColor: cs.secondary,
                    ),
                  _DetailMetricRow(
                    label: 'Total payable',
                    value: formatPeso(land.totalAmount),
                  ),
                  _DetailMetricRow(
                    label: 'Installments paid',
                    value: '$paidCount / ${land.termMonths}',
                  ),
                  if (land.isSpayLater) ...[
                    _DetailMetricRow(
                      label: 'Billing due day',
                      value: '${formatOrdinalDay(land.billingDay)} of month',
                    ),
                    if (!land.isDone && land.computedStatementDate != null)
                      _DetailMetricRow(
                        label: 'Next statement ready',
                        value: formatMonthDayYear(land.computedStatementDate!),
                        valueColor: cs.tertiary,
                      ),
                  ],
                ] else if (land.isFlexibleSavings) ...[
                  _DetailMetricRow(label: 'Deposits', value: 'Save anytime', valueColor: cs.secondary),
                ] else ...[
                  _DetailMetricRow(
                    label: 'Target timeline',
                    value: termLabel(land.termMonths),
                  ),
                  if (land.monthlyDue > 0)
                    _DetailMetricRow(
                      label: 'Planned monthly deposit',
                      value: '${formatPeso(land.monthlyDue)} / mo',
                      valueColor: cs.secondary,
                    ),
                  _DetailMetricRow(
                    label: 'Target date',
                    value: formatMonthDayYear(land.dueDate),
                  ),
                ],
              ],
            ),
          ),
          if (!land.isSavings && schedule.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('Installment Schedule', style: tt.titleSmall),
            const SizedBox(height: 8),
            for (final row in visibleRows) ...[
              _ScheduleRowTile(row: row, isSpayLater: land.isSpayLater),
              if (row != visibleRows.last) const Divider(height: 12),
            ],
            if (schedule.length > 6) ...[
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: onToggleShowAll,
                  child: Text(
                    showAll
                        ? 'Show fewer'
                        : 'Show all ${schedule.length} installments',
                  ),
                ),
              ),
            ],
          ],
          if (land.isSpayLater) ...[
            const SizedBox(height: 8),
            Text(
              'Late payment fee reference: 2.5%–5%/mo on overdue amounts. Statements are issued 10 days before each due date.',
              style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

class _DetailMetricRow extends StatelessWidget {
  const _DetailMetricRow({required this.label, required this.value, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label, style: tt.bodySmall)),
          Text(value, style: LoanOwnerTheme.monoSm(context, color: valueColor)),
        ],
      ),
    );
  }
}

class _ScheduleRowTile extends StatelessWidget {
  const _ScheduleRowTile({required this.row, required this.isSpayLater});

  final InstallmentScheduleEntry row;
  final bool isSpayLater;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    final (String badgeText, Color bg, Color fg) = switch (row.status) {
      'paid' => ('Paid', cs.secondaryContainer, cs.onSecondaryContainer),
      'partial' => ('Partial', cs.tertiaryContainer.withValues(alpha: 0.2), cs.tertiary),
      'overdue' => ('Overdue', cs.errorContainer, cs.onErrorContainer),
      'next' => ('Next', cs.primaryContainer.withValues(alpha: 0.2), cs.primary),
      _ => ('Upcoming', cs.surfaceContainer, cs.onSurfaceVariant),
    };

    return Row(
      children: [
        SizedBox(
          width: 30,
          child: Text('#${row.index}', style: LoanOwnerTheme.monoSm(context, color: cs.onSurfaceVariant)),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(formatMonthDayYear(row.dueDateIso), style: tt.labelLarge),
              if (isSpayLater && row.statementDateIso != null)
                Text(
                  'Bill ready ${formatMonthDay(row.statementDateIso!)}',
                  style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              if (row.status == 'partial')
                Text(
                  '${formatPeso(row.paidAmount)} paid · ${formatPeso(row.remainingAmount)} left',
                  style: tt.labelSmall?.copyWith(color: cs.tertiary),
                ),
            ],
          ),
        ),
        Text(
          formatPeso(row.amount),
          style: LoanOwnerTheme.monoSm(
            context,
            color: row.isPaid ? cs.secondary : cs.onSurface,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
          ),
          child: Text(badgeText, style: tt.labelSmall?.copyWith(color: fg)),
        ),
      ],
    );
  }
}

class _LandDetailHeader extends StatelessWidget {
  const _LandDetailHeader({
    required this.land,
    required this.isDesktop,
    required this.onEdit,
    required this.onDelete,
  });

  final LandPlot land;
  final bool isDesktop;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final planet = land.effectivePlanetType;
    final destination = land.isOnPlanet ? planetDisplayName(planet) : 'Map';
    return OrchardPageHeader(
      title: land.name,
      icon: Icons.landscape_outlined,
      backLabel: 'Back to $destination',
      backRoute: land.isOnPlanet ? '/planets/$planet' : '/',
      subtitle: '${structureDisplayName(land.structureType)} · ${land.isDone ? 'Completed' : '${formatPeso(land.remainingAmount)} remaining'}',
      action: Row(mainAxisSize: MainAxisSize.min, children: [
        if (isDesktop)
          IconButton(tooltip: 'Edit land', onPressed: onEdit, icon: const Icon(Icons.edit_outlined)),
        PopupMenuButton<String>(
          tooltip: 'Land options',
          onSelected: (choice) => choice == 'edit' ? onEdit() : onDelete(),
          itemBuilder: (context) => [
            if (!isDesktop) const PopupMenuItem(value: 'edit', child: Text('Edit land')),
            PopupMenuItem(value: 'delete', child: Text('Delete land', style: TextStyle(color: Theme.of(context).colorScheme.error))),
          ],
        ),
      ]),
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
          Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            PlanTypeBadge(planType: land.planType, isZeroInterest: land.isZeroInterest),
            StageBadge(stage: land.stage, label: land.stageLabel),
            if (land.isOnPlanet)
              ActionChip(
                avatar: const Icon(Icons.public, size: 16),
                onPressed: () => context.go('/planets/${land.effectivePlanetType}'),
                label: Text(planetDisplayName(land.effectivePlanetType)),
              ),
          ]),
          if (land.isLoan && land.isOnPlanet) ...[
            const SizedBox(height: 10),
            LoanOwnerField(
              controller: LoanOwnerScope.of(context),
              editing: true,
              ownerId: land.soleLoanOwner?.caretakerId,
              shared: land.owners.length > 1,
              onSelected: (id) async {
                try {
                  await LoanOwnerScope.of(context).setLoanOwner(land.id, id);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Loan owner updated.')));
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(e is ApiException ? e.message : 'Unable to update the loan owner.'),
                    ));
                  }
                }
              },
            ),
          ] else if (land.owners.any((owner) => !owner.isSelf))
            Text('Shared with ${land.owners.where((owner) => !owner.isSelf).map((owner) => owner.name).join(', ')}', style: tt.bodySmall),
          FloatingLandIsland(
            structureType: land.structureType,
            stage: land.stage,
            owners: land.owners,
            height: land.isSpayLater ? 230 : 185,
            maxCaretakers: land.isSpayLater ? 6 : 4,
          ),
          const SizedBox(height: 12),
          OrchardProgressBar(
            value: land.progressPercent / 100,
            color: land.isDone || land.isSavings ? cs.secondary : cs.primary,
            height: 12,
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
                  '${formatPeso(land.paidAmount)} / ${formatPeso(land.totalAmount)} (${land.progressPercent}%)',
                  style: LoanOwnerTheme.monoMd(context),
                ),
                Text(
                  land.isSavings
                      ? land.isDone ? 'Goal reached' : land.isFlexibleSavings ? 'Save anytime' : 'Target ${land.dueDateLabel}'
                      : 'Due ${land.dueDateLabel}',
                  style: tt.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CoOwnerBreakdownCard extends StatelessWidget {
  const _CoOwnerBreakdownCard({
    required this.land,
    required this.onAddOwner,
    required this.onRemoveOwner,
  });

  final LandPlot land;
  final VoidCallback onAddOwner;
  final ValueChanged<LandOwnerShare> onRemoveOwner;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return OrchardCard(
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
                Text(land.soleLoanOwner == null ? 'Co-Owner Breakdown' : 'Owner progress', style: tt.titleLarge),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton.icon(
                      onPressed: onAddOwner,
                      icon: const Icon(Icons.person_add_outlined, size: 16),
                      label: const Text('Add'),
                    ),
                    TextButton.icon(
                      onPressed: () => context.go('/owners'),
                      icon: const Icon(Icons.group, size: 16),
                      label: const Text('Manage'),
                    ),
                  ],
                ),
              ],
            ),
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
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 8,
                          runSpacing: 2,
                          children: [
                            Text('${owner.name} (${owner.initials})', style: tt.titleSmall),
                            Text(
                              '${formatPeso(owner.paidAmount)} / ${formatPeso(owner.shareAmount)}',
                              style: LoanOwnerTheme.monoSm(context),
                            ),
                          ],
                        ),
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
                if (!owner.isSelf && land.owners.length > 1)
                  IconButton(
                    tooltip: 'Remove from land',
                    onPressed: () => onRemoveOwner(owner),
                    icon: Icon(Icons.close, size: 18, color: cs.onSurfaceVariant),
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
  const _ProductsBreakdownCard({
    required this.land,
    required this.ownerFilter,
    required this.onFilterChanged,
    required this.onAddProduct,
    required this.onScanBill,
    required this.onDeleteProduct,
  });

  final LandPlot land;
  final String? ownerFilter;
  final ValueChanged<String?> onFilterChanged;
  final VoidCallback onAddProduct;
  final VoidCallback onScanBill;
  final ValueChanged<LandProduct> onDeleteProduct;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final products = land.products;
    final ownerIdsInProducts = products
        .map((p) => p.caretakerId)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();
    final filterOwners = land.owners
        .where((o) => ownerIdsInProducts.contains(o.caretakerId))
        .toList();
    final filtered = ownerFilter == null
        ? products
        : products.where((p) => p.caretakerId == ownerFilter).toList();
    final filteredTotal = roundPesos(filtered.fold<double>(0.0, (s, p) => s + p.effectiveTotalAmount));
    final filteredMonthly = roundPesos(filtered.fold<double>(0.0, (s, p) => s + p.effectiveMonthlyDue));

    return OrchardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      land.isSpayLater ? 'Itemized Products & Orders' : 'Itemized Products',
                      style: tt.titleLarge,
                    ),
                    Text(
                      land.isSpayLater
                          ? 'Every order, Cash Advance & friend\'s item in your SPayLater Hub'
                          : 'Add items or a friend\'s borrow to auto-update the total',
                      style: tt.bodySmall,
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (!land.isSavings)
                      OutlinedButton.icon(
                        onPressed: onScanBill,
                        icon: const Icon(Icons.document_scanner_outlined, size: 15),
                        label: const Text('Scan Bill'),
                      ),
                    FilledButton.tonalIcon(
                      onPressed: onAddProduct,
                      icon: const Icon(Icons.add_shopping_cart, size: 16),
                      label: Text(land.isSpayLater ? 'Add Order' : 'Add Item'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (filterOwners.length > 1) ...[
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  OrchardFilterChip(
                    label: 'All (${products.length})',
                    selected: ownerFilter == null,
                    onTap: () => onFilterChanged(null),
                  ),
                  const SizedBox(width: 6),
                  for (final o in filterOwners) ...[
                    OrchardFilterChip(
                      label: o.isSelf ? 'You' : o.name,
                      selected: ownerFilter == o.caretakerId,
                      onTap: () => onFilterChanged(o.caretakerId),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLow,
                borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Text(
                products.isEmpty
                    ? 'No products itemized yet. Tap "${land.isSpayLater ? 'Add Order' : 'Add Item'}" to add a product (or a friend\'s item like a tablet) and auto-update totals.'
                    : 'No items assigned to this person yet.',
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            )
          else ...[
            for (final p in filtered) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  OwnerAvatarBubble(
                    initials: p.caretakerInitials,
                    tone: p.caretakerColorTone,
                    size: 32,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (!land.isSavings && p.effectiveTermMonths > 1)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                decoration: BoxDecoration(
                                  color: p.isCashAdvance
                                      ? cs.tertiaryContainer
                                      : cs.primaryContainer,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  p.installmentBracketTag,
                                  style: LoanOwnerTheme.monoSm(
                                    context,
                                    color: p.isCashAdvance
                                        ? cs.onTertiaryContainer
                                        : cs.onPrimaryContainer,
                                  ),
                                ),
                              ),
                            Text(p.name, style: tt.titleSmall),
                          ],
                        ),
                        Text(
                          [
                            p.caretakerName,
                            if (p.isCashAdvance) 'Cash Advance',
                            if (p.shopName.isNotEmpty) p.shopName,
                            if (!land.isSavings)
                              '${p.remainingInstallments} mo${p.remainingInstallments == 1 ? '' : 's'} left',
                            if (!land.isSavings && p.effectiveMonthlyDue > 0)
                              '${formatPeso(p.effectiveMonthlyDue)}/mo',
                            if (p.isZeroInterest && land.isSpayLater) '0%',
                          ].join(' · '),
                          style: tt.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatPeso(p.effectiveTotalAmount),
                    style: LoanOwnerTheme.monoSm(context, color: cs.primary),
                  ),
                  IconButton(
                    tooltip: 'Remove item',
                    onPressed: () => onDeleteProduct(p),
                    icon: Icon(Icons.close, size: 17, color: cs.onSurfaceVariant),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              if (p != filtered.last) const Divider(height: 16),
            ],
            const Divider(height: 20),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    'Total (${filtered.length} ${filtered.length == 1 ? 'item' : 'items'})',
                    style: tt.titleSmall,
                  ),
                  Text(
                    land.isSavings || filteredMonthly <= 0
                        ? formatPeso(filteredTotal)
                        : '${formatPeso(filteredTotal)} (${formatPeso(filteredMonthly)}/mo)',
                    style: LoanOwnerTheme.monoMd(context, color: cs.primary),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PaymentHistoryCard extends StatelessWidget {
  const _PaymentHistoryCard({
    required this.payments,
    required this.onDelete,
  });

  final List<PaymentRecord> payments;
  final ValueChanged<PaymentRecord> onDelete;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return OrchardCard(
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
                  IconButton(
                    tooltip: 'Delete payment',
                    onPressed: () => onDelete(p),
                    icon: Icon(Icons.delete_outline, size: 18, color: cs.onSurfaceVariant),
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

class _EditLandDialog extends StatefulWidget {
  const _EditLandDialog({required this.land});

  final LandPlot land;

  @override
  State<_EditLandDialog> createState() => _EditLandDialogState();
}

class _EditLandDialogState extends State<_EditLandDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _purposeController;
  late final TextEditingController _shopController;
  late final TextEditingController _totalController;
  late final TextEditingController _monthlyController;
  late final TextEditingController _termController;
  late final TextEditingController _interestController;
  late String _structureType;
  late DateTime _dueDate;
  late bool _monthlySavings;
  bool get _flexibleSavings => widget.land.isSavings && !_monthlySavings;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final l = widget.land;
    _nameController = TextEditingController(text: l.name);
    _purposeController = TextEditingController(text: l.purpose);
    _shopController = TextEditingController(text: l.shopName);
    _totalController = TextEditingController(text: formatPesoInput(l.totalAmount));
    _monthlySavings = l.isSavings && !l.isFlexibleSavings;
    _monthlyController = TextEditingController(text: l.isFlexibleSavings ? '' : formatPesoInput(l.monthlyDue));
    _termController = TextEditingController(text: '${l.termMonths}');
    _interestController = TextEditingController(text: '${l.interestRate}');
    _structureType = l.structureType;
    _dueDate = InstallmentCalculator.parseDate(l.dueDate);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _purposeController.dispose();
    _shopController.dispose();
    _totalController.dispose();
    _monthlyController.dispose();
    _termController.dispose();
    _interestController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final total = parsePesos(_totalController.text);
    final monthly = _flexibleSavings ? 0.0 : parsePesos(_monthlyController.text);
    final term = (int.tryParse(_termController.text.trim()) ?? 1).clamp(1, 120);
    final rate = (double.tryParse(_interestController.text.trim()) ?? 0).clamp(0.0, 100.0);
    if (name.isEmpty || total <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Name and total amount above ₱0 are required.')),
      );
      return;
    }
    if (widget.land.isSavings && total < widget.land.paidAmount) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The goal cannot be less than the amount already saved.')),
      );
      return;
    }
    if (_monthlySavings && monthly <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a monthly target above ₱0 or choose Save anytime.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final controller = LoanOwnerScope.of(context);
      await controller.updateLand(
        widget.land.id,
        name: name,
        purpose: _purposeController.text.trim().isEmpty
            ? widget.land.purpose
            : _purposeController.text.trim(),
        shopName: widget.land.isSpayLater ? _shopController.text.trim() : null,
        structureType: _structureType,
        totalAmount: total,
        monthlyDue: monthly,
        monthlyDueOverride: widget.land.isSavings ? _monthlySavings : null,
        termMonths: term,
        interestRate: rate,
        dueDate: InstallmentCalculator.toIsoDate(_dueDate),
        billingDay: _dueDate.day,
      );
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Land updated.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is ApiException ? e.message : 'Unable to update land.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final dueIso = InstallmentCalculator.toIsoDate(_dueDate);

    return AlertDialog(
      title: const Text('Edit Land'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Name', style: tt.labelMedium),
              const SizedBox(height: 4),
              TextField(controller: _nameController),
              const SizedBox(height: 10),
              Text('Purpose', style: tt.labelMedium),
              const SizedBox(height: 4),
              TextField(controller: _purposeController),
              if (widget.land.isSpayLater) ...[
                const SizedBox(height: 10),
                Text('Shop / Store name', style: tt.labelMedium),
                const SizedBox(height: 4),
                TextField(controller: _shopController),
              ],
              const SizedBox(height: 10),
              if (widget.land.isSavings) ...[
                SavingsPaceSelector(
                  monthly: _monthlySavings,
                  onChanged: (monthly) => setState(() {
                    _monthlySavings = monthly;
                    if (monthly && _monthlyController.text.isEmpty) {
                      final remaining = parsePesos(_totalController.text) - widget.land.paidAmount;
                      final months = (int.tryParse(_termController.text) ?? 6).clamp(1, 120);
                      _monthlyController.text = formatPesoInput(roundPesos(math.max(0.01, remaining / months)));
                      if (_dueDate.isBefore(DateTime.now())) {
                        final now = DateTime.now();
                        _dueDate = InstallmentCalculator.addMonthsClamped(now, months, now.day);
                      }
                    }
                  }),
                ),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.land.isSavings ? 'Savings goal (₱)' : 'Total payable (₱)', style: tt.labelMedium),
                        const SizedBox(height: 4),
                        TextField(
                          controller: _totalController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        ),
                      ],
                    ),
                  ),
                  if (!_flexibleSavings) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.land.isSavings ? 'Monthly target (₱)' : 'Monthly due (₱)', style: tt.labelMedium),
                          const SizedBox(height: 4),
                          TextField(
                            controller: _monthlyController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              if (!_flexibleSavings) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.land.isSavings ? 'Timeline (months)' : 'Term (months)', style: tt.labelMedium),
                          const SizedBox(height: 4),
                          TextField(
                            controller: _termController,
                            keyboardType: TextInputType.number,
                          ),
                        ],
                      ),
                    ),
                    if (!widget.land.isSavings) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Interest (%/mo)', style: tt.labelMedium),
                            const SizedBox(height: 4),
                            TextField(
                              controller: _interestController,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.land.isSavings ? 'Target ${formatMonthDayYear(dueIso)}' : 'Due date: ${formatMonthDayYear(dueIso)}',
                        style: LoanOwnerTheme.monoSm(context),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        final now = DateTime.now();
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _dueDate,
                          firstDate: DateTime(now.year - 5),
                          lastDate: DateTime(now.year + 30),
                        );
                        if (picked != null) {
                          setState(() => _dueDate = DateTime(picked.year, picked.month, picked.day));
                        }
                      },
                      icon: const Icon(Icons.calendar_today_outlined, size: 16),
                      label: const Text('Change'),
                    ),
                  ],
                ),
              ],
              if (!widget.land.isSpayLater) ...[
                const SizedBox(height: 10),
                Text('Land style', style: tt.labelMedium),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final s in const ['farm', 'house', 'hotel', 'orchard'])
                      OrchardFilterChip(
                        label: structureDisplayName(s).replaceAll(' Plot', ''),
                        selected: _structureType == s,
                        onTap: () => setState(() => _structureType = s),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving...' : 'Save Changes'),
        ),
      ],
    );
  }
}
