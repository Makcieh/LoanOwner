import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../data/services/cloudflare_api_client.dart';
import '../../../domain/models/models.dart';
import '../theme/loanowner_theme.dart';
import '../utils/formatters.dart';
import 'bill_screenshot_import_dialog.dart';
import 'tactile_components.dart';

Future<bool> showAddProductDialog(BuildContext context, LandPlot land) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _AddProductDialog(land: land),
  );
  return result == true;
}

class _AddProductDialog extends StatefulWidget {
  const _AddProductDialog({required this.land});

  final LandPlot land;

  @override
  State<_AddProductDialog> createState() => _AddProductDialogState();
}

class _AddProductDialogState extends State<_AddProductDialog> {
  final _nameController = TextEditingController();
  final _qtyController = TextEditingController(text: '1');
  final _priceController = TextEditingController();
  final _shopController = TextEditingController();
  final _shippingController = TextEditingController();
  final _voucherController = TextEditingController();
  late final TextEditingController _interestController;
  final _feeController = TextEditingController(text: '0');
  final _monthlyController = TextEditingController();
  final _customTermController = TextEditingController();
  final _currentInstallmentController = TextEditingController(text: '1');
  final _newPersonNameController = TextEditingController();

  String? _selectedCaretakerId;
  String _itemType = 'product';
  bool _showNewPersonRow = false;
  String _newPersonRole = 'Friend';
  bool _invitingPerson = false;

  late int _termMonths;
  bool _useCustomTerm = false;
  late bool _isZeroInterest;
  bool _monthlyOverride = false;
  late DateTime _dueDate;
  bool _submitting = false;

  bool get _isPayLater => widget.land.isPayLater;
  bool get _isSavings => widget.land.isSavings;

  @override
  void initState() {
    super.initState();
    _termMonths = _isPayLater ? 3 : 1;
    _isZeroInterest = _isPayLater ? widget.land.isZeroInterest : true;
    _interestController = TextEditingController(
      text: _isPayLater && !_isZeroInterest
          ? '${widget.land.interestRate > 0 ? widget.land.interestRate : widget.land.isSpayLater ? 3.95 : 0}'
          : '0',
    );
    _dueDate = widget.land.isSpayLater
        ? InstallmentCalculator.suggestFirstSpayLaterDueDate(widget.land.billingDay)
        : _isPayLater
            ? InstallmentCalculator.addMonthsClamped(DateTime.now(), 1, widget.land.billingDay)
            : InstallmentCalculator.parseDate(widget.land.dueDate);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _qtyController.dispose();
    _priceController.dispose();
    _shopController.dispose();
    _shippingController.dispose();
    _voucherController.dispose();
    _interestController.dispose();
    _feeController.dispose();
    _monthlyController.dispose();
    _customTermController.dispose();
    _currentInstallmentController.dispose();
    _newPersonNameController.dispose();
    super.dispose();
  }

  int _parseInt(TextEditingController c) =>
      int.tryParse(c.text.replaceAll(',', '').trim()) ?? 0;

