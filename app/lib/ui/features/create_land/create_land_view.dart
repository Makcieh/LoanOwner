import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../data/services/cloudflare_api_client.dart';
import '../../../domain/models/models.dart';
import '../../core/theme/loanowner_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/bill_screenshot_import_dialog.dart';
import '../../core/widgets/floating_land_island.dart';
import '../../core/widgets/loan_owner_field.dart';
import '../../core/widgets/savings_pace_selector.dart';
import '../../core/widgets/tactile_components.dart';

class CreateLandView extends StatefulWidget {
  const CreateLandView({super.key, this.initialPlanet});

  final String? initialPlanet;

  @override
  State<CreateLandView> createState() => _CreateLandViewState();
}

class _CreateLandViewState extends State<CreateLandView> {
  final _nameController = TextEditingController();
  final _customLoanController = TextEditingController();
  final _shopNameController = TextEditingController();
  final _purposeController = TextEditingController();
  final _amountController = TextEditingController();
  final _shippingController = TextEditingController();
  final _voucherController = TextEditingController();
  final _interestController = TextEditingController(text: '0');
  final _feeController = TextEditingController(text: '0');
  final _monthlyController = TextEditingController();
  final _customTermController = TextEditingController();
  final _productNameController = TextEditingController();
  final _productQtyController = TextEditingController(text: '1');
  final _productAmountController = TextEditingController();
  final _inviteNameController = TextEditingController();
  final _quickProductPersonController = TextEditingController();

  String _planType = 'loan'; // loan | spaylater | savings
  final _otherProviderController = TextEditingController();
  final _providerFocus = FocusNode();
  int _providerIndex = 0;
  bool _showProviderError = false;
  bool get _isShopee => _planType == 'spaylater' && _providerIndex == 0;
  String get _provider {
    if (_providerIndex == 0) return PayLaterProvider.shopee;
    if (_providerIndex == 1) return PayLaterProvider.tiktok;
    final custom = PayLaterProvider.normalize(_otherProviderController.text);
    if (['other', 'others'].contains(custom.toLowerCase()) ||
        custom == PayLaterProvider.shopee || custom == PayLaterProvider.tiktok) {
      return '';
    }
    return custom;
  }

  String get _providerLabel => PayLaterProvider.label(_provider);
  LandPlot? _hub(LoanOwnerController controller) =>
      _planType == 'spaylater' ? controller.payLaterHub(_provider) : null;

  String _selectedPreset = '';
  String _selectedStructure = 'farm';
  String? _selectedProductOwnerId;
  bool _showQuickPersonAdd = false;
  String? _plantedLandId;
  bool _mergedIntoExistingHub = false;
  int _termMonths = 6;
  bool _useCustomTerm = false;
  bool _monthlyOverride = false;
  bool _monthlySavings = false;
  bool get _flexibleSavings => _planType == 'savings' && !_monthlySavings;
  bool _isZeroInterest = false;
  String _feeMode = 'none'; // none | added | deducted
  int _billingDay = 5;
  double _lateFeeRate = 0;
  late DateTime _firstDueDate;

