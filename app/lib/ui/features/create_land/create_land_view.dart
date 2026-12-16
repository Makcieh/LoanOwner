import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../domain/models/models.dart';
import '../../core/theme/loanowner_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/floating_land_island.dart';
import '../../core/widgets/tactile_components.dart';

class CreateLandView extends StatefulWidget {
  const CreateLandView({super.key});

  @override
  State<CreateLandView> createState() => _CreateLandViewState();
}

class _CreateLandViewState extends State<CreateLandView> {
  final _nameController = TextEditingController();
  final _customLoanController = TextEditingController();
  final _purposeController = TextEditingController();
  final _amountController = TextEditingController();
  final _productNameController = TextEditingController();
  final _productAmountController = TextEditingController();
  final _inviteNameController = TextEditingController();

  String _selectedPreset = '';
  String _selectedStructure = 'farm';
  final List<LandProduct> _products = [];

  // caretakerId -> assigned peso share
  final Map<String, int> _ownerShares = {};
  bool _initializedOwners = false;
  bool _submitting = false;
  bool _plantedSuccess = false;

  @override
  void dispose() {
    _nameController.dispose();
    _customLoanController.dispose();
    _purposeController.dispose();
    _amountController.dispose();
    _productNameController.dispose();
    _productAmountController.dispose();
    _inviteNameController.dispose();
    super.dispose();
  }

  void _ensureOwnerDefaults(LoanOwnerController controller) {
    if (_initializedOwners) return;
    _initializedOwners = true;
    final self = controller.caretakers.where((c) => c.isSelf).firstOrNull;
    if (self != null) {
      _ownerShares[self.id] = _totalAmount;
    }
  }

  int get _totalAmount =>
      int.tryParse(_amountController.text.replaceAll(',', '').trim()) ?? 0;

  int get _assignedTotal => _ownerShares.values.fold<int>(0, (s, v) => s + v);

  String get _effectiveLandName {
    if (_selectedPreset == 'Custom / Other' && _customLoanController.text.trim().isNotEmpty) {
      return _customLoanController.text.trim();
    }
    return _nameController.text.trim().isEmpty ? 'New Land' : _nameController.text.trim();
  }

  void _recalculateFromProducts() {
    if (_products.isEmpty) return;
    final sum = _products.fold<int>(0, (s, p) => s + p.amount);
    _amountController.text = '$sum';
    _rebalanceFirstOwner(sum);
  }

  void _rebalanceFirstOwner(int newTotal) {
    if (_ownerShares.length == 1) {
      final onlyKey = _ownerShares.keys.first;
      _ownerShares[onlyKey] = newTotal;
    }
  }

  void _splitEvenly() {
    if (_ownerShares.isEmpty) return;
    final total = _totalAmount;
    final keys = _ownerShares.keys.toList();
    final each = total ~/ keys.length;
    final remainder = total - each * keys.length;
    setState(() {
      for (var i = 0; i < keys.length; i++) {
        _ownerShares[keys[i]] = each + (i == 0 ? remainder : 0);
      }
    });
  }

  void _addProduct() {
    final name = _productNameController.text.trim();
    final amt = int.tryParse(_productAmountController.text.replaceAll(',', '').trim()) ?? 0;
    if (name.isEmpty || amt <= 0) return;
    setState(() {
      _products.add(LandProduct(id: 'prod_${DateTime.now().millisecondsSinceEpoch}', name: name, amount: amt));
      _productNameController.clear();
      _productAmountController.clear();
      _recalculateFromProducts();
    });
  }

  Future<void> _inviteInline(LoanOwnerController controller) async {
    final name = _inviteNameController.text.trim();
    if (name.length < 2) return;
    final ct = await controller.inviteCaretaker(name);
    setState(() {
      _inviteNameController.clear();
      _ownerShares[ct.id] = 0;
    });
  }