  double _parseDouble(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '').trim()) ?? 0.0;

  int get _qty => _parseInt(_qtyController).clamp(1, 999);
  double get _unitPrice => parsePesos(_priceController.text);
  double get _subtotal => roundPesos(_unitPrice * _qty);
  double get _shipping => _isPayLater ? parsePesos(_shippingController.text) : 0.0;
  double get _voucher => _isPayLater ? parsePesos(_voucherController.text) : 0.0;
  double get _financed =>
      _isPayLater ? roundPesos(math.max(0.0, _subtotal + _shipping - _voucher)) : _subtotal;
  int get _effectiveTerm =>
      (_useCustomTerm ? _parseInt(_customTermController) : _termMonths).clamp(1, 120);
  int get _currentInstallment =>
      _parseInt(_currentInstallmentController).clamp(1, _effectiveTerm);
  int get _paidInstallments => math.max(0, _currentInstallment - 1);
  int get _remainingTerms => math.max(1, _effectiveTerm - _paidInstallments);
  double get _rate => (_isSavings || _isZeroInterest)
      ? 0.0
      : _parseDouble(_interestController).clamp(0.0, 100.0);
  double get _feeRate =>
      _isSavings ? 0.0 : _parseDouble(_feeController).clamp(0.0, 100.0);
  double? get _customMonthly {
    if (!_monthlyOverride) return null;
    final v = parsePesos(_monthlyController.text);
    return v > 0 ? v : null;
  }

  InstallmentCalculation get _calc => InstallmentCalculator.calculate(
        planType: widget.land.planType,
        principalAmount: _financed,
        termMonths: _remainingTerms,
        monthlyInterestRate: _rate,
        processingFeeRate: _feeRate,
        processingFeeMode: _feeRate > 0 ? 'added' : 'none',
        isZeroInterest: _isZeroInterest,
        customMonthlyDue: _customMonthly,
      );

  void _syncAutoMonthly() {
    if (_monthlyOverride) return;
    final m = _calc.monthlyDue;
    _monthlyController.text = m > 0 ? formatPesoInput(m) : '';
  }

  Future<void> _addNewPerson(LoanOwnerController controller) async {
    final name = _newPersonNameController.text.trim();
    if (name.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter at least 2 characters for the person\'s name.')),
      );
      return;
    }
    setState(() => _invitingPerson = true);
    try {
      final ct = await controller.inviteCaretaker(name, roleTitle: _newPersonRole);
      if (!mounted) return;
      setState(() {
        _selectedCaretakerId = ct.id;
        _newPersonNameController.clear();
        _showNewPersonRow = false;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is ApiException ? e.message : 'Unable to add person.')),
      );
    } finally {
      if (mounted) setState(() => _invitingPerson = false);
    }
  }

  Future<void> _submit(LoanOwnerController controller) async {
    final rawName = _nameController.text.trim();
    if (rawName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a product or item name.')),
      );
      return;
    }
    if (_calc.totalPayable <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a price or monthly installment above ₱0.')),
      );
      return;
    }

    final label = _qty > 1 ? '$rawName ×$_qty' : rawName;
    final calc = _calc;
    final selfId = controller.caretakers.where((c) => c.isSelf).firstOrNull?.id;
    final ownerId = _selectedCaretakerId ?? widget.land.soleLoanOwner?.caretakerId ?? selfId;
    final owner = controller.caretakers.where((c) => c.id == ownerId).firstOrNull;

    setState(() => _submitting = true);
    try {
      await controller.addProductToLand(
        widget.land.id,
        LandProduct(
          id: '',
          name: label,
          amount: _subtotal > 0 ? _subtotal : calc.totalPayable,
          caretakerId: ownerId,
          caretakerName: owner == null || owner.isSelf ? 'You' : owner.name,
          caretakerInitials: owner?.initials ?? 'YO',
          caretakerAvatarKey: owner?.avatarKey ?? 'farmer',
          caretakerColorTone: owner?.colorTone ?? 'primary',
          termMonths: _effectiveTerm,
          paidInstallments: _paidInstallments,
          itemType: _itemType,
          interestRate: calc.effectiveInterestRate,
          processingFeeRate: calc.processingFeeRate,
          isZeroInterest: _isZeroInterest || calc.effectiveInterestRate == 0,
          monthlyDue: calc.monthlyDue,
          totalAmount: calc.totalPayable,
          shopName: _isPayLater ? _shopController.text.trim() : '',
          shippingFee: _shipping,
          voucherDiscount: _voucher,
          dueDate: InstallmentCalculator.toIsoDate(_dueDate),
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Added $label (+${formatPeso(calc.totalPayable)}) for ${owner == null || owner.isSelf ? 'You' : owner.name}!',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiException
          ? e.message
          : e is StateError
              ? e.message
              : 'Unable to add item right now.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final self = controller.caretakers.where((c) => c.isSelf).firstOrNull;
    final activeOwnerId = _selectedCaretakerId ?? widget.land.soleLoanOwner?.caretakerId ?? self?.id;
    final calc = _calc;
    final dueIso = InstallmentCalculator.toIsoDate(_dueDate);
    final stmtIso = InstallmentCalculator.toIsoDate(
      InstallmentCalculator.subtractDays(_dueDate, kSpayLaterStatementOffsetDays),
    );
    final terms = _isPayLater
        ? const [1, 3, 6, 12]
        : _isSavings
            ? const [1, 3, 6, 12]
            : const [1, 3, 6, 9, 12];
    final projectedLandTotal = widget.land.totalAmount + calc.totalPayable;

    return Dialog(
      backgroundColor: cs.surfaceContainerLowest,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LoanOwnerRadius.xl),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isPayLater
                              ? 'Add ${widget.land.payLaterLabel} Order'
                              : _isSavings
                                  ? 'Add Savings Goal Item'
                                  : 'Add Product / Credit Share',
                          style: tt.headlineSmall,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Adds to ${widget.land.name} and updates the total & person\'s share automatically.',
                          style: tt.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              if (_isPayLater && widget.land.supportsBillScan) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop(false);
                      showBillScreenshotImportDialog(
                        context,
                        targetLand: widget.land,
                        initialProvider: widget.land.billScanProvider,
                      );
                    },
                    icon: const Icon(Icons.document_scanner_outlined, size: 16),
                    label: const Text('Import items from bill screenshots →'),
                  ),
                ),
              ],
              const SizedBox(height: 8),

              if (_isPayLater) ...[
                Text('Item type', style: tt.labelLarge),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    OrchardFilterChip(
                      label: 'Product Order',
                      selected: _itemType == 'product',
                      onTap: () => setState(() => _itemType = 'product'),
                    ),
                    OrchardFilterChip(
                      label: 'Cash Advance / SLoan',
                      selected: _itemType == 'cash_advance',
                      onTap: () => setState(() => _itemType = 'cash_advance'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],

              // Who is this item for?
              Text('Who is this for?', style: tt.labelLarge),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final ct in controller.caretakers)
                    OrchardFilterChip(
                      label: ct.isSelf ? 'You (${ct.initials})' : ct.name,
                      selected: activeOwnerId == ct.id,
                      onTap: () => setState(() => _selectedCaretakerId = ct.id),
                    ),
                  OrchardFilterChip(
                    label: '+ New Person',
                    icon: Icons.person_add_outlined,
                    selected: _showNewPersonRow,
                    onTap: () => setState(() => _showNewPersonRow = !_showNewPersonRow),
                  ),
                ],
              ),
              if (_showNewPersonRow) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _newPersonNameController,
                              onSubmitted: (_) => _addNewPerson(controller),
                              decoration: const InputDecoration(
                                isDense: true,
                                hintText: 'Friend\'s name (e.g. Carlo)',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.tonal(
                            onPressed: _invitingPerson ? null : () => _addNewPerson(controller),
                            child: Text(_invitingPerson ? '...' : 'Add'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final role in const ['Friend', 'Family', 'Co-owner', 'Co-borrower'])
                            OrchardFilterChip(
                              label: role,
                              selected: _newPersonRole == role,
                              onTap: () => setState(() => _newPersonRole = role),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),

              // Product Name, Qty & Unit Price
              Text('Product / item name', style: tt.labelLarge),
              const SizedBox(height: 6),
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  hintText: 'e.g. Samsung Galaxy Tab, Running Shoes',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  SizedBox(
                    width: 82,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Qty', style: tt.labelMedium),
                        const SizedBox(height: 4),
                        TextField(
                          controller: _qtyController,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          onChanged: (_) => setState(_syncAutoMonthly),
                          decoration: const InputDecoration(prefixText: '×', hintText: '1'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Unit price (₱)', style: tt.labelMedium),
                        const SizedBox(height: 4),
                        TextField(
                          controller: _priceController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: LoanOwnerTheme.monoMd(context),
                          onChanged: (_) => setState(_syncAutoMonthly),
                          decoration: const InputDecoration(prefixText: '₱ ', hintText: '1389.08'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              if (_isPayLater) ...[
                const SizedBox(height: 10),
                Text('Shop / Store (optional)', style: tt.labelMedium),
                const SizedBox(height: 4),
                TextField(
                  controller: _shopController,
                  decoration: const InputDecoration(hintText: 'e.g. Samsung Official Store'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Shipping (opt.)', style: tt.labelMedium),
                          const SizedBox(height: 4),
                          TextField(
                            controller: _shippingController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            onChanged: (_) => setState(_syncAutoMonthly),
                            decoration: const InputDecoration(prefixText: '₱ ', hintText: '0'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Voucher / coins', style: tt.labelMedium),
                          const SizedBox(height: 4),
                          TextField(
                            controller: _voucherController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            onChanged: (_) => setState(_syncAutoMonthly),
                            decoration: const InputDecoration(prefixText: '-₱ ', hintText: '0'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],

              if (!_isSavings) ...[
                const SizedBox(height: 14),
                if (_isPayLater) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text('0% Interest Promo', style: tt.labelLarge),
                      ),
                      Switch(
                        value: _isZeroInterest,
                        onChanged: (v) => setState(() {
                          _isZeroInterest = v;
                          _monthlyOverride = false;
                          _syncAutoMonthly();
                        }),
                      ),
                    ],
                  ),
                ],
                Text('Installment term for this item', style: tt.labelLarge),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final m in terms)
                      OrchardFilterChip(
                        label: widget.land.isSpayLater && m == 1 ? 'Next Month' : '${m}mo',
                        selected: !_useCustomTerm && _termMonths == m,
                        onTap: () => setState(() {
                          _useCustomTerm = false;
                          _termMonths = m;
                          _monthlyOverride = false;
                          _syncAutoMonthly();
                        }),
                      ),
                    OrchardFilterChip(
                      label: 'Custom',
                      selected: _useCustomTerm,
                      onTap: () => setState(() {
                        _useCustomTerm = !_useCustomTerm;
                        if (_useCustomTerm && _customTermController.text.isEmpty) {
                          _customTermController.text = '$_termMonths';
                        }
                        _syncAutoMonthly();
                      }),
                    ),
                  ],
                ),
                if (_useCustomTerm) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _customTermController,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(_syncAutoMonthly),
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Months',
                      suffixText: 'mos',
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    SizedBox(
                      width: 112,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Current [k/$_effectiveTerm]', style: tt.labelMedium),
                          const SizedBox(height: 4),
                          TextField(
                            controller: _currentInstallmentController,
                            keyboardType: TextInputType.number,
                            style: LoanOwnerTheme.monoSm(context),
                            onChanged: (_) => setState(_syncAutoMonthly),
                            decoration: InputDecoration(
                              hintText: '1',
                              suffixText: '/$_effectiveTerm',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Monthly (₱/mo)', style: tt.labelMedium),
                          const SizedBox(height: 4),
                          TextField(
                            controller: _monthlyController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            style: LoanOwnerTheme.monoSm(context),
                            onChanged: (_) => setState(() => _monthlyOverride = true),
                            decoration: const InputDecoration(prefixText: '₱ ', hintText: 'Auto'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Interest (%/mo)', style: tt.labelMedium),
                          const SizedBox(height: 4),
                          TextField(
                            controller: _interestController,
                            enabled: !(_isPayLater && _isZeroInterest),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            style: LoanOwnerTheme.monoSm(context),
                            onChanged: (_) => setState(() {
                              _isZeroInterest = false;
                              _monthlyOverride = false;
                              _syncAutoMonthly();
                            }),
                            decoration: const InputDecoration(suffixText: '%'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Fee (%)', style: tt.labelMedium),
                          const SizedBox(height: 4),
                          TextField(
                            controller: _feeController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            style: LoanOwnerTheme.monoSm(context),
                            onChanged: (_) => setState(() {
                              _monthlyOverride = false;
                              _syncAutoMonthly();
                            }),
                            decoration: const InputDecoration(suffixText: '%'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'First due: ${formatMonthDayYear(dueIso)}',
                            style: LoanOwnerTheme.monoSm(context),
                          ),
                          if (widget.land.isSpayLater)
                            Text(
                              'Bill ready: ${formatMonthDayYear(stmtIso)}',
                              style: tt.labelSmall?.copyWith(color: cs.tertiary),
                            ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        final now = DateTime.now();
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _dueDate,
                          firstDate: DateTime(now.year - 2),
                          lastDate: DateTime(now.year + 20),
                        );
                        if (picked != null) {
                          setState(() => _dueDate = DateTime(picked.year, picked.month, picked.day));
                        }
                      },
                      icon: const Icon(Icons.calendar_today_outlined, size: 15),
                      label: const Text('Change'),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Item total payable', style: tt.bodySmall),
                        Text(
                          formatPeso(calc.totalPayable),
                          style: LoanOwnerTheme.monoMd(context, color: cs.primary),
                        ),
                      ],
                    ),
                    if (!_isSavings && calc.monthlyDue > 0)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Added monthly due', style: tt.bodySmall),
                          Text(
                            '+${formatPeso(calc.monthlyDue)}/mo · ${termLabel(calc.termMonths, isSpayLater: widget.land.isSpayLater)}',
                            style: LoanOwnerTheme.monoSm(context),
                          ),
                        ],
                      ),
                    const Divider(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('New ${widget.land.name} total', style: tt.labelLarge),
                        Text(
                          formatPeso(projectedLandTotal),
                          style: LoanOwnerTheme.monoMd(context, color: cs.secondary),
                        ),
                      ],
                    ),
                    if (calc.belowPrincipal && _financed > 0) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Note: ${formatPeso(calc.totalPayable)} is below ${formatPeso(_financed)}.',
                        style: tt.labelSmall?.copyWith(color: cs.error),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: _submitting || calc.totalPayable <= 0
                        ? null
                        : () => _submit(controller),
                    icon: const Icon(Icons.add_shopping_cart, size: 17),
                    label: Text(_submitting ? 'Adding...' : 'Add & Update Total'),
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