  final List<LandProduct> _products = [];
  final Map<String, double> _ownerShares = {};
  String? _loanOwnerId;
  bool _splitLoan = false;
  bool _initializedOwners = false;
  bool _submitting = false;
  bool _plantedSuccess = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _firstDueDate = InstallmentCalculator.addMonthsClamped(
      DateTime(now.year, now.month, now.day),
      1,
      now.day,
    );
    _billingDay = _firstDueDate.day;
    if (widget.initialPlanet == 'sloan') {
      _applyPresetValues('SLoan');
    } else if (widget.initialPlanet == 'gloan') {
      _applyPresetValues('GLoan');
    }
  }

  @override
  void dispose() {
    _otherProviderController.dispose();
    _providerFocus.dispose();
    _nameController.dispose();
    _customLoanController.dispose();
    _shopNameController.dispose();
    _purposeController.dispose();
    _amountController.dispose();
    _shippingController.dispose();
    _voucherController.dispose();
    _interestController.dispose();
    _feeController.dispose();
    _monthlyController.dispose();
    _customTermController.dispose();
    _productNameController.dispose();
    _productQtyController.dispose();
    _productAmountController.dispose();
    _inviteNameController.dispose();
    _quickProductPersonController.dispose();
    super.dispose();
  }

  int _parseInt(TextEditingController c) =>
      int.tryParse(c.text.replaceAll(',', '').trim()) ?? 0;

  double _parseDouble(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '').trim()) ?? 0.0;

  double get _rawAmount => math.max(0.0, parsePesos(_amountController.text));
  double get _shippingFee =>
      _planType == 'spaylater' ? math.max(0.0, parsePesos(_shippingController.text)) : 0.0;
  double get _voucherDiscount =>
      _planType == 'spaylater' ? math.max(0.0, parsePesos(_voucherController.text)) : 0.0;

  /// Base amount financed (after shipping & voucher for SPayLater; borrowed principal for Loan; target for Savings).
  double get _financedPrincipal => _planType == 'spaylater'
      ? roundPesos(math.max(0.0, _rawAmount + _shippingFee - _voucherDiscount))
      : _rawAmount;

  double get _interestRate => _planType == 'savings' || _isZeroInterest
      ? 0.0
      : _parseDouble(_interestController).clamp(0.0, 100.0);

  double get _feeRate =>
      _planType == 'savings' ? 0.0 : _parseDouble(_feeController).clamp(0.0, 100.0);

  String get _effectiveFeeMode {
    if (_planType == 'savings' || _feeRate <= 0) return 'none';
    if (_feeMode == 'none') return _planType == 'spaylater' ? 'added' : 'deducted';
    return _feeMode;
  }

  int get _effectiveTerm {
    if (_useCustomTerm) {
      return _parseInt(_customTermController).clamp(1, 120);
    }
    return _termMonths.clamp(1, 120);
  }

  double? get _customMonthlyDue {
    if (!_monthlyOverride) return null;
    final val = parsePesos(_monthlyController.text);
    return val > 0 ? val : null;
  }

  InstallmentCalculation get _calc => InstallmentCalculator.calculate(
        planType: _planType,
        principalAmount: _financedPrincipal,
        termMonths: _effectiveTerm,
        monthlyInterestRate: _interestRate,
        processingFeeRate: _feeRate,
        processingFeeMode: _effectiveFeeMode,
        isZeroInterest: _isZeroInterest,
        customMonthlyDue: _customMonthlyDue,
      );

  InstallmentCalculation _calcForTerm(int months) => InstallmentCalculator.calculate(
        planType: _planType,
        principalAmount: _financedPrincipal,
        termMonths: months,
        monthlyInterestRate: _interestRate,
        processingFeeRate: _feeRate,
        processingFeeMode: _effectiveFeeMode,
        isZeroInterest: _isZeroInterest,
      );

  double get _assignedTotal => roundPesos(_ownerShares.values.fold<double>(0.0, (s, v) => s + v));

  String get _effectiveLandName {
    if (_selectedPreset == 'Custom / Other' && _customLoanController.text.trim().isNotEmpty) {
      return _customLoanController.text.trim();
    }
    if (_nameController.text.trim().isNotEmpty) {
      return _nameController.text.trim();
    }
    return switch (_planType) {
      'spaylater' => '$_providerLabel Hub',
      'savings' => 'New Savings Goal',
      _ => 'New Land',
    };
  }

  String get _planetType => _planType == 'loan'
      ? inferPlanetType('loan', _effectiveLandName, switch (_selectedPreset) {
          'SLoan' => 'sloan',
          'GLoan' => 'gloan',
          _ => null,
        })
      : '';

  Map<String, double> _effectiveShares(LoanOwnerController controller) {
    if (_planetType.isEmpty || _splitLoan) return _ownerShares;
    final owner = controller.caretakers.where((c) => c.id == _loanOwnerId).firstOrNull ??
        controller.caretakers.where((c) => c.isSelf).firstOrNull;
    return owner == null ? {} : {owner.id: _calc.totalPayable};
  }

  String get _firstDueIso => InstallmentCalculator.toIsoDate(_firstDueDate);

  String get _statementDateIso => InstallmentCalculator.toIsoDate(
        InstallmentCalculator.subtractDays(_firstDueDate, kSpayLaterStatementOffsetDays),
      );

  void _ensureOwnerDefaults(LoanOwnerController controller) {
    if (_initializedOwners) return;
    _initializedOwners = true;
    final self = controller.caretakers.where((c) => c.isSelf).firstOrNull;
    if (self != null) {
      _ownerShares[self.id] = _calc.totalPayable;
    }
  }

  void _syncAutoMonthlyText() {
    if (_monthlyOverride) return;
    final m = _calc.monthlyDue;
    _monthlyController.text = m > 0 ? formatPesoInput(m) : '';
  }

  void _rebalanceOwnersFromProductsOrTotal() {
    final total = _calc.totalPayable;
    if (_products.isNotEmpty) {
      final rawSum = roundPesos(_products.fold<double>(0.0, (s, p) => s + p.amount));
      if (rawSum > 0) {
        final rawByOwner = <String, double>{};
        for (final p in _products) {
          final id = p.caretakerId;
          if (id != null && id.isNotEmpty) {
            rawByOwner[id] = roundPesos((rawByOwner[id] ?? 0.0) + p.amount);
          }
        }
        if (rawByOwner.isNotEmpty) {
          var distributed = 0.0;
          final keys = rawByOwner.keys.toList();
          // Keep existing self key if already present even when 0
          final existingSelf = _ownerShares.keys.firstOrNull;
          _ownerShares.clear();
          if (existingSelf != null) {
            _ownerShares[existingSelf] = 0.0;
          }
          for (var i = 0; i < keys.length; i++) {
            final k = keys[i];
            final share = i == keys.length - 1
                ? roundPesos(math.max(0.0, total - distributed))
                : roundPesos((rawByOwner[k]! / rawSum) * total);
            _ownerShares[k] = share;
            distributed = roundPesos(distributed + share);
          }
          return;
        }
      }
    }
    if (_ownerShares.length == 1) {
      final onlyKey = _ownerShares.keys.first;
      _ownerShares[onlyKey] = total;
    }
  }

  void _onPlanInputChanged() {
    _syncAutoMonthlyText();
    _rebalanceOwnersFromProductsOrTotal();
  }

  void _configurePayLater(LandPlot? hub) {
    _providerFocus.unfocus();
    _termMonths = 3;
    _isZeroInterest = false;
    _interestController.text = _isShopee ? '3.95' : '0';
    _feeController.text = '0';
    _feeMode = 'added';
    _lateFeeRate = _isShopee ? 2.5 : 0;
    _monthlyOverride = false;
    _useCustomTerm = false;
    _showProviderError = false;
    _plantedSuccess = false;
    final now = DateTime.now();
    _billingDay = hub?.billingDay ?? (_isShopee ? 5 : now.day);
    _firstDueDate = _isShopee
        ? InstallmentCalculator.suggestFirstSpayLaterDueDate(_billingDay)
        : InstallmentCalculator.addMonthsClamped(now, 1, _billingDay);
  }

  void _switchPlanType(String nextType, {LandPlot? existingHub}) {
    if (_planType == nextType) return;
    setState(() {
      _planType = nextType;
      _loanOwnerId = null;
      _splitLoan = false;
      _selectedPreset = '';
      _useCustomTerm = false;
      _monthlyOverride = false;
      _plantedSuccess = false;
      _mergedIntoExistingHub = false;

      final now = DateTime.now();
      if (nextType == 'spaylater') {
        _selectedStructure = 'spaylater';
        _configurePayLater(existingHub);
        if (_purposeController.text.trim().isEmpty) {
          _purposeController.text = 'Shopping / Items';
        }
      } else if (nextType == 'savings') {
        _selectedStructure = 'orchard';
        _termMonths = 6;
        _isZeroInterest = false;
        _interestController.text = '0';
        _feeController.text = '0';
        _feeMode = 'none';
        _lateFeeRate = 0;
        _firstDueDate = InstallmentCalculator.addMonthsClamped(
          DateTime(now.year, now.month, now.day),
          6,
          now.day,
        );
        _billingDay = _firstDueDate.day;
      } else {
        if (_selectedStructure == 'orchard' || _selectedStructure == 'spaylater') {
          _selectedStructure = 'farm';
        }
        _termMonths = 6;
        _isZeroInterest = false;
        _interestController.text = '0';
        _feeController.text = '0';
        _feeMode = 'none';
        _lateFeeRate = 0;
        _firstDueDate = InstallmentCalculator.addMonthsClamped(
          DateTime(now.year, now.month, now.day),
          1,
          now.day,
        );
        _billingDay = _firstDueDate.day;
      }
      _onPlanInputChanged();
    });
  }

  void _applyPreset(String preset) {
    setState(() => _applyPresetValues(preset));
  }

  void _applyPresetValues(String preset) {
      if (_selectedPreset != preset) {
        _loanOwnerId = null;
        _splitLoan = false;
      }
      _selectedPreset = preset;
      _monthlyOverride = false;
      _useCustomTerm = false;

      if (_planType == 'loan') {
        if (preset != 'Custom / Other') {
          _nameController.text = preset;
        }
        if (preset == 'SLoan') {
          _selectedStructure = 'farm';
          _termMonths = 12;
          _interestController.text = '3.95';
          _feeController.text = '0';
          _feeMode = 'none';
          _lateFeeRate = 5.0;
        } else if (preset == 'GLoan') {
          _selectedStructure = 'hotel';
          _termMonths = 9;
          _interestController.text = '4.59';
          _feeController.text = '3';
          _feeMode = 'deducted';
          _lateFeeRate = 1.0;
        } else if (preset == 'Home Loan') {
          _selectedStructure = 'house';
          _termMonths = 12;
          _interestController.text = '0';
          _feeController.text = '0';
          _feeMode = 'none';
          _lateFeeRate = 0;
        } else if (preset == 'Car Loan') {
          _selectedStructure = 'house';
          _termMonths = 12;
          _interestController.text = '0';
          _feeController.text = '0';
          _feeMode = 'none';
          _lateFeeRate = 0;
        } else {
          _interestController.text = '0';
          _feeController.text = '0';
          _feeMode = 'none';
          _lateFeeRate = 0;
        }
      } else if (_planType == 'spaylater') {
        if (preset != 'Custom Order') {
          if (_nameController.text.trim().isEmpty || _nameController.text.startsWith('PayLater · ')) {
            _nameController.text = 'PayLater · $preset';
          }
          _purposeController.text = preset;
        }
      } else {
        if (preset != 'Custom Goal') {
          _nameController.text = preset;
        }
        _selectedStructure = 'orchard';
      }
      _onPlanInputChanged();
  }

  void _recalculateFromProducts() {
    if (_products.isEmpty) {
      _amountController.clear();
    } else {
      final sum = roundPesos(_products.fold<double>(0.0, (s, p) => s + p.amount));
      _amountController.text = formatPesoInput(sum);
    }
    _onPlanInputChanged();
  }

  void _addProduct(LoanOwnerController controller) {
    final name = _productNameController.text.trim();
    final qty = _parseInt(_productQtyController).clamp(1, 999);
    final unitPrice = parsePesos(_productAmountController.text);
    if (name.isEmpty || unitPrice <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a product name and price above ₱0.')),
      );
      return;
    }
    final self = controller.caretakers.where((c) => c.isSelf).firstOrNull;
    final ownerId = _selectedProductOwnerId ?? self?.id;
    final owner = controller.caretakers.where((c) => c.id == ownerId).firstOrNull ?? self;
    final label = qty > 1 ? '$name ×$qty' : name;
    final lineTotal = roundPesos(unitPrice * qty);
    setState(() {
      _products.add(
        LandProduct(
          id: 'prod_${DateTime.now().millisecondsSinceEpoch}_${_products.length}',
          name: label,
          amount: lineTotal,
          caretakerId: owner?.id,
          caretakerName: owner == null || owner.isSelf ? 'You' : owner.name,
          caretakerInitials: owner?.initials ?? 'YO',
          caretakerAvatarKey: owner?.avatarKey ?? 'farmer',
          caretakerColorTone: owner?.colorTone ?? 'primary',
          shopName: _planType == 'spaylater' ? _shopNameController.text.trim() : '',
          dueDate: _firstDueIso,
        ),
      );
      if (_planType == 'spaylater' &&
          _hub(controller) != null &&
          _nameController.text.trim().isEmpty) {
        _nameController.text = name;
      }
      _productNameController.clear();
      _productQtyController.text = '1';
      _productAmountController.clear();
      _recalculateFromProducts();
    });
  }

  Future<void> _addQuickProductPerson(LoanOwnerController controller) async {
    final name = _quickProductPersonController.text.trim();
    if (name.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter at least 2 characters for the person\'s name.')),
      );
      return;
    }
    try {
      final ct = await controller.inviteCaretaker(name, roleTitle: 'Friend');
      if (!mounted) return;
      setState(() {
        _selectedProductOwnerId = ct.id;
        _quickProductPersonController.clear();
        _showQuickPersonAdd = false;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is ApiException ? e.message : 'Unable to add person.')),
      );
    }
  }

  Future<void> _pickFirstDueDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _firstDueDate,
      firstDate: DateTime(now.year - 5, 1, 1),
      lastDate: DateTime(now.year + 30, 12, 31),
      helpText: _planType == 'savings' ? 'Select target date' : 'Select first due date',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _firstDueDate = DateTime(picked.year, picked.month, picked.day);
      _billingDay = _firstDueDate.day;
    });
  }

  void _splitEvenly() {
    if (_ownerShares.isEmpty) return;
    final total = _calc.totalPayable;
    final keys = _ownerShares.keys.toList();
    final each = roundPesos(total / keys.length);
    var distributed = 0.0;
    setState(() {
      for (var i = 0; i < keys.length; i++) {
        final share = i == keys.length - 1
            ? roundPesos(math.max(0.0, total - distributed))
            : each;
        _ownerShares[keys[i]] = share;
        distributed = roundPesos(distributed + share);
      }
    });
  }

  Future<void> _inviteInline(LoanOwnerController controller) async {
    final name = _inviteNameController.text.trim();
    if (name.length < 2) return;
    try {
      final ct = await controller.inviteCaretaker(name);
      if (!mounted) return;
      setState(() {
        _inviteNameController.clear();
        _ownerShares[ct.id] = 0.0;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e is ApiException ? e.message : 'Unable to add caretaker right now.'),
        ),
      );
    }
  }

  Future<void> _submit(LoanOwnerController controller) async {
    final existingHub = _hub(controller);
    if (_planType == 'spaylater' && _provider.isEmpty) {
      setState(() => _showProviderError = true);
      _providerFocus.requestFocus();
      return;
    }
    if (_planType != 'spaylater' &&
        _nameController.text.trim().isEmpty &&
        _customLoanController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a name for your land.')),
      );
      return;
    }

    final calc = _calc;
    if (calc.totalPayable <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _planType == 'spaylater'
                ? 'Add a product or enter an order amount above ₱0.'
                : 'Please enter a loan or savings target amount above ₱0.',
          ),
        ),
      );
      return;
    }
    if (_planType == 'savings' && _monthlySavings &&
        (calc.monthlyDue <= 0 || (_monthlyOverride && _customMonthlyDue == null))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a monthly target above ₱0 or choose Save anytime.')),
      );
      return;
    }

    setState(() => _submitting = true);

    try {
      final shares = _effectiveShares(controller);
      final selectedOwners = <LandOwnerShare>[];
      for (final ct in controller.caretakers) {
        if (shares.containsKey(ct.id)) {
          selectedOwners.add(
            LandOwnerShare(
              id: 'new_${ct.id}',
              caretakerId: ct.id,
              name: ct.isSelf ? 'You' : ct.name,
              initials: ct.initials,
              roleLabel: _planetType.isNotEmpty && !_splitLoan ? 'Loan owner' : ct.roleTitle,
              avatarKey: ct.avatarKey,
              colorTone: ct.colorTone,
              isSelf: ct.isSelf,
              shareAmount: shares[ct.id] ?? 0,
              paidAmount: 0,
            ),
          );
        }
      }

      final defaultPurpose = switch (_planType) {
        'spaylater' => '$_providerLabel purchase',
        'savings' => 'Savings Goal',
        _ => 'General Goal',
      };

      final rawSum = roundPesos(_products.fold<double>(0.0, (s, p) => s + p.amount));
      final preparedProducts = <LandProduct>[];
      var distributedTotal = 0.0;
      var distributedMonthly = 0.0;
      for (var i = 0; i < _products.length; i++) {
        final p = _products[i];
        final isLast = i == _products.length - 1;
        final itemTotal = rawSum > 0
            ? (isLast
                ? roundPesos(math.max(0.01, calc.totalPayable - distributedTotal))
                : roundPesos(math.max(0.01, (p.amount / rawSum) * calc.totalPayable)))
            : p.amount;
        final itemMonthly = rawSum > 0 && calc.monthlyDue > 0
            ? (isLast
                ? roundPesos(math.max(0.01, calc.monthlyDue - distributedMonthly))
                : roundPesos(math.max(0.01, (p.amount / rawSum) * calc.monthlyDue)))
            : roundPesos(math.max(0.01, itemTotal / calc.termMonths));
        distributedTotal = roundPesos(distributedTotal + itemTotal);
        distributedMonthly = roundPesos(distributedMonthly + itemMonthly);
        preparedProducts.add(
          p.copyWith(
            termMonths: calc.termMonths,
            interestRate: calc.effectiveInterestRate,
            processingFeeRate: calc.processingFeeRate,
            isZeroInterest: _isZeroInterest || calc.effectiveInterestRate == 0,
            monthlyDue: itemMonthly,
            totalAmount: itemTotal,
            shopName: _planType == 'spaylater' ? _shopNameController.text.trim() : '',
            shippingFee: i == 0 ? _shippingFee : 0,
            voucherDiscount: i == 0 ? _voucherDiscount : 0,
            dueDate: _firstDueIso,
          ),
        );
      }

      // If submitting a direct SPayLater order without line items, create 1 item assigned to the active owner
      if (_planType == 'spaylater' && preparedProducts.isEmpty) {
        final self = controller.caretakers.where((c) => c.isSelf).firstOrNull;
        final ownerId = _selectedProductOwnerId ??
            selectedOwners.where((o) => o.shareAmount > 0).firstOrNull?.caretakerId ??
            self?.id;
        final owner = controller.caretakers.where((c) => c.id == ownerId).firstOrNull ?? self;
        preparedProducts.add(
          LandProduct(
            id: 'prod_${DateTime.now().millisecondsSinceEpoch}',
            name: _nameController.text.trim().isNotEmpty
                ? _nameController.text.trim()
                : '$_providerLabel order',
            amount: _rawAmount > 0 ? _rawAmount : calc.totalPayable,
            caretakerId: owner?.id,
            caretakerName: owner == null || owner.isSelf ? 'You' : owner.name,
            caretakerInitials: owner?.initials ?? 'YO',
            caretakerAvatarKey: owner?.avatarKey ?? 'farmer',
            caretakerColorTone: owner?.colorTone ?? 'primary',
            termMonths: calc.termMonths,
            interestRate: calc.effectiveInterestRate,
            processingFeeRate: calc.processingFeeRate,
            isZeroInterest: _isZeroInterest || calc.effectiveInterestRate == 0,
            monthlyDue: calc.monthlyDue,
            totalAmount: calc.totalPayable,
            shopName: _shopNameController.text.trim(),
            shippingFee: _shippingFee,
            voucherDiscount: _voucherDiscount,
            dueDate: _firstDueIso,
          ),
        );
      }

      final resolvedPlanetType = _planetType;
      final createdOrMerged = await controller.createLand(
        name: _planType == 'spaylater' ? '$_providerLabel Hub' : _effectiveLandName,
        lenderName: _planType == 'spaylater' ? _provider : '',
        purpose: _purposeController.text.trim().isEmpty
            ? defaultPurpose
            : _purposeController.text.trim(),
        category: _planType == 'savings'
            ? 'savings'
            : selectedOwners.length > 1
                ? 'shared'
                : 'my_lands',
        planType: _planType,
        planetType: resolvedPlanetType,
        structureType: _planType == 'spaylater' ? 'spaylater' : _selectedStructure,
        totalAmount: calc.totalPayable,
        principalAmount: _financedPrincipal > 0 ? _financedPrincipal : calc.totalPayable,
        termMonths: calc.termMonths,
        monthlyDue: _flexibleSavings ? 0 : calc.monthlyDue,
        interestRate: calc.effectiveInterestRate,
        processingFeeRate: calc.processingFeeRate,
        processingFeeMode: calc.processingFeeMode,
        billingDay: _billingDay,
        isZeroInterest: _isZeroInterest,
        shippingFee: _shippingFee,
        voucherDiscount: _voucherDiscount,
        shopName: _planType == 'spaylater' ? _shopNameController.text.trim() : '',
        lateFeeRate: _lateFeeRate,
        monthlyDueOverride: !_flexibleSavings && _monthlyOverride,
        dueDate: _firstDueIso,
        products: preparedProducts,
        owners: selectedOwners,
      );

      if (!mounted) return;
      setState(() {
        _plantedSuccess = true;
        _plantedLandId = createdOrMerged.id;
        _mergedIntoExistingHub = existingHub != null;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e is ApiException ? e.message : 'Unable to create land right now.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    _ensureOwnerDefaults(controller);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = isDesktopShell(context);
        final useSidePreview = constraints.maxWidth >= 780;
        return Column(
          children: [
            OrchardPageHeader(
              title: 'Claim New Land', icon: Icons.add_home_work_outlined,
              subtitle: isDesktop ? 'Set up a loan, installment plan or savings goal.' : 'Set up your plot in 3 steps',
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
                    child: useSidePreview
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 13,
                                child: _buildStepsColumn(context, controller, isDesktop: true),
                              ),
                              const SizedBox(width: 24),
                              SizedBox(
                                width: 340,
                                child: _buildLivePreviewCard(context, controller, showCta: true),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildStepsColumn(context, controller, isDesktop: false),
                              const SizedBox(height: 16),
                              _buildLivePreviewCard(context, controller, showCta: false),
                              const SizedBox(height: 20),
                              _buildSubmitFooter(context, controller),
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

  Widget _buildLivePreviewCard(
    BuildContext context,
    LoanOwnerController controller, {
    required bool showCta,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final calc = _calc;
    final shares = _effectiveShares(controller);
    final activeOwners = controller.caretakers
        .where((c) => shares.containsKey(c.id))
        .map(
          (c) => LandOwnerShare(
            id: c.id,
            caretakerId: c.id,
            name: c.name,
            initials: c.initials,
            roleLabel: c.roleTitle,
            avatarKey: c.avatarKey,
            colorTone: c.colorTone,
            isSelf: c.isSelf,
            shareAmount: shares[c.id] ?? 0,
            paidAmount: 0,
          ),
        )
        .toList();

    return OrchardCard(
      backgroundColor: cs.surfaceContainerLow,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(_effectiveLandName, style: tt.headlineSmall),
                    PlanTypeBadge(
                      planType: _planType,
                      isZeroInterest: _planType == 'spaylater' && _isZeroInterest,
                      compact: true,
                    ),
                    const StageBadge(stage: 1, label: 'Poor', compact: true),
                  ],
                ),
              ),
              OwnerAvatarStack(owners: activeOwners, size: 28),
            ],
          ),
          if (_planType == 'spaylater' && _shopNameController.text.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              _shopNameController.text.trim(),
              style: tt.bodySmall?.copyWith(color: cs.primary),
            ),
          ],
          const SizedBox(height: 8),
          FloatingLandIsland(
            structureType: _selectedStructure,
            stage: 1,
            owners: activeOwners,
            height: _planType == 'spaylater' ? 182 : 148,
            maxCaretakers: _planType == 'spaylater' ? 6 : 4,
          ),
          const SizedBox(height: 8),
          Text(
            formatPeso(calc.totalPayable),
            style: tt.displayMedium?.copyWith(fontSize: 28),
          ),
          const SizedBox(height: 2),
          Text(
            _planType == 'savings'
                ? _flexibleSavings ? 'Save anytime' : 'Monthly target · ${formatPeso(calc.monthlyDue)}'
                : calc.monthlyDue > 0
                    ? '${formatPeso(calc.monthlyDue)}/mo · ${termLabel(calc.termMonths, isSpayLater: _isShopee)}'
                    : '${structureDisplayName(_selectedStructure)} · Enter amount',
            style: LoanOwnerTheme.monoSm(context, color: cs.primary),
          ),
          const SizedBox(height: 4),
          Text(
            _planType == 'spaylater'
                ? (_isShopee
                    ? 'Due ${formatMonthDay(_firstDueIso)} · Bill ready ${formatMonthDay(_statementDateIso)}'
                    : '$_providerLabel · Due ${formatMonthDayYear(_firstDueIso)}')
                : _planType == 'savings'
                    ? '${_flexibleSavings ? 'No deadline' : 'Target ${formatMonthDayYear(_firstDueIso)}'} · ${activeOwners.length} ${activeOwners.length == 1 ? 'person' : 'people'}'
                    : 'First due ${formatMonthDayYear(_firstDueIso)} · ${activeOwners.length} ${activeOwners.length == 1 ? 'person' : 'people'}',
            style: tt.bodySmall,
          ),
          if (_planType != 'savings' && calc.totalExtraCost > 0) ...[
            const SizedBox(height: 4),
            Text(
              'Includes +${formatPeso(calc.totalExtraCost)} interest & fees',
              style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
          if (_planType == 'loan' && calc.processingFeeMode == 'deducted' && calc.processingFeeAmount > 0) ...[
            const SizedBox(height: 2),
            Text(
              'Net cash received: ${formatPeso(calc.netDisbursed)}',
              style: tt.labelSmall?.copyWith(color: cs.secondary),
            ),
          ],
          if (showCta) ...[
            const SizedBox(height: 18),
            _buildSubmitFooter(context, controller),
          ],
        ],
      ),
    );
  }

  Widget _buildSubmitFooter(BuildContext context, LoanOwnerController controller) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final merging = _hub(controller) != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: _submitting ? null : () => _submit(controller),
          icon: Icon(merging ? Icons.add_shopping_cart : Icons.add_location_alt, size: 18),
          label: Text(
            _submitting
                ? (merging ? 'Adding...' : 'Planting...')
                : (merging ? 'Add to $_providerLabel Hub' : 'Claim & Plant Land'),
            textAlign: TextAlign.center,
          ),
        ),
        if (_plantedSuccess) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cs.secondaryContainer,
              borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
            ),
            child: Row(
              children: [
                Icon(Icons.check_circle, color: cs.onSecondaryContainer, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _mergedIntoExistingHub
                        ? 'Order added to your $_providerLabel Hub!'
                        : 'Land planted! Ready on your Land Map.',
                    style: tt.labelMedium?.copyWith(color: cs.onSecondaryContainer),
                  ),
                ),
                TextButton(
                  onPressed: () => context.go(
                    _mergedIntoExistingHub && _plantedLandId != null
                        ? '/lands/$_plantedLandId'
                        : '/',
                  ),
                  child: Text(_mergedIntoExistingHub ? 'View Hub' : 'View Map'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildStepsColumn(
    BuildContext context,
    LoanOwnerController controller, {
    required bool isDesktop,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final existingHub = _hub(controller);
    final modeIndex = switch (_planType) {
      'spaylater' => 1,
      'savings' => 2,
      _ => 0,
    };

    final step1Title = switch (_planType) {
      'spaylater' => 'What is this PayLater order?',
      'savings' => 'What are you Saving For?',
      _ => 'What is this Loan?',
    };

    final presets = switch (_planType) {
      'spaylater' => const ['Gadgets', 'Fashion & Shoes', 'Home & Living', 'Appliances', 'Custom Order'],
      'savings' => const ['Emergency Fund', 'Travel Goal', 'Gadget Fund', 'Home Goal', 'Custom Goal'],
      _ => const ['SLoan', 'GLoan', 'Car Loan', 'Home Loan', 'Custom / Other'],
    };

    final nameHint = switch (_planType) {
      'spaylater' => 'e.g. Nike Running Shoes, Mechanical Keyboard',
      'savings' => 'e.g. Emergency Fund, Japan Trip',
      _ => 'e.g. SLoan, GLoan, Home Loan',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Step 1: Plan Mode, Name, Purpose & Land Artwork
        OrchardCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _StepBadgeHeader(
                step: '1',
                title: step1Title,
                trailing: 'Type & land',
              ),
              const SizedBox(height: 14),
              Text('Plan type', style: tt.labelLarge),
              const SizedBox(height: 8),
              OrchardSegmentedTabs(
                labels: const ['Loan', 'PayLater', 'Savings'],
                selectedIndex: modeIndex,
                onSelected: (i) {
                  _switchPlanType(
                    switch (i) {
                      1 => 'spaylater',
                      2 => 'savings',
                      _ => 'loan',
                    },
                    existingHub: controller.payLaterHub(_provider),
                  );
                },
              ),
              if (_planType == 'spaylater') ...[
                const SizedBox(height: 16),
                Text('PayLater provider', style: tt.labelLarge),
                const SizedBox(height: 8),
                OrchardSegmentedTabs(
                  labels: const ['Shopee', 'TikTok', 'Other'],
                  selectedIndex: _providerIndex,
                  onSelected: (index) {
                    if (_providerIndex == index) return;
                    setState(() {
                      _providerIndex = index;
                      _configurePayLater(_hub(controller));
                      _onPlanInputChanged();
                    });
                  },
                ),
                if (_providerIndex == 2) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _otherProviderController,
                    focusNode: _providerFocus,
                    maxLength: 40,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Provider name',
                      hintText: 'e.g. Atome',
                      errorText: _showProviderError && _provider.isEmpty
                          ? 'Enter another provider or select Shopee or TikTok.'
                          : null,
                    ),
                    onChanged: (_) => setState(() {
                      _plantedSuccess = false;
                      final hub = _hub(controller);
                      if (hub != null && hub.billingDay != _billingDay) {
                        _billingDay = hub.billingDay;
                        _firstDueDate = InstallmentCalculator.addMonthsClamped(DateTime.now(), 1, _billingDay);
                      }
                    }),
                  ),
                ],
                if (existingHub == null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _provider.isEmpty
                        ? 'Use the same name to group future orders together.'
                        : 'Orders go to your $_providerLabel Hub. Each provider has its own bills.',
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ],
              if (_planType == 'loan' || (_planType == 'spaylater' && _providerIndex != 2)) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cs.secondaryContainer.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                    border: Border.all(color: cs.secondary.withValues(alpha: 0.4)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.document_scanner_outlined, size: 18, color: cs.secondary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _planType == 'spaylater' ? 'Import from $_providerLabel' : 'Import from Shopee or GCash',
                              style: tt.titleSmall,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _planType == 'spaylater' && !_isShopee
                            ? 'Choose up to four overlapping screenshots of one statement. Check the items and refunds before saving.'
                            : 'Choose a screenshot or paste your bill text. Review the amounts and due dates before saving.',
                        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () async {
                              final imported = await showBillScreenshotImportDialog(
                                context,
                                targetLand: existingHub,
                                initialProvider: _planType == 'spaylater'
                                    ? (_isShopee ? 'spaylater' : 'tiktok')
                                    : _selectedPreset == 'GLoan'
                                        ? 'gloan'
                                        : 'sloan',
                                initialTab: 0,
                              );
                              if (imported != null && context.mounted) {
                                context.go(
                                  imported.isOnPlanet
                                      ? '/planets/${imported.effectivePlanetType}'
                                      : '/lands/${imported.id}',
                                );
                              }
                            },
                            icon: const Icon(Icons.help_outline, size: 16),
                            label: const Text('How to Screenshot'),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: () async {
                              final imported = await showBillScreenshotImportDialog(
                                context,
                                targetLand: existingHub,
                                initialProvider: _planType == 'spaylater'
                                    ? (_isShopee ? 'spaylater' : 'tiktok')
                                    : _selectedPreset == 'GLoan'
                                        ? 'gloan'
                                        : 'sloan',
                                initialTab: 1,
                              );
                              if (imported != null && context.mounted) {
                                context.go(
                                  imported.isOnPlanet
                                      ? '/planets/${imported.effectivePlanetType}'
                                      : '/lands/${imported.id}',
                                );
                              }
                            },
                            icon: const Icon(Icons.upload_file_outlined, size: 16),
                            label: const Text('Scan / Import Bill'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              if (existingHub != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cs.primaryContainer.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                    border: Border.all(color: cs.primary.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.storefront_outlined, color: cs.primary, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'New $_providerLabel orders will be added to ${existingHub.name}.',
                          style: tt.bodySmall?.copyWith(color: cs.onSurface),
                        ),
                      ),
                      TextButton(
                        onPressed: () => context.go('/lands/${existingHub.id}'),
                        child: const Text('View Hub →'),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Text(
                _planType == 'spaylater'
                    ? 'Order title'
                    : _planType == 'savings'
                        ? 'Name your savings goal'
                        : 'Name your loan',
                style: tt.labelLarge,
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _nameController,
                onChanged: (_) => setState(() => _plantedSuccess = false),
                decoration: InputDecoration(hintText: nameHint),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in presets)
                    OrchardFilterChip(
                      label: preset,
                      selected: _selectedPreset == preset,
                      onTap: () => _applyPreset(preset),
                    ),
                ],
              ),
              if (_planType == 'loan' && _selectedPreset == 'Custom / Other') ...[
                const SizedBox(height: 12),
                Text('Specify your custom or other loan', style: tt.labelLarge),
                const SizedBox(height: 6),
                TextField(
                  controller: _customLoanController,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'e.g. Tuition, Gadget Installment, Medical',
                  ),
                ),
              ],
              if (_planType == 'spaylater') ...[
                const SizedBox(height: 12),
                Text('Shop / Store name (optional)', style: tt.labelLarge),
                const SizedBox(height: 6),
                TextField(
                  controller: _shopNameController,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'e.g. Beyond the Box',
                    prefixIcon: Icon(Icons.storefront_outlined, size: 18),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Text(
                _planType == 'savings' ? 'Goal category' : 'Purpose',
                style: tt.labelLarge,
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _purposeController,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'e.g. Bills, Business, Home Repair, Shopping',
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final purpose in const [
                    'Shopping / Items',
                    'Bills & Utilities',
                    'Home Repair',
                    'Business',
                    'Emergency',
                  ])
                    OrchardFilterChip(
                      label: purpose,
                      selected: _purposeController.text == purpose,
                      onTap: () => setState(() => _purposeController.text = purpose),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              if (_planType == 'spaylater') ...[
                Text('PayLater Bazaar', style: tt.titleMedium),
                const SizedBox(height: 2),
                Text(
                  'Each provider gets a marketplace island that grows as you and your friends pay off orders.',
                  style: tt.bodySmall,
                ),
              ] else ...[
                Text('Possible Lands to Develop', style: tt.titleMedium),
                const SizedBox(height: 2),
                Text(
                  'Pick what grows on this land as you pay it off.',
                  style: tt.bodySmall,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final type in const ['farm', 'house', 'hotel', 'orchard'])
                      SizedBox(
                        width: isDesktop ? 172 : 150,
                        child: OrchardCard(
                          onTap: () => setState(() => _selectedStructure = type),
                          padding: const EdgeInsets.all(10),
                          borderRadius: LoanOwnerRadius.lg,
                          backgroundColor: _selectedStructure == type
                              ? cs.surfaceContainerLow
                              : cs.surfaceContainerLowest,
                          borderColor: _selectedStructure == type ? cs.primary : cs.outlineVariant,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Center(
                                child: Image.asset(
                                  landStageAssetPath(type, 4),
                                  height: 64,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, _, _) => const SizedBox(height: 64),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(structureDisplayName(type), style: tt.titleSmall),
                              Text(structureSubtitle(type), style: tt.bodySmall),
                            ],
                          ),
                        ),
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
                            '${structureDisplayName(_selectedStructure)} · Development Stages',
                            style: tt.labelLarge,
                          ),
                          Text('0% → 100%', style: LoanOwnerTheme.monoSm(context, color: cs.primary)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (final stage in const [
                          (1, '1. Poor'),
                          (2, '2. Developing'),
                          (3, '3. Growing'),
                          (4, '4. Done'),
                        ])
                          Expanded(
                            child: Column(
                              children: [
                                Image.asset(
                                  landStageAssetPath(_selectedStructure, stage.$1),
                                  height: 54,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, _, _) => const SizedBox(height: 54),
                                ),
                                const SizedBox(height: 4),
                                Text(stage.$2, style: tt.labelSmall, textAlign: TextAlign.center),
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
        ),
        const SizedBox(height: 16),

        // Step 2: Adaptive Amount, Products & Installment Plan
        if (_planType == 'spaylater')
          _buildSpayLaterStep2(context, isDesktop: isDesktop)
        else if (_planType == 'savings')
          _buildSavingsStep2(context, isDesktop: isDesktop)
        else
          _buildLoanStep2(context, isDesktop: isDesktop),

        const SizedBox(height: 16),

        if (_planetType.isNotEmpty)
          OrchardCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const _StepBadgeHeader(step: '3', title: 'Who owns this loan?', trailing: ''),
              const SizedBox(height: 12),
              if (!_splitLoan)
                LoanOwnerField(
                  controller: controller,
                  ownerId: _effectiveShares(controller).keys.firstOrNull,
                  onSelected: (id) => setState(() => _loanOwnerId = id),
                ),
              TextButton.icon(
                onPressed: () => setState(() => _splitLoan = !_splitLoan),
                icon: Icon(_splitLoan ? Icons.person_outline : Icons.group_outlined),
                label: Text(_splitLoan ? 'Choose one owner' : 'Split between people'),
              ),
            ]),
          ),
        if (_planetType.isNotEmpty && _splitLoan) const SizedBox(height: 12),
        if (_planetType.isEmpty || _splitLoan)
        OrchardCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _planetType.isEmpty
                        ? const _StepBadgeHeader(step: '3', title: 'Add the People', trailing: '')
                        : Text('Shares', style: tt.titleMedium),
                  ),
                  OutlinedButton(
                    onPressed: _splitEvenly,
                    child: const Text('Split evenly'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final ct in controller.caretakers) ...[
                _CaretakerShareRow(
                  caretaker: ct,
                  included: _ownerShares.containsKey(ct.id),
                  shareAmount: _ownerShares[ct.id] ?? 0.0,
                  onToggle: () {
                    setState(() {
                      if (_ownerShares.containsKey(ct.id)) {
                        if (!ct.isSelf) _ownerShares.remove(ct.id);
                      } else {
                        _ownerShares[ct.id] = 0.0;
                      }
                    });
                  },
                  onShareChanged: (val) => setState(() => _ownerShares[ct.id] = val),
                ),
                const SizedBox(height: 8),
              ],
              const Divider(height: 20),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text('Total assigned', style: tt.titleSmall),
                    Text(
                      '${formatPeso(_assignedTotal)} / ${formatPeso(_calc.totalPayable)}',
                      style: LoanOwnerTheme.monoMd(
                        context,
                        color: _assignedTotal == _calc.totalPayable ? cs.secondary : cs.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inviteNameController,
                      onSubmitted: (_) => _inviteInline(controller),
                      decoration: const InputDecoration(
                        hintText: 'Invite by name (e.g. Bea Santos)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => _inviteInline(controller),
                    child: const Text('Add'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLoanStep2(BuildContext context, {required bool isDesktop}) {
    final tt = Theme.of(context).textTheme;
    final calc = _calc;
    final terms = InstallmentCalculator.presetTermsFor(
      planType: 'loan',
      presetName: _selectedPreset,
    );

    String? providerNote;
    if (_selectedPreset == 'SLoan') {
      providerNote = 'SLoan PH reference: 3–12 mos · 2.15%–4.45%/mo interest · 0% admin fee (adjust to match your app offer).';
    } else if (_selectedPreset == 'GLoan') {
      providerNote = 'GLoan PH reference: 1–24 mos · 1.59%–6.99%/mo interest · 3%–5% processing fee deducted upfront.';
    }

    return OrchardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _StepBadgeHeader(
            step: '2',
            title: 'Loan Amount & Plan',
            trailing: 'Principal & terms',
          ),
          if (providerNote != null) ...[
            const SizedBox(height: 12),
            _InfoBanner(icon: Icons.info_outline, text: providerNote),
          ],
          const SizedBox(height: 14),
          Text('How much are you borrowing (principal)?', style: tt.labelLarge),
          const SizedBox(height: 6),
          TextField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: LoanOwnerTheme.monoMd(context),
            onChanged: (_) => setState(_onPlanInputChanged),
            decoration: const InputDecoration(prefixText: '₱ ', hintText: '5000.00'),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final amt in const [5000.0, 10000.0, 15000.0, 40000.0, 50000.0])
                OrchardFilterChip(
                  label: formatPeso(amt),
                  selected: _rawAmount == amt,
                  onTap: () => setState(() {
                    _amountController.text = formatPesoInput(amt);
                    _onPlanInputChanged();
                  }),
                ),
            ],
          ),
          const SizedBox(height: 18),
          _buildTermSelector(context, terms: terms, isDesktop: isDesktop),
          const SizedBox(height: 16),
          _buildMonthlyAndRatesSection(context, showFeeMode: true),
          const SizedBox(height: 16),
          _buildDueDateRow(context, label: 'First due date'),
          const SizedBox(height: 16),
          _buildSummaryBox(context, calc),
          const SizedBox(height: 18),
          _buildProductsItemizer(
            context,
            title: 'Items & credit shares (optional)',
            subtitle: 'Add products or a friend\'s borrow (e.g. a tablet) to auto-total your loan',
          ),
        ],
      ),
    );
  }

  Widget _buildSpayLaterStep2(BuildContext context, {required bool isDesktop}) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final calc = _calc;
    final terms = InstallmentCalculator.presetTermsFor(planType: 'spaylater');

    return OrchardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _StepBadgeHeader(
            step: '2',
            title: 'PayLater Order & Plan',
            trailing: 'Buy now, pay later',
          ),
          const SizedBox(height: 12),
          _InfoBanner(
            icon: Icons.shopping_bag_outlined,
            text: _isShopee
                ? 'Use the terms on your Shopee SPayLater bill. The estimated statement date is 10 days before payment is due.'
                : 'Enter the installment amount, fees and due date shown by $_providerLabel. Bills are grouped by due month.',
          ),
          const SizedBox(height: 16),
          _buildProductsItemizer(
            context,
            title: 'Products in this order',
            subtitle: 'Add the items you bought with $_providerLabel',
          ),
          const SizedBox(height: 14),
          Text('Order subtotal / product price', style: tt.labelLarge),
          const SizedBox(height: 6),
          TextField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: LoanOwnerTheme.monoMd(context),
            onChanged: (_) => setState(_onPlanInputChanged),
            decoration: const InputDecoration(prefixText: '₱ ', hintText: '3000.00'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Shipping fee (opt.)', style: tt.labelMedium),
                    const SizedBox(height: 4),
                    TextField(
                      controller: _shippingController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: LoanOwnerTheme.monoSm(context),
                      onChanged: (_) => setState(_onPlanInputChanged),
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
                    Text('Voucher / coins (opt.)', style: tt.labelMedium),
                    const SizedBox(height: 4),
                    TextField(
                      controller: _voucherController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: LoanOwnerTheme.monoSm(context),
                      onChanged: (_) => setState(_onPlanInputChanged),
                      decoration: const InputDecoration(prefixText: '-₱ ', hintText: '0'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // 0% Interest Promo Switch
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: _isZeroInterest
                  ? cs.secondaryContainer.withValues(alpha: 0.45)
                  : cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
              border: Border.all(
                color: _isZeroInterest ? cs.secondary : cs.outlineVariant,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.local_offer_outlined,
                  size: 18,
                  color: _isZeroInterest ? cs.secondary : cs.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('0% Interest Promo', style: tt.titleSmall),
                      Text(
                        'Turn on if your order has no interest',
                        style: tt.bodySmall,
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _isZeroInterest,
                  onChanged: (v) => setState(() {
                    _isZeroInterest = v;
                    _monthlyOverride = false;
                    _onPlanInputChanged();
                  }),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _buildTermSelector(context, terms: terms, isDesktop: isDesktop),
          const SizedBox(height: 16),
          _buildMonthlyAndRatesSection(context, showFeeMode: false),
          const SizedBox(height: 16),
          if (_isShopee) ...[
            Text('SPayLater monthly due day', style: tt.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final day in const [5, 15])
                  OrchardFilterChip(
                    label: '${formatOrdinalDay(day)} of month',
                    selected: _billingDay == day,
                    onTap: () => setState(() {
                      _billingDay = day;
                      _firstDueDate = InstallmentCalculator.suggestFirstSpayLaterDueDate(day);
                    }),
                  ),
                OrchardFilterChip(
                  label: 'Custom (${formatOrdinalDay(_billingDay)})',
                  selected: _billingDay != 5 && _billingDay != 15,
                  onTap: _pickFirstDueDate,
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          _buildDueDateRow(context, label: 'First billing due date'),
          if (_isShopee) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.receipt_long_outlined, size: 15, color: cs.tertiary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Statement generated: ${formatMonthDayYear(_statementDateIso)} (10 days before due)',
                    style: tt.bodySmall?.copyWith(color: cs.tertiary),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          _buildSummaryBox(context, calc),
        ],
      ),
    );
  }

  Widget _buildSavingsStep2(BuildContext context, {required bool isDesktop}) {
    final tt = Theme.of(context).textTheme;
    final calc = _calc;
    final terms = InstallmentCalculator.presetTermsFor(planType: 'savings');

    return OrchardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _StepBadgeHeader(
            step: '2',
            title: 'Savings Goal & Pace',
            trailing: 'Target to grow',
          ),
          const SizedBox(height: 14),
          Text('What is your savings target?', style: tt.labelLarge),
          const SizedBox(height: 6),
          TextField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: LoanOwnerTheme.monoMd(context),
            onChanged: (_) => setState(_onPlanInputChanged),
            decoration: const InputDecoration(prefixText: '₱ ', hintText: '15000'),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final amt in const [5000.0, 10000.0, 15000.0, 40000.0, 50000.0])
                OrchardFilterChip(
                  label: formatPeso(amt),
                  selected: _rawAmount == amt,
                  onTap: () => setState(() {
                    _amountController.text = formatPesoInput(amt);
                    _onPlanInputChanged();
                  }),
                ),
            ],
          ),
          const SizedBox(height: 18),
          SavingsPaceSelector(
            monthly: _monthlySavings,
            onChanged: (monthly) => setState(() {
              _monthlySavings = monthly;
              _syncAutoMonthlyText();
            }),
          ),
          if (_monthlySavings) ...[
            const SizedBox(height: 16),
            _buildTermSelector(context, terms: terms, isDesktop: isDesktop),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Planned monthly deposit (₱)', style: tt.labelLarge),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _monthlyController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: LoanOwnerTheme.monoMd(context),
                        onChanged: (_) => setState(() => _monthlyOverride = true),
                        decoration: const InputDecoration(prefixText: '₱ ', hintText: '2500'),
                      ),
                    ],
                  ),
                ),
                if (_monthlyOverride) ...[
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 22),
                    child: TextButton(
                      onPressed: () => setState(() {
                        _monthlyOverride = false;
                        _syncAutoMonthlyText();
                      }),
                      child: const Text('Auto'),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            _buildDueDateRow(context, label: 'Target goal date'),
          ],
          const SizedBox(height: 16),
          _buildSummaryBox(context, calc),
          const SizedBox(height: 18),
          _buildProductsItemizer(
            context,
            title: 'Goal items breakdown (optional)',
            subtitle: 'Add items to auto-total your savings target',
          ),
        ],
      ),
    );
  }

  Widget _buildTermSelector(
    BuildContext context, {
    required List<int> terms,
    required bool isDesktop,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final heading = switch (_planType) {
      'spaylater' => 'Choose an installment option',
      'savings' => 'Choose target saving timeline',
      _ => 'Choose repayment term',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(heading, style: tt.titleSmall),
        const SizedBox(height: 4),
        Text(
          'Pick a term below, or enter your own monthly amount from the app.',
          style: tt.bodySmall,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final months in terms)
              _InstallmentOptionCard(
                width: isDesktop ? 166 : 148,
                title: _isShopee && months == 1
                    ? 'Pay Next Month'
                    : months == 1
                        ? '1 Month'
                        : '$months Months',
                calc: _calcForTerm(months),
                isSavings: _planType == 'savings',
                isZeroPromo: _planType == 'spaylater' && _isZeroInterest,
                selected: !_useCustomTerm && _termMonths == months,
                onTap: () => setState(() {
                  _useCustomTerm = false;
                  _termMonths = months;
                  _monthlyOverride = false;
                  if (_planType == 'savings') {
                    final now = DateTime.now();
                    _firstDueDate = InstallmentCalculator.addMonthsClamped(
                      DateTime(now.year, now.month, now.day),
                      months,
                      now.day,
                    );
                    _billingDay = _firstDueDate.day;
                  }
                  _onPlanInputChanged();
                }),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            OrchardFilterChip(
              label: 'Custom months',
              selected: _useCustomTerm,
              onTap: () => setState(() {
                _useCustomTerm = !_useCustomTerm;
                if (_useCustomTerm && _customTermController.text.isEmpty) {
                  _customTermController.text = '$_termMonths';
                }
                _onPlanInputChanged();
              }),
            ),
            if (_useCustomTerm) ...[
              const SizedBox(width: 10),
              SizedBox(
                width: 110,
                child: TextField(
                  controller: _customTermController,
                  keyboardType: TextInputType.number,
                  style: LoanOwnerTheme.monoSm(context),
                  onChanged: (_) => setState(_onPlanInputChanged),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'e.g. 4',
                    suffixText: 'mos',
                    suffixStyle: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildMonthlyAndRatesSection(BuildContext context, {required bool showFeeMode}) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final rateDisabled = _planType == 'spaylater' && _isZeroInterest;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('Monthly payment (₱/mo)', style: tt.labelLarge),
                      const SizedBox(width: 6),
                      if (_monthlyOverride)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: cs.primaryContainer.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                          ),
                          child: Text(
                            'Custom',
                            style: tt.labelSmall?.copyWith(color: cs.primary, fontSize: 10),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _monthlyController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: LoanOwnerTheme.monoMd(context),
                    onChanged: (_) => setState(() {
                      _monthlyOverride = true;
                      _rebalanceOwnersFromProductsOrTotal();
                    }),
                    decoration: const InputDecoration(
                      prefixText: '₱ ',
                      hintText: 'Auto-calculated',
                    ),
                  ),
                ],
              ),
            ),
            if (_monthlyOverride) ...[
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () => setState(() {
                  _monthlyOverride = false;
                  _onPlanInputChanged();
                }),
                child: const Text('Auto from rate'),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Monthly interest (%)', style: tt.labelMedium),
                  const SizedBox(height: 4),
                  TextField(
                    controller: _interestController,
                    enabled: !rateDisabled,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: LoanOwnerTheme.monoSm(context),
                    onChanged: (_) => setState(() {
                      _monthlyOverride = false;
                      _onPlanInputChanged();
                    }),
                    decoration: InputDecoration(
                      suffixText: '%/mo',
                      hintText: _isShopee ? '3.95' : '0',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _isShopee ? 'Processing / DST (%)' : 'Processing fee (%)',
                    style: tt.labelMedium,
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: _feeController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: LoanOwnerTheme.monoSm(context),
                    onChanged: (_) => setState(() {
                      _monthlyOverride = false;
                      if (_parseDouble(_feeController) > 0 && _feeMode == 'none') {
                        _feeMode = _planType == 'spaylater' ? 'added' : 'deducted';
                      }
                      _onPlanInputChanged();
                    }),
                    decoration: const InputDecoration(
                      suffixText: '%',
                      hintText: '0',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (showFeeMode && _feeRate > 0) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              OrchardFilterChip(
                label: 'Deducted from cash',
                selected: _effectiveFeeMode == 'deducted',
                onTap: () => setState(() {
                  _feeMode = 'deducted';
                  _onPlanInputChanged();
                }),
              ),
              OrchardFilterChip(
                label: 'Added to total payable',
                selected: _effectiveFeeMode == 'added',
                onTap: () => setState(() {
                  _feeMode = 'added';
                  _onPlanInputChanged();
                }),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildDueDateRow(BuildContext context, {required String label}) {
    final tt = Theme.of(context).textTheme;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: tt.labelLarge),
              const SizedBox(height: 2),
              Text(formatMonthDayYear(_firstDueIso), style: LoanOwnerTheme.monoMd(context)),
            ],
          ),
        ),
        OutlinedButton.icon(
          onPressed: _pickFirstDueDate,
          icon: const Icon(Icons.calendar_today_outlined, size: 16),
          label: const Text('Change date'),
        ),
      ],
    );
  }

  Widget _buildSummaryBox(BuildContext context, InstallmentCalculation calc) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_planType == 'spaylater') ...[
            _SummaryRow(label: 'Items subtotal', value: formatPeso(_rawAmount)),
            if (_shippingFee > 0)
              _SummaryRow(label: 'Shipping fee', value: '+${formatPeso(_shippingFee)}'),
            if (_voucherDiscount > 0)
              _SummaryRow(
                label: 'Voucher / coins',
                value: '-${formatPeso(_voucherDiscount)}',
                valueColor: cs.secondary,
              ),
            _SummaryRow(label: 'Amount financed', value: formatPeso(_financedPrincipal)),
          ] else if (_planType == 'loan') ...[
            _SummaryRow(label: 'Amount borrowed', value: formatPeso(_financedPrincipal)),
          ] else ...[
            _SummaryRow(label: 'Savings target', value: formatPeso(calc.totalPayable)),
          ],
          if (_planType != 'savings') ...[
            if (calc.isCustomMonthly)
              _SummaryRow(
                label: 'Custom plan',
                value: '${calc.termMonths} × ${formatPeso(calc.monthlyDue)}',
              ),
            if (calc.totalInterest > 0)
              _SummaryRow(
                label: calc.isCustomMonthly
                    ? 'Implied interest (~${formatRate(calc.impliedMonthlyRate)}/mo)'
                    : 'Interest (${formatRate(calc.effectiveInterestRate)}/mo × ${calc.termMonths})',
                value: '+${formatPeso(calc.totalInterest)}',
              )
            else if (_planType == 'spaylater' && _isZeroInterest)
              _SummaryRow(
                label: 'Interest (0% promo)',
                value: '₱0',
                valueColor: cs.secondary,
              ),
            if (calc.processingFeeAmount > 0)
              _SummaryRow(
                label: calc.processingFeeMode == 'deducted'
                    ? 'Processing fee (${formatRate(calc.processingFeeRate)}, deducted)'
                    : 'Processing fee (${formatRate(calc.processingFeeRate)}, spread)',
                value: calc.processingFeeMode == 'deducted'
                    ? '-${formatPeso(calc.processingFeeAmount)}'
                    : '+${formatPeso(calc.processingFeeAmount)}',
              ),
            if (calc.processingFeeMode == 'deducted' && calc.processingFeeAmount > 0)
              _SummaryRow(
                label: 'Net cash received',
                value: formatPeso(calc.netDisbursed),
                valueColor: cs.secondary,
                bold: true,
              ),
          ],
          const Divider(height: 16),
          if (_flexibleSavings)
            _SummaryRow(label: 'Deposits', value: 'Anytime', valueColor: cs.secondary, bold: true)
          else
            _SummaryRow(
              label: _planType == 'savings' ? 'Planned monthly deposit' : 'Monthly installment',
              value: calc.monthlyDue > 0 ? '${formatPeso(calc.monthlyDue)} / mo' : '—',
              valueColor: cs.primary,
              bold: true,
            ),
          if (_planType != 'savings')
            _SummaryRow(
              label: 'Total payable',
              value: formatPeso(calc.totalPayable),
              bold: true,
            ),
          if (calc.belowPrincipal && _financedPrincipal > 0) ...[
            const SizedBox(height: 8),
            Text(
              'Note: ${formatPeso(calc.totalPayable)} total (${calc.termMonths} × ${formatPeso(calc.monthlyDue)}) is below ${formatPeso(_financedPrincipal)}. Double-check your monthly payment or term.',
              style: tt.bodySmall?.copyWith(color: cs.error),
            ),
          ],
          if (_isShopee) ...[
            const SizedBox(height: 6),
            Text(
              'Late payment fee reference: 2.5%–5%/mo on overdue amounts (not added unless missed).',
              style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProductsItemizer(
    BuildContext context, {
    required String title,
    required String subtitle,
  }) {
    final controller = LoanOwnerScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final self = controller.caretakers.where((c) => c.isSelf).firstOrNull;
    final activeOwnerId = _selectedProductOwnerId ?? self?.id;

    return Column(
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
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: tt.titleSmall),
                  Text(subtitle, style: tt.bodySmall),
                ],
              ),
              Text(
                '${_products.length} ${_products.length == 1 ? 'item' : 'items'} · ${formatPeso(_products.fold<double>(0.0, (s, p) => s + p.amount))}',
                style: LoanOwnerTheme.monoSm(context, color: cs.primary),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final p in _products)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: Row(
              children: [
                OwnerAvatarBubble(
                  initials: p.caretakerInitials,
                  tone: p.caretakerColorTone,
                  size: 26,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.name, style: tt.bodyMedium),
                      Text(
                        'For ${p.caretakerName}',
                        style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Text(formatPeso(p.amount), style: LoanOwnerTheme.monoSm(context)),
                const SizedBox(width: 6),
                InkWell(
                  onTap: () => setState(() {
                    _products.remove(p);
                    _recalculateFromProducts();
                  }),
                  child: Icon(Icons.close, size: 18, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
        const SizedBox(height: 6),
        Text('Who is this product for?', style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final ct in controller.caretakers)
              OrchardFilterChip(
                label: ct.isSelf ? 'You (${ct.initials})' : ct.name,
                selected: activeOwnerId == ct.id,
                onTap: () => setState(() => _selectedProductOwnerId = ct.id),
              ),
            OrchardFilterChip(
              label: '+ New Person',
              icon: Icons.person_add_outlined,
              selected: _showQuickPersonAdd,
              onTap: () => setState(() => _showQuickPersonAdd = !_showQuickPersonAdd),
            ),
          ],
        ),
        if (_showQuickPersonAdd) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _quickProductPersonController,
                  onSubmitted: (_) => _addQuickProductPerson(controller),
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Friend\'s name (e.g. Carlo)',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: () => _addQuickProductPerson(controller),
                child: const Text('Add'),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, box) {
            final nameField = TextField(
              controller: _productNameController,
              decoration: const InputDecoration(hintText: 'Product (e.g. Tablet, Shoes)'),
            );
            final qtyField = SizedBox(
              width: 60,
              child: TextField(
                controller: _productQtyController,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                decoration: const InputDecoration(hintText: '1', prefixText: '×'),
              ),
            );
            final priceField = TextField(
              controller: _productAmountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onSubmitted: (_) => _addProduct(controller),
              decoration: const InputDecoration(prefixText: '₱ ', hintText: '1500.00'),
            );
            final addBtn = OutlinedButton(
              onPressed: () => _addProduct(controller),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
              child: const Text('+ Add'),
            );
            if (box.maxWidth < 420) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  nameField,
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      qtyField,
                      const SizedBox(width: 6),
                      Expanded(child: priceField),
                      const SizedBox(width: 6),
                      addBtn,
                    ],
                  ),
                ],
              );
            }
            return Row(
              children: [
                Expanded(flex: 4, child: nameField),
                const SizedBox(width: 6),
                qtyField,
                const SizedBox(width: 6),
                Expanded(flex: 3, child: priceField),
                const SizedBox(width: 6),
                addBtn,
              ],
            );
          },
        ),
      ],
    );
  }
}