  Future<void> _submit(LoanOwnerController controller) async {
    if (_nameController.text.trim().isEmpty && _customLoanController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a name for your land.')),
      );
      return;
    }
    if (_totalAmount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a loan or savings target amount above ₱0.')),
      );
      return;
    }
    setState(() => _submitting = true);

    final selectedOwners = <LandOwnerShare>[];
    for (final ct in controller.caretakers) {
      if (_ownerShares.containsKey(ct.id)) {
        selectedOwners.add(
          LandOwnerShare(
            id: 'new_${ct.id}',
            caretakerId: ct.id,
            name: ct.isSelf ? 'You' : ct.name,
            initials: ct.initials,
            roleLabel: ct.roleTitle,
            avatarKey: ct.avatarKey,
            colorTone: ct.colorTone,
            isSelf: ct.isSelf,
            shareAmount: _ownerShares[ct.id] ?? 0,
            paidAmount: 0,
          ),
        );
      }
    }

    final due = DateTime.now().add(const Duration(days: 30));
    final dueIso =
        '${due.year}-${due.month.toString().padLeft(2, '0')}-${due.day.toString().padLeft(2, '0')}';

    await controller.createLand(
      name: _effectiveLandName,
      purpose: _purposeController.text.trim().isEmpty
          ? 'General Goal'
          : _purposeController.text.trim(),
      category: _selectedStructure == 'orchard'
          ? 'savings'
          : selectedOwners.length > 1
              ? 'shared'
              : 'my_lands',
      structureType: _selectedStructure,
      totalAmount: _totalAmount,
      dueDate: dueIso,
      products: List<LandProduct>.from(_products),
      owners: selectedOwners,
    );

    if (!mounted) return;
    setState(() {
      _submitting = false;
      _plantedSuccess = true;
    });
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
            _CreateLandHeader(isDesktop: isDesktop),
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
                              _buildLivePreviewCard(context, controller, showCta: false),
                              const SizedBox(height: 16),
                              _buildStepsColumn(context, controller, isDesktop: false),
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
    final activeOwners = controller.caretakers
        .where((c) => _ownerShares.containsKey(c.id))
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
            shareAmount: _ownerShares[c.id] ?? 0,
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
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(_effectiveLandName, style: tt.headlineSmall),
                    const StageBadge(stage: 1, label: 'Poor', compact: true),
                  ],
                ),
              ),
              OwnerAvatarStack(owners: activeOwners, size: 28),
            ],
          ),
          const SizedBox(height: 8),
          FloatingLandIsland(
            structureType: _selectedStructure,
            stage: 1,
            owners: activeOwners,
            height: 150,
          ),
          const SizedBox(height: 8),
          Text(
            '${formatPeso(_totalAmount)} · ${structureDisplayName(_selectedStructure)} · ${_purposeController.text.isEmpty ? 'General' : _purposeController.text}',
            style: LoanOwnerTheme.monoSm(context, color: cs.onSurface),
          ),
          const SizedBox(height: 4),
          Text(
            'Starts at Stage 1 · ${activeOwners.length} ${activeOwners.length == 1 ? 'person' : 'people'}',
            style: tt.bodySmall,
          ),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: _submitting ? null : () => _submit(controller),
          icon: const Icon(Icons.add_location_alt, size: 18),
          label: Text(_submitting ? 'Planting...' : 'Claim & Plant Land'),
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
                    'Land planted! Ready on your Land Map.',
                    style: tt.labelMedium?.copyWith(color: cs.onSecondaryContainer),
                  ),
                ),
                TextButton(
                  onPressed: () => context.go('/'),
                  child: const Text('View Map'),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Step 1: What is this Loan?
        OrchardCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _StepBadgeHeader(
                step: '1',
                title: 'What is this Loan?',
                trailing: 'Name & land',
              ),
              const SizedBox(height: 14),
              Text('Name your loan or savings land', style: tt.labelLarge),
              const SizedBox(height: 6),
              TextField(
                controller: _nameController,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'e.g. SLoan, GLoan, Home Loan',
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in const ['SLoan', 'GLoan', 'Car Loan', 'Home Goal', 'Custom / Other'])
                    OrchardFilterChip(
                      label: preset,
                      selected: _selectedPreset == preset,
                      onTap: () {
                        setState(() {
                          _selectedPreset = preset;
                          if (preset != 'Custom / Other') {
                            _nameController.text = preset;
                          }
                          if (preset == 'GLoan') _selectedStructure = 'hotel';
                          if (preset == 'Home Goal') _selectedStructure = 'house';
                          if (preset == 'SLoan') _selectedStructure = 'farm';
                        });
                      },
                    ),
                ],
              ),
              if (_selectedPreset == 'Custom / Other') ...[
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
              const SizedBox(height: 14),
              Text('Purpose of Loan', style: tt.labelLarge),
              const SizedBox(height: 6),
              TextField(
                controller: _purposeController,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'e.g. Bills, Business, Home Repair',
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
                    Wrap(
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
                                Text(stage.$2, style: tt.labelSmall),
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

        // Step 2: Loan Amount & Per-Product Itemizer
        OrchardCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _StepBadgeHeader(
                step: '2',
                title: 'Loan Amount',
                trailing: 'Target to clear',
              ),
              const SizedBox(height: 12),
              Text('How much is the loan or goal?', style: tt.labelLarge),
              const SizedBox(height: 6),
              TextField(
                controller: _amountController,
                keyboardType: TextInputType.number,
                style: LoanOwnerTheme.monoMd(context),
                onChanged: (_) => setState(() => _rebalanceFirstOwner(_totalAmount)),
                decoration: const InputDecoration(prefixText: '₱ ', hintText: '15000'),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final amt in const [5000, 15000, 40000, 50000])
                    OrchardFilterChip(
                      label: formatPeso(amt),
                      selected: _totalAmount == amt,
                      onTap: () => setState(() {
                        _amountController.text = '$amt';
                        _rebalanceFirstOwner(amt);
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Items breakdown (optional)', style: tt.titleSmall),
                      Text('Add products to auto-total your loan', style: tt.bodySmall),
                    ],
                  ),
                  Text(
                    '${_products.length} items · ${formatPeso(_products.fold<int>(0, (s, p) => s + p.amount))}',
                    style: LoanOwnerTheme.monoSm(context, color: cs.primary),
                  ),
                ],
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
                      Expanded(child: Text(p.name, style: tt.bodyMedium)),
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
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _productNameController,
                      decoration: const InputDecoration(hintText: 'Product (e.g. Shoes)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _productAmountController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(prefixText: '₱ ', hintText: '1500'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _addProduct,
                    child: const Text('+ Add'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Step 3: Add the People
        OrchardCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: _StepBadgeHeader(
                      step: '3',
                      title: 'Add the People',
                      trailing: '',
                    ),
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
                  shareAmount: _ownerShares[ct.id] ?? 0,
                  onToggle: () {
                    setState(() {
                      if (_ownerShares.containsKey(ct.id)) {
                        if (!ct.isSelf) _ownerShares.remove(ct.id);
                      } else {
                        _ownerShares[ct.id] = 0;
                      }
                    });
                  },
                  onShareChanged: (val) => setState(() => _ownerShares[ct.id] = val),
                ),
                const SizedBox(height: 8),
              ],
              const Divider(height: 20),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text('Total assigned', style: tt.titleSmall),
                  Text(
                    '${formatPeso(_assignedTotal)} / ${formatPeso(_totalAmount)}',
                    style: LoanOwnerTheme.monoMd(
                      context,
                      color: _assignedTotal == _totalAmount ? cs.secondary : cs.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inviteNameController,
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
}

class _CreateLandHeader extends StatelessWidget {
  const _CreateLandHeader({required this.isDesktop});

  final bool isDesktop;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 28 : 16, vertical: 14),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      child: Row(
        children: [
          if (!isDesktop) ...[
            IconButton(
              onPressed: () => context.go('/'),
              icon: const Icon(Icons.arrow_back),
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Claim New Land', style: isDesktop ? tt.headlineLarge : tt.headlineSmall),
                Text(
                  isDesktop
                      ? 'Set up a new loan or savings plot, pick what grows, and assign co-owners.'
                      : 'Starts at Stage 1 · Poor',
                  style: tt.bodySmall,
                ),
              ],
            ),
          ),
          if (isDesktop)
            OutlinedButton.icon(
              onPressed: () => context.go('/'),
              icon: const Icon(Icons.arrow_back, size: 16),
              label: const Text('Back to Map'),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: cs.surfaceContainer,
                borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
              ),
              child: Text('3 Steps', style: tt.labelMedium),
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

class _CaretakerShareRow extends StatelessWidget {
  const _CaretakerShareRow({
    required this.caretaker,
    required this.included,
    required this.shareAmount,
    required this.onToggle,
    required this.onShareChanged,
  });

  final Caretaker caretaker;
  final bool included;
  final int shareAmount;
  final VoidCallback onToggle;
  final ValueChanged<int> onShareChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: included ? cs.surfaceContainerLow : cs.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
        border: Border.all(color: included ? cs.primary.withValues(alpha: 0.45) : cs.outlineVariant),
      ),
      child: Row(
        children: [
          OwnerAvatarBubble(initials: caretaker.initials, tone: caretaker.colorTone, size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(caretaker.name, style: tt.titleSmall),
                Text(
                  caretaker.isSelf ? 'Primary caretaker' : 'Co-owner · ${caretaker.roleTitle}',
                  style: tt.bodySmall,
                ),
              ],
            ),
          ),
          if (included) ...[
            SizedBox(
              width: 105,
              child: TextFormField(
                key: ValueKey('${caretaker.id}_$shareAmount'),
                initialValue: '$shareAmount',
                keyboardType: TextInputType.number,
                style: LoanOwnerTheme.monoSm(context),
                decoration: const InputDecoration(
                  isDense: true,
                  prefixText: '₱ ',
                  contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                ),
                onChanged: (v) => onShareChanged(int.tryParse(v.replaceAll(',', '').trim()) ?? 0),
              ),
            ),
            if (!caretaker.isSelf) ...[
              const SizedBox(width: 6),
              IconButton(
                onPressed: onToggle,
                icon: const Icon(Icons.close, size: 18),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ] else
            OutlinedButton(
              onPressed: onToggle,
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
