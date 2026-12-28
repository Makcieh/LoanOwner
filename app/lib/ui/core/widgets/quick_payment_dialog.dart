import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../data/services/cloudflare_api_client.dart';
import '../../../domain/models/models.dart';
import '../theme/loanowner_theme.dart';
import '../utils/formatters.dart';
import 'all_paid_button.dart';
import 'tactile_components.dart';

Future<void> showQuickPaymentDialog(BuildContext context, LandPlot land) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _QuickPaymentDialog(land: land),
  );
}

class _QuickPaymentDialog extends StatefulWidget {
  const _QuickPaymentDialog({required this.land});

  final LandPlot land;

  @override
  State<_QuickPaymentDialog> createState() => _QuickPaymentDialogState();
}

class _QuickPaymentDialogState extends State<_QuickPaymentDialog> {
  late final TextEditingController _amountController;
  late String _selectedMethod;
  String? _selectedPayerId;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _selectedMethod = widget.land.isSpayLater ? 'ShopeePay' : 'GCash';
    _selectedPayerId = widget.land.defaultPayerId;
    final defaultAmt = widget.land.nextInstallmentDue;
    _amountController = TextEditingController(
      text: defaultAmt > 0 ? formatPesoInput(defaultAmt) : '',
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  double get _enteredAmount => parsePesos(_amountController.text);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final controller = LoanOwnerScope.of(context);
    final projectedPaid = roundPesos(
      (widget.land.paidAmount + _enteredAmount).clamp(0.0, widget.land.totalAmount),
    );
    final projectedStage = StageSnapshot.compute(projectedPaid, widget.land.totalAmount);

    return Dialog(
      backgroundColor: cs.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LoanOwnerRadius.xl),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.land.isSavings ? 'Add Deposit' : 'Add Payment', style: tt.headlineSmall),
                        const SizedBox(height: 2),
                        Text(
                          '${widget.land.name} · ${formatPeso(widget.land.paidAmount)} / ${formatPeso(widget.land.totalAmount)} (${widget.land.progressPercent}%)',
                          style: LoanOwnerTheme.monoSm(context, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(widget.land.isSavings ? 'Deposit amount' : 'Payment Amount', style: tt.titleSmall),
              const SizedBox(height: 8),
              TextField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: LoanOwnerTheme.monoMd(context),
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  prefixText: '₱ ',
                  hintText: '5746.99',
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (widget.land.overdueAmount > 0)
                    OrchardFilterChip(
                      label: 'Overdue (${formatPeso(widget.land.overdueAmount)})',
                      selected: _enteredAmount == widget.land.overdueAmount,
                      onTap: () => setState(
                        () => _amountController.text = formatPesoInput(widget.land.overdueAmount),
                      ),
                    ),
                  if (widget.land.monthlyDue > 0 &&
                      widget.land.nextInstallmentDue < widget.land.remainingAmount)
                    OrchardFilterChip(
                      label: widget.land.isSavings ? 'Monthly target (${formatPeso(widget.land.nextInstallmentDue)})' : 'Next Due (${formatPeso(widget.land.nextInstallmentDue)})',
                      selected: _enteredAmount == widget.land.nextInstallmentDue,
                      onTap: () => setState(
                        () => _amountController.text =
                            formatPesoInput(widget.land.nextInstallmentDue),
                      ),
                    ),
                  for (final preset in const [1000.0, 2500.0, 5000.0])
                    OrchardFilterChip(
                      label: formatPeso(preset),
                      selected: _enteredAmount == preset,
                      onTap: () => setState(() => _amountController.text = formatPesoInput(preset)),
                    ),
                  OrchardFilterChip(
                    label: widget.land.isSavings ? 'Complete goal' : 'Pay Full Remaining',
                    selected: _enteredAmount == widget.land.remainingAmount &&
                        widget.land.remainingAmount > 0,
                    onTap: () => setState(
                      () => _amountController.text = formatPesoInput(widget.land.remainingAmount),
                    ),
                  ),
                ],
              ),
              if (widget.land.owners.length > 1 || widget.land.isSpayLater) ...[
                const SizedBox(height: 12),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  children: [
                    Text(widget.land.isSavings ? 'Who deposited?' : 'Who paid?', style: tt.labelMedium),
                    if (widget.land.isSpayLater) AllPaidButton(
                      land: widget.land,
                      method: _selectedMethod,
                      enabled: !_submitting,
                      onSaved: (_) => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final o in widget.land.owners) ...[
                        OrchardFilterChip(
                          label: o.isSelf ? 'You (${o.initials})' : o.name,
                          selected: _selectedPayerId == o.caretakerId,
                          onTap: () => setState(() {
                            _selectedPayerId = o.caretakerId;
                            final ownerLeft = roundPesos(math.max(0.0, o.shareAmount - o.paidAmount));
                            if (!widget.land.isSavings && !o.isSelf && ownerLeft > 0) {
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
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final method in const ['GCash', 'ShopeePay', 'Maya', 'Bank Transfer', 'Cash']) ...[
                      OrchardFilterChip(
                        label: method,
                        selected: _selectedMethod == method,
                        onTap: () => setState(() => _selectedMethod = method),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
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
                          Text('Stages of the Land', style: tt.titleSmall),
                          Text(
                            'Stage ${widget.land.stage} → Stage ${projectedStage.stage}',
                            style: tt.labelMedium?.copyWith(color: cs.primary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (final row in const [
                      (1, 'Stage 1 · Poor', '0%'),
                      (2, 'Stage 2 · Developing', '1% – 49%'),
                      (3, 'Stage 3 · Growing', '50% – 99%'),
                      (4, 'Stage 4 · Done', '100%'),
                    ])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              row.$2,
                              style: tt.bodySmall?.copyWith(
                                fontWeight: projectedStage.stage == row.$1
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                                color: projectedStage.stage == row.$1
                                    ? cs.primary
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              row.$3,
                              style: LoanOwnerTheme.monoSm(
                                context,
                                color: projectedStage.stage == row.$1
                                    ? cs.primary
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    context.go('/pay?landId=${widget.land.id}');
                  },
                  icon: const Icon(Icons.receipt_long, size: 16),
                  label: Text(widget.land.isSavings ? 'Open full deposit form' : 'Open full Log Payment form'),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: _submitting ? null : () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: _submitting || _enteredAmount <= 0 || widget.land.isDone
                        ? null
                        : () async {
                            setState(() => _submitting = true);
                            try {
                              final (updated, xp, upgraded) = await controller.logPayment(
                                landId: widget.land.id,
                                caretakerId: _selectedPayerId,
                                amount: _enteredAmount,
                                method: _selectedMethod,
                              );
                              if (!context.mounted) return;
                              Navigator.of(context).pop();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    upgraded
                                        ? '${widget.land.isSavings ? 'Deposit' : 'Payment'} logged! +$xp XP & ${updated.name} evolved to Stage ${updated.stage}!'
                                        : '${widget.land.isSavings ? 'Deposit' : 'Payment'} logged! Earned +$xp XP.',
                                  ),
                                ),
                              );
                            } catch (e) {
                              if (!context.mounted) return;
                              final msg = e is ApiException
                                  ? e.message
                                  : e is StateError
                                      ? e.message
                                      : 'Unable to log payment right now.';
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(msg)),
                              );
                            } finally {
                              if (mounted) setState(() => _submitting = false);
                            }
                          },
                    child: Text(widget.land.isSavings ? 'Confirm Deposit' : 'Confirm Payment'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