class _InstallmentOptionCard extends StatelessWidget {
  const _InstallmentOptionCard({
    required this.width,
    required this.title,
    required this.calc,
    required this.isSavings,
    required this.isZeroPromo,
    required this.selected,
    required this.onTap,
  });

  final double width;
  final String title;
  final InstallmentCalculation calc;
  final bool isSavings;
  final bool isZeroPromo;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return SizedBox(
      width: width,
      child: OrchardCard(
        onTap: onTap,
        padding: const EdgeInsets.all(11),
        borderRadius: LoanOwnerRadius.lg,
        backgroundColor: selected
            ? cs.primaryContainer.withValues(alpha: 0.14)
            : cs.surfaceContainerLowest,
        borderColor: selected ? cs.primary : cs.outlineVariant,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: tt.labelLarge?.copyWith(
                      color: selected ? cs.primary : cs.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (selected) Icon(Icons.check_circle, size: 15, color: cs.primary),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              calc.monthlyDue > 0
                  ? (calc.termMonths == 1
                      ? formatPeso(calc.totalPayable)
                      : '${formatPeso(calc.monthlyDue)}/mo')
                  : '—',
              style: LoanOwnerTheme.monoMd(
                context,
                color: selected ? cs.primary : cs.onSurface,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              isSavings
                  ? 'Goal ${formatPeso(calc.totalPayable)}'
                  : isZeroPromo
                      ? '0% · ${formatPeso(calc.totalPayable)}'
                      : calc.totalExtraCost > 0
                          ? 'Total ${formatPeso(calc.totalPayable)}'
                          : 'No interest',
              style: tt.labelSmall?.copyWith(
                color: isZeroPromo ? cs.secondary : cs.onSurfaceVariant,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: cs.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.bold = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: bold ? tt.titleSmall : tt.bodySmall,
            ),
          ),
          Text(
            value,
            style: (bold ? LoanOwnerTheme.monoMd(context) : LoanOwnerTheme.monoSm(context))
                .copyWith(color: valueColor),
          ),
        ],
      ),
    );
  }
}


