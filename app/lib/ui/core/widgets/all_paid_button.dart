import 'package:flutter/material.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../data/services/cloudflare_api_client.dart';
import '../../../domain/models/models.dart';
import '../utils/formatters.dart';

/// Settles the first unpaid statement, regardless of the individual payment
/// amount typed into the surrounding form.
class AllPaidButton extends StatelessWidget {
  const AllPaidButton({
    super.key,
    required this.land,
    required this.method,
    required this.onSaved,
    this.enabled = true,
    this.note = '',
  });

  final LandPlot land;
  final String method;
  final String note;
  final bool enabled;
  final ValueChanged<LandPlot> onSaved;

  @override
  Widget build(BuildContext context) {
    final bill = land.bills.where((b) => !b.isPaid && b.remainingAmount > 0).firstOrNull;
    if (!land.isSpayLater || land.isDone || bill == null) return const SizedBox.shrink();
    return OutlinedButton.icon(
      icon: const Icon(Icons.done_all, size: 18),
      label: const Text('All paid'),
      onPressed: !enabled
          ? null
          : () async {
              final controller = LoanOwnerScope.of(context);
              final updated = await showDialog<LandPlot>(
                context: context,
                barrierDismissible: false,
                builder: (_) =>
                    _BillReview(controller: controller, land: land, bill: bill, method: method, note: note),
              );
              if (updated == null || !context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    '${bill.monthLabel} paid · ${formatPeso(bill.remainingAmount, alwaysShowCentavos: true)} recorded.',
                  ),
                ),
              );
              onSaved(updated);
            },
    );
  }
}

class _BillReview extends StatefulWidget {
  const _BillReview({
    required this.controller,
    required this.land,
    required this.bill,
    required this.method,
    required this.note,
  });
  final LoanOwnerController controller;
  final LandPlot land;
  final MonthlyBill bill;
  final String method;
  final String note;

  @override
  State<_BillReview> createState() => _BillReviewState();
}

class _BillReviewState extends State<_BillReview> {
  Map<String, double>? _shares;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final shares = await widget.controller.spayLaterShares(widget.land, widget.bill);
      if (mounted) setState(() => _shares = shares);
    } catch (e) {
      _showFailure(e);
    }
  }

  void _showFailure(Object e) {
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = e is StateError
          ? e.message
          : e is ApiException
          ? e.message
          : 'Refresh the bill and try again.';
    });
  }

  Future<void> _submit() async {
    if (_saving || _shares == null) return;
    setState(() => _saving = true);
    try {
      final (updated, _, _) = await widget.controller.logPayment(
        landId: widget.land.id,
        amount: widget.bill.remainingAmount,
        method: widget.method,
        referenceNote: widget.note,
        billMonth: widget.bill.billMonth,
        ownerPayments: _shares,
      );
      if (mounted) Navigator.of(context).pop(updated);
    } catch (e) {
      _showFailure(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bill = widget.bill;
    final tt = Theme.of(context).textTheme;
    String money(double n) => formatPeso(n, alwaysShowCentavos: true);
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        scrollable: true,
        title: Text('${bill.monthLabel} bill'),
        content: SizedBox(
          width: 360,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Record each unpaid share via ${widget.method}. Future installments stay unchanged.'),
              const SizedBox(height: 14),
              if (_error != null)
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))
              else if (_shares == null)
                const LinearProgressIndicator()
              else ...[
                for (final owner in widget.land.owners)
                  if (_shares![owner.caretakerId] case final amount?)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          Expanded(child: Text(owner.isSelf ? 'You' : owner.name)),
                          const SizedBox(width: 8),
                          Text(money(amount), style: tt.titleSmall),
                        ],
                      ),
                    ),
                const Divider(height: 22),
                Text('Total · ${money(bill.remainingAmount)}', style: tt.titleMedium),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: _shares == null || _saving || _error != null ? null : _submit,
            child: Text(_saving ? 'Recording…' : 'Confirm all paid'),
          ),
        ],
      ),
    );
  }
}
