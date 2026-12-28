import 'package:flutter/material.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../data/services/cloudflare_api_client.dart';
import '../../../domain/models/models.dart';
import '../theme/loanowner_theme.dart';
import '../utils/formatters.dart';
import 'all_paid_button.dart';
import 'tactile_components.dart';

/// Shopee `My Bills`-inspired monthly bills tracker for SPayLater & itemized loans.
/// Displays Unpaid (Overdue + Upcoming) and Paid monthly statements with exact centavos,
/// stepping down automatically as `[k/n]` installment items finish.
class MonthlyBillsCard extends StatefulWidget {
  const MonthlyBillsCard({
    super.key,
    required this.land,
    required this.onScanBill,
    required this.onAddManualBill,
  });

  final LandPlot land;
  final VoidCallback onScanBill;
  final VoidCallback onAddManualBill;

  @override
  State<MonthlyBillsCard> createState() => _MonthlyBillsCardState();
}

class _MonthlyBillsCardState extends State<MonthlyBillsCard> {
  bool _showPaidTab = false;
  bool _showAllUpcoming = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final bills = widget.land.bills;
    final unpaidBills = bills.where((b) => !b.isPaid).toList();
    final paidBills = bills.where((b) => b.isPaid).toList();
    final overdueBills = unpaidBills.where((b) => b.isOverdue).toList();
    final upcomingBills = unpaidBills.where((b) => !b.isOverdue).toList();
    final visibleUpcoming = _showAllUpcoming ? upcomingBills : upcomingBills.take(6).toList();
    final totalUnpaid = roundPesos(
      unpaidBills.fold<double>(0.0, (s, b) => s + b.remainingAmount),
    );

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
                      widget.land.isPayLater ? 'My Bills' : 'Monthly Repayment Details',
                      style: tt.titleLarge,
                    ),
                    Text(
                      unpaidBills.isEmpty
                          ? 'All monthly bills settled!'
                          : '${unpaidBills.length} unpaid · ${formatPeso(totalUnpaid, alwaysShowCentavos: true)} remaining',
                      style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      onPressed: widget.onAddManualBill,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.add, size: 15),
                      label: const Text('Add Bill'),
                    ),
                    if (widget.land.supportsBillScan) FilledButton.tonalIcon(
                      onPressed: widget.onScanBill,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.document_scanner_outlined, size: 15),
                      label: const Text('Scan Bill'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Unpaid | Paid tabs
          Row(
            children: [
              Expanded(
                child: _BillTabButton(
                  label: 'Unpaid (${unpaidBills.length})',
                  selected: !_showPaidTab,
                  onTap: () => setState(() => _showPaidTab = false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _BillTabButton(
                  label: 'Paid (${paidBills.length})',
                  selected: _showPaidTab,
                  onTap: () => setState(() => _showPaidTab = true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (!_showPaidTab) ...[
            if (unpaidBills.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text(
                    'No unpaid monthly bills. Add a bill to update your schedule.',
                    textAlign: TextAlign.center,
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
              )
            else ...[
              if (overdueBills.isNotEmpty) ...[
                Text(
                  'Current / Overdue Bills',
                  style: tt.labelLarge?.copyWith(color: cs.error),
                ),
                const SizedBox(height: 8),
                for (final bill in overdueBills) ...[
                  _MonthlyBillTile(
                    bill: bill,
                    onTap: () => showMonthlyBillDetailSheet(context, widget.land, bill),
                  ),
                  const SizedBox(height: 8),
                ],
                if (upcomingBills.isNotEmpty) const SizedBox(height: 6),
              ],
              if (upcomingBills.isNotEmpty) ...[
                Text(
                  'Upcoming Bills',
                  style: tt.labelLarge?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 8),
                for (final bill in visibleUpcoming) ...[
                  _MonthlyBillTile(
                    bill: bill,
                    onTap: () => showMonthlyBillDetailSheet(context, widget.land, bill),
                  ),
                  const SizedBox(height: 8),
                ],
                if (upcomingBills.length > 6)
                  Center(
                    child: TextButton(
                      onPressed: () => setState(() => _showAllUpcoming = !_showAllUpcoming),
                      child: Text(
                        _showAllUpcoming
                            ? 'Show fewer months'
                            : 'Show all ${upcomingBills.length} upcoming bills',
                      ),
                    ),
                  ),
              ],
            ],
          ] else ...[
            if (paidBills.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text(
                    'No monthly bills marked paid yet.',
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
              )
            else
              for (final bill in paidBills) ...[
                _MonthlyBillTile(
                  bill: bill,
                  onTap: () => showMonthlyBillDetailSheet(context, widget.land, bill),
                ),
                const SizedBox(height: 8),
              ],
          ],
        ],
      ),
    );
  }
}

class _BillTabButton extends StatelessWidget {
  const _BillTabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? cs.primaryContainer : cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
          border: Border.all(color: selected ? cs.primary : cs.outlineVariant),
        ),
        child: Center(
          child: Text(
            label,
            style: tt.labelLarge?.copyWith(
              color: selected ? cs.onPrimaryContainer : cs.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthlyBillTile extends StatelessWidget {
  const _MonthlyBillTile({required this.bill, required this.onTap});

  final MonthlyBill bill;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    final (String badgeText, Color badgeBg, Color badgeFg) = switch (bill.status) {
      'overdue' => ('Overdue', cs.error, cs.onError),
      'paid' => ('Paid', cs.secondaryContainer, cs.onSecondaryContainer),
      'partial' => ('Partial', cs.tertiaryContainer, cs.onTertiaryContainer),
      _ => ('Unpaid', cs.surfaceContainerHigh, cs.onSurfaceVariant),
    };

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: bill.isOverdue
              ? cs.errorContainer.withValues(alpha: 0.25)
              : cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
          border: Border.all(
            color: bill.isOverdue ? cs.error.withValues(alpha: 0.45) : cs.outlineVariant,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(bill.monthLabel, style: tt.titleMedium),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          badgeText,
                          style: tt.labelSmall?.copyWith(color: badgeFg, fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (bill.items.isNotEmpty)
                        Text(
                          '${bill.items.length} items',
                          style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Due Date ${bill.dueDateLabel}'
                    '${bill.cycleLabel.isNotEmpty ? ' · ${bill.cycleLabel}' : ''}',
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  if (bill.status == 'partial')
                    Text(
                      '${formatPeso(bill.paidAmount, alwaysShowCentavos: true)} paid · '
                      '${formatPeso(bill.remainingAmount, alwaysShowCentavos: true)} left',
                      style: tt.labelSmall?.copyWith(color: cs.tertiary),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatPeso(
                    bill.isPaid ? bill.billAmount : bill.remainingAmount,
                    alwaysShowCentavos: true,
                  ),
                  style: LoanOwnerTheme.monoMd(
                    context,
                    color: bill.isOverdue
                        ? cs.error
                        : bill.isPaid
                            ? cs.secondary
                            : cs.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Icon(Icons.chevron_right, size: 18, color: cs.onSurfaceVariant),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens a Shopee `Bill Details`-style sheet for a single monthly bill showing all `[k/n]`
/// installment items due in that month, per-owner subtotals, and a 1-tap Pay This Bill action.
Future<void> showMonthlyBillDetailSheet(
  BuildContext context,
  LandPlot land,
  MonthlyBill bill,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surfaceContainerLowest,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(LoanOwnerRadius.xl)),
    ),
    builder: (ctx) => _MonthlyBillDetailSheet(land: land, bill: bill),
  );
}

class _MonthlyBillDetailSheet extends StatefulWidget {
  const _MonthlyBillDetailSheet({required this.land, required this.bill});

  final LandPlot land;
  final MonthlyBill bill;

  @override
  State<_MonthlyBillDetailSheet> createState() => _MonthlyBillDetailSheetState();
}

class _MonthlyBillDetailSheetState extends State<_MonthlyBillDetailSheet> {
  late String _method;
  String? _payerId;
  bool _paying = false;

  @override
  void initState() {
    super.initState();
    _method = widget.land.defaultPaymentMethod;
    _payerId = widget.land.defaultPayerId;
  }

  Future<void> _payThisBill(LoanOwnerController controller) async {
    setState(() => _paying = true);
    try {
      final (updated, xp, upgraded) = await controller.logPayment(
        landId: widget.land.id,
        caretakerId: _payerId,
        amount: widget.bill.remainingAmount,
        method: _method,
        referenceNote: '${widget.bill.monthLabel} Bill',
        billMonth: widget.bill.billMonth,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            upgraded
                ? 'Paid ${widget.bill.monthLabel} Bill (${formatPeso(widget.bill.remainingAmount, alwaysShowCentavos: true)})! +$xp XP · Stage ${updated.stage}!'
                : 'Paid ${widget.bill.monthLabel} Bill (${formatPeso(widget.bill.remainingAmount, alwaysShowCentavos: true)})! +$xp XP.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is ApiException ? e.message : 'Unable to pay bill right now.')),
      );
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  Future<void> _deleteManualBill(LoanOwnerController controller) async {
    try {
      await controller.deleteMonthlyBill(widget.land.id, widget.bill.id);
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Removed manual ${widget.bill.monthLabel} bill entry.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is ApiException ? e.message : 'Unable to remove bill.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final bill = widget.bill;

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        builder: (context, scrollController) => Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: cs.outlineVariant,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('${bill.monthLabel} Bill Details', style: tt.headlineSmall),
                      ),
                      if (!bill.isProjectedOnly && !bill.isPaid)
                        IconButton(
                          tooltip: 'Delete manual bill',
                          onPressed: () => _deleteManualBill(controller),
                          icon: Icon(Icons.delete_outline, color: cs.error, size: 20),
                        ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Hero bill summary matching Shopee Bill Details top card
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: bill.isOverdue
                          ? cs.errorContainer.withValues(alpha: 0.3)
                          : cs.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
                      border: Border.all(
                        color: bill.isOverdue ? cs.error.withValues(alpha: 0.4) : cs.outlineVariant,
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          bill.isPaid ? 'Paid Amount' : 'Unpaid Amount',
                          style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          formatPeso(
                            bill.isPaid ? bill.billAmount : bill.remainingAmount,
                            alwaysShowCentavos: true,
                          ),
                          style: LoanOwnerTheme.monoMd(
                            context,
                            color: bill.isOverdue
                                ? cs.error
                                : bill.isPaid
                                    ? cs.secondary
                                    : cs.onSurface,
                          ).copyWith(fontSize: 28, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Due Date ${bill.dueDateLabel}'
                          '${bill.cycleLabel.isNotEmpty ? ' · Cycle ${bill.cycleLabel}' : ''}',
                          style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),

                  // Per-Owner subtotals for this specific month
                  if (bill.ownerSubtotals.length > 1) ...[
                    const SizedBox(height: 16),
                    Text('Who Owes What (${bill.monthLabel})', style: tt.titleSmall),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final sub in bill.ownerSubtotals)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                              border: Border.all(color: cs.outlineVariant),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                OwnerAvatarBubble(
                                  initials: sub.caretakerInitials,
                                  tone: sub.caretakerColorTone,
                                  size: 24,
                                ),
                                const SizedBox(width: 8),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(sub.caretakerName, style: tt.labelMedium),
                                    Text(
                                      formatPeso(sub.amount, alwaysShowCentavos: true),
                                      style: LoanOwnerTheme.monoSm(context, color: cs.primary),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],

                  // Installment line items due in this month
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text('Installments (${bill.items.length} items)', style: tt.titleSmall),
                      if (bill.cycleLabel.isNotEmpty)
                        Text(
                          bill.cycleLabel,
                          style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (bill.items.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                      ),
                      child: Text(
                        'Carry-over or manual monthly bill (no individual item rows attached). Use "Scan Bill" with this month\'s Bill Details screenshot to break down items.',
                        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    )
                  else
                    for (final item in bill.items) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                          border: Border.all(color: cs.outlineVariant),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: item.isCashAdvance
                                    ? cs.tertiaryContainer
                                    : cs.primaryContainer,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                item.bracketTag,
                                style: LoanOwnerTheme.monoSm(
                                  context,
                                  color: item.isCashAdvance
                                      ? cs.onTertiaryContainer
                                      : cs.onPrimaryContainer,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(item.name, style: tt.bodyMedium),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${item.caretakerName}${item.isCashAdvance ? ' · Cash Advance / SLoan' : ''}',
                                    style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              formatPeso(item.monthlyAmount, alwaysShowCentavos: true),
                              style: LoanOwnerTheme.monoSm(context),
                            ),
                          ],
                        ),
                      ),
                    ],

                  // 1-tap Pay This Bill controls
                  if (!bill.isPaid && bill.remainingAmount > 0.009) ...[
                    const SizedBox(height: 16),
                    const Divider(),
                    const SizedBox(height: 10),
                    Text('Payment Method', style: tt.labelLarge),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final m in const ['ShopeePay', 'GCash', 'Maya', 'Bank Transfer', 'Cash'])
                          OrchardFilterChip(
                            label: m,
                            selected: _method == m,
                            onTap: () => setState(() => _method = m),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: _paying ? null : () => _payThisBill(controller),
                      icon: _paying
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.payments_outlined, size: 18),
                      label: Text(
                        _paying
                            ? 'Logging payment...'
                            : 'Pay ${bill.monthLabel} Bill (${formatPeso(bill.remainingAmount, alwaysShowCentavos: true)})',
                      ),
                    ),
                    if (widget.land.isPayLater && widget.land.owners.length > 1 &&
                        widget.land.bills.where((b) => !b.isPaid).firstOrNull?.billMonth == bill.billMonth)
                      AllPaidButton(
                        land: widget.land,
                        method: _method,
                        enabled: !_paying,
                        onSaved: (_) => Navigator.pop(context),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dialog for manually adding or overriding a monthly / overdue bill (e.g., Nov Overdue ₱6,551.74).
Future<void> showAddMonthlyBillDialog(BuildContext context, LandPlot land) {
  return showDialog<void>(
    context: context,
    builder: (_) => _AddMonthlyBillDialog(land: land),
  );
}

class _AddMonthlyBillDialog extends StatefulWidget {
  const _AddMonthlyBillDialog({required this.land});

  final LandPlot land;

  @override
  State<_AddMonthlyBillDialog> createState() => _AddMonthlyBillDialogState();
}

class _AddMonthlyBillDialogState extends State<_AddMonthlyBillDialog> {
  final _amountController = TextEditingController();
  final _cycleController = TextEditingController();
  final _noteController = TextEditingController();
  late DateTime _dueDate;
  String _status = 'unpaid';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _dueDate = InstallmentCalculator.addMonthsClamped(now, 0, widget.land.billingDay);
    if (widget.land.isSpayLater) {
      _cycleController.text =
          InstallmentCalculator.defaultCycleLabelForDueDate(InstallmentCalculator.toIsoDate(_dueDate));
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _cycleController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime(2024),
      lastDate: DateTime(2035),
    );
    if (picked == null) return;
    setState(() {
      _dueDate = picked;
      final iso = InstallmentCalculator.toIsoDate(picked);
      if (widget.land.isSpayLater) {
        _cycleController.text = InstallmentCalculator.defaultCycleLabelForDueDate(iso);
      }
      final today = DateTime.now();
      if (picked.isBefore(DateTime(today.year, today.month, today.day))) {
        _status = 'overdue';
      }
    });
  }

  Future<void> _save(LoanOwnerController controller) async {
    final amount = parsePesos(_amountController.text);
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a bill amount above ₱0.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final dueIso = InstallmentCalculator.toIsoDate(_dueDate);
      final bm = InstallmentCalculator.billMonthFromDueDate(
        dueIso,
        isSpayLater: widget.land.isSpayLater,
      );
      await controller.upsertMonthlyBill(
        widget.land.id,
        MonthlyBill(
          id: '',
          billMonth: bm,
          monthLabel: InstallmentCalculator.formatBillMonthLabel(bm),
          cycleLabel: _cycleController.text.trim(),
          dueDate: dueIso,
          dueDateLabel: InstallmentCalculator.formatShortDateWithYear(dueIso),
          billAmount: amount,
          paidAmount: _status == 'paid' ? amount : 0,
          remainingAmount: _status == 'paid' ? 0 : amount,
          status: _status,
          isManualOverride: true,
          note: _noteController.text.trim(),
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Saved ${InstallmentCalculator.formatBillMonthLabel(bm)} bill (${formatPeso(amount, alwaysShowCentavos: true)}).',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is ApiException ? e.message : 'Unable to save monthly bill.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final tt = Theme.of(context).textTheme;
    final dueIso = InstallmentCalculator.toIsoDate(_dueDate);
    final bm = InstallmentCalculator.billMonthFromDueDate(
      dueIso,
      isSpayLater: widget.land.isSpayLater,
    );

    return AlertDialog(
      title: const Text('Add / Update Monthly Bill'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Great for recording an existing Overdue bill (e.g. Nov ₱6,551.74) or exact statement total.',
              style: tt.bodySmall,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickDueDate,
              icon: const Icon(Icons.calendar_today, size: 16),
              label: Text(
                '${InstallmentCalculator.formatBillMonthLabel(bm)} · Due ${InstallmentCalculator.formatShortDateWithYear(dueIso)}',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: LoanOwnerTheme.monoMd(context),
              decoration: const InputDecoration(
                labelText: 'Bill Amount (exact centavos)',
                prefixText: '₱ ',
                hintText: '6551.74',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _cycleController,
              decoration: const InputDecoration(
                labelText: 'Billing Cycle (optional)',
                hintText: '05 Dec - 04 Jan',
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final s in const [('overdue', 'Overdue'), ('unpaid', 'Unpaid'), ('paid', 'Paid')])
                  OrchardFilterChip(
                    label: s.$2,
                    selected: _status == s.$1,
                    onTap: () => setState(() => _status = s.$1),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _noteController,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'e.g. Previous month carry-over',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : () => _save(controller),
          child: Text(_saving ? 'Saving...' : 'Save Bill'),
        ),
      ],
    );
  }
}