class _StepBadgeHeader extends StatelessWidget {
  const _StepBadgeHeader({
    required this.step,
    required this.title,
    required this.trailing,
  });

  final String step;
  final String title;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: cs.primary,
            shape: BoxShape.circle,
          ),
          child: Text(
            step,
            style: tt.labelMedium?.copyWith(color: cs.onPrimary),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(title, style: tt.titleLarge)),
        if (trailing.isNotEmpty) Text(trailing, style: tt.bodySmall),
      ],
    );
  }
}

class _CaretakerShareRow extends StatefulWidget {
  const _CaretakerShareRow({
    required this.caretaker,
    required this.included,
    required this.shareAmount,
    required this.onToggle,
    required this.onShareChanged,
  });

  final Caretaker caretaker;
  final bool included;
  final double shareAmount;
  final VoidCallback onToggle;
  final ValueChanged<double> onShareChanged;

  @override
  State<_CaretakerShareRow> createState() => _CaretakerShareRowState();
}

class _CaretakerShareRowState extends State<_CaretakerShareRow> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: formatPesoInput(widget.shareAmount));
  }

  @override
  void didUpdateWidget(covariant _CaretakerShareRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final currentParsed = parsePesos(_controller.text);
    if (widget.shareAmount != oldWidget.shareAmount && currentParsed != widget.shareAmount) {
      final formatted = formatPesoInput(widget.shareAmount);
      _controller.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: widget.included ? cs.surfaceContainerLow : cs.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
        border: Border.all(
          color: widget.included ? cs.primary.withValues(alpha: 0.45) : cs.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          OwnerAvatarBubble(
            initials: widget.caretaker.initials,
            tone: widget.caretaker.colorTone,
            size: 34,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.caretaker.name, style: tt.titleSmall),
                Text(
                  widget.caretaker.isSelf
                      ? 'Primary caretaker'
                      : 'Co-owner · ${widget.caretaker.roleTitle}',
                  style: tt.bodySmall,
                ),
              ],
            ),
          ),
          if (widget.included) ...[
            SizedBox(
              width: 112,
              child: TextField(
                controller: _controller,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: LoanOwnerTheme.monoSm(context),
                decoration: const InputDecoration(
                  isDense: true,
                  prefixText: '₱ ',
                  contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                ),
                onChanged: (v) => widget.onShareChanged(parsePesos(v)),
              ),
            ),
            if (!widget.caretaker.isSelf) ...[
              const SizedBox(width: 6),
              IconButton(
                onPressed: widget.onToggle,
                icon: const Icon(Icons.close, size: 18),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ] else
            OutlinedButton(
              onPressed: widget.onToggle,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              child: const Text('+ Add'),
            ),
        ],
      ),
    );
  }
}
