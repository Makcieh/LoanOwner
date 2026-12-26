import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../data/services/cloudflare_api_client.dart';
import '../../../domain/models/models.dart';
import '../../core/theme/loanowner_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/floating_land_island.dart';
import '../../core/widgets/tactile_components.dart';

class LogPaymentView extends StatefulWidget {
  const LogPaymentView({super.key, this.initialLandId});

  final String? initialLandId;

  @override
  State<LogPaymentView> createState() => _LogPaymentViewState();
}

class _LogPaymentViewState extends State<LogPaymentView> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  String? _selectedLandId;
  String? _selectedCaretakerId;
  String _selectedMethod = 'GCash';
  bool _submitting = false;
  bool _loggedSuccess = false;
  int _lastEarnedXp = 0;
  bool _initializedMethod = false;

  @override
  void initState() {
    super.initState();
    _selectedLandId = widget.initialLandId;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  double get _amount => parsePesos(_amountController.text);

  int _projectedXpFor(LandPlot land) {
    if (_amount <= 0 || land.isDone) return 0;
    final applied = math.min(_amount, land.remainingAmount);
    return (applied / 10).round().clamp(25, 10000);
  }

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final lands = controller.lands;
    final selectedLand = (_selectedLandId != null ? controller.findLand(_selectedLandId!) : null) ??
        (lands.isNotEmpty ? lands.first : null);
    final selectedPayerId =
        _selectedCaretakerId ?? (controller.caretakers.isNotEmpty ? controller.caretakers.first.id : null);

    if (selectedLand == null) {
      final isDesktop = isDesktopShell(context);
      return Column(
        children: [
          _LogPaymentHeader(isDesktop: isDesktop, projectedXp: 0),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: OrchardCard(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const FloatingLandIsland(
                          structureType: 'farm',
                          stage: 1,
                          height: 140,
                          showCaretakers: false,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No lands planted yet',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Claim your first loan or savings land before logging payments.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: () => context.go('/create'),
                          icon: const Icon(Icons.add_location_alt, size: 18),
                          label: const Text('Claim New Land'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (!_initializedMethod) {
      _initializedMethod = true;
      _selectedMethod = selectedLand.isSpayLater ? 'ShopeePay' : 'GCash';
    }

    final projectedPaid = roundPesos(
      (selectedLand.paidAmount + _amount).clamp(0.0, selectedLand.totalAmount),
    );
    final projectedStage = StageSnapshot.compute(projectedPaid, selectedLand.totalAmount);
    final projectedXp = _projectedXpFor(selectedLand);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = isDesktopShell(context);
        final useSidePreview = constraints.maxWidth >= 780;
        return Column(
          children: [
            _LogPaymentHeader(isDesktop: isDesktop, projectedXp: projectedXp),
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
                                child: _buildFormSteps(
                                  context,
                                  controller,
                                  lands,
                                  selectedLand,
                                  selectedPayerId,
                                  isDesktop: true,
                                ),
                              ),
                              const SizedBox(width: 24),
                              SizedBox(
                                width: 340,
                                child: _buildPreviewCard(
                                  context,
                                  controller,
                                  selectedLand,
                                  selectedPayerId,
                                  projectedStage,
                                  showCta: true,
                                ),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildPreviewCard(
                                context,
                                controller,
                                selectedLand,
                                selectedPayerId,
                                projectedStage,
                                showCta: false,
                              ),
                              const SizedBox(height: 16),
                              _buildFormSteps(
                                context,
                                controller,
                                lands,
                                selectedLand,
                                selectedPayerId,
                                isDesktop: false,
                              ),
                              const SizedBox(height: 18),
                              _buildConfirmCta(context, controller, selectedLand, selectedPayerId),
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

  Widget _buildPreviewCard(
    BuildContext context,
    LoanOwnerController controller,
    LandPlot land,
    String? payerId,
    StageSnapshot projected, {
    required bool showCta,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return OrchardCard(
      backgroundColor: cs.surfaceContainerLow,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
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
                        Text(land.name, style: tt.headlineSmall),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerLowest,
                            borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                            border: Border.all(color: cs.outlineVariant),
                          ),
                          child: Text('Lvl ${projected.level}', style: tt.labelSmall),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${formatPeso(land.remainingAmount)} left of ${formatPeso(land.totalAmount)}',
                      style: LoanOwnerTheme.monoSm(context, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: cs.secondaryContainer,
                  borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                ),
                child: Text(
                  '+${_projectedXpFor(land)} XP',
                  style: LoanOwnerTheme.monoSm(context, color: cs.onSecondaryContainer),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FloatingLandIsland(
            structureType: land.structureType,
            stage: projected.stage,
            owners: land.owners,
            height: 150,
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(showCta ? 'Projected Payoff' : 'Payoff Progress', style: tt.labelLarge),
                Text(
                  '${land.progressPercent}% → ${projected.percent}%',
                  style: LoanOwnerTheme.monoMd(context, color: cs.primary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          OrchardProgressBar(
            value: projected.percent / 100,
            color: projected.percent >= 100 ? cs.secondary : cs.primary,
          ),
          if (showCta) ...[
            const SizedBox(height: 18),
            _buildConfirmCta(context, controller, land, payerId),
          ],
        ],
      ),
    );
  }

  Widget _buildConfirmCta(
    BuildContext context,
    LoanOwnerController controller,
    LandPlot land,
    String? payerId,
  ) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: _submitting || _amount <= 0 || land.isDone
              ? null
              : () async {
                  setState(() {
                    _submitting = true;
                    _loggedSuccess = false;
                  });
                  try {
                    final (_, xpEarned, _) = await controller.logPayment(
                      landId: land.id,
                      caretakerId: payerId,
                      amount: _amount,
                      method: _selectedMethod,
                      referenceNote: _noteController.text.trim(),
                    );
                    if (!mounted) return;
                    setState(() {
                      _loggedSuccess = true;
                      _lastEarnedXp = xpEarned;
                      _amountController.clear();
                      _noteController.clear();
                    });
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
                },
          icon: const Icon(Icons.payments, size: 18),
          label: Text(
            land.isDone
                ? 'Already Paid Off'
                : _submitting
                    ? 'Logging...'
                    : 'Confirm & Log Payment',
          ),
        ),
        if (_loggedSuccess) ...[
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
                    'Payment logged! Earned +$_lastEarnedXp XP.',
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

  Widget _buildFormSteps(
    BuildContext context,
    LoanOwnerController controller,
    List<LandPlot> lands,
    LandPlot selectedLand,
    String? selectedPayerId, {
    required bool isDesktop,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Step 1: Select Land Plot
        OrchardCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    isDesktop ? '1. Select Land Plot' : '1. Which land are you paying?',
                    style: tt.titleLarge,
                  ),
                  Text('${lands.length} active plots', style: tt.bodySmall),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final land in lands)
                    SizedBox(
                      width: isDesktop ? 210 : 155,
                      child: OrchardCard(
                        onTap: () {
                          setState(() {
                            _selectedLandId = land.id;
                            _loggedSuccess = false;
                            _selectedMethod = land.isSpayLater ? 'ShopeePay' : _selectedMethod;
                            if (land.monthlyDue > 0 && land.remainingAmount > 0) {
                              _amountController.text = formatPesoInput(
                                math.min(land.monthlyDue, land.remainingAmount),
                              );
                            } else if (land.isDone) {
                              _amountController.clear();
                            }
                          });
                        },
                        padding: const EdgeInsets.all(10),
                        borderRadius: LoanOwnerRadius.lg,
                        backgroundColor: selectedLand.id == land.id
                            ? cs.surfaceContainerLow
                            : cs.surfaceContainerLowest,
                        borderColor:
                            selectedLand.id == land.id ? cs.primary : cs.outlineVariant,
                        child: Row(
                          children: [
                            Image.asset(
                              landStageAssetPath(land.structureType, land.stage),
                              width: 44,
                              height: 44,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => const Icon(Icons.landscape),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    land.name,
                                    style: tt.titleSmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    land.isSavings
                                        ? '${formatPeso(land.remainingAmount)} goal · ${land.progressPercent}%'
                                        : '${formatPeso(land.remainingAmount)} left · ${land.progressPercent}%',
                                    style: tt.bodySmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Step 2: Amount & Owner
        OrchardCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(isDesktop ? '2. Amount & Owner' : '2. Payment amount', style: tt.titleLarge),
                  Text('Instant XP boost', style: tt.bodySmall?.copyWith(color: cs.secondary)),
                ],
              ),
              const SizedBox(height: 12),
              Text('Amount paid', style: tt.labelLarge),
              const SizedBox(height: 6),
              TextField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: LoanOwnerTheme.monoMd(context),
                onChanged: (_) => setState(() => _loggedSuccess = false),
                decoration: const InputDecoration(prefixText: '₱ ', hintText: '5746.99'),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (selectedLand.overdueAmount > 0)
                    OrchardFilterChip(
                      label: 'Overdue (${formatPeso(selectedLand.overdueAmount)})',
                      selected: _amount == selectedLand.overdueAmount,
                      onTap: () => setState(() {
                        _loggedSuccess = false;
                        _amountController.text = formatPesoInput(selectedLand.overdueAmount);
                      }),
                    ),
                  if (selectedLand.monthlyDue > 0 &&
                      selectedLand.nextInstallmentDue < selectedLand.remainingAmount)
                    OrchardFilterChip(
                      label: 'Next Due (${formatPeso(selectedLand.nextInstallmentDue)})',
                      selected: _amount == selectedLand.nextInstallmentDue,
                      onTap: () => setState(() {
                        _loggedSuccess = false;
                        _amountController.text = formatPesoInput(selectedLand.nextInstallmentDue);
                      }),
                    ),
                  for (final preset in const [500.0, 1200.0, 2400.0])
                    OrchardFilterChip(
                      label: formatPeso(preset),
                      selected: _amount == preset,
                      onTap: () => setState(() {
                        _loggedSuccess = false;
                        _amountController.text = formatPesoInput(preset);
                      }),
                    ),
                  if (selectedLand.remainingAmount > 0)
                    OrchardFilterChip(
                      label: 'Pay Full',
                      selected: _amount == selectedLand.remainingAmount,
                      onTap: () => setState(() {
                        _loggedSuccess = false;
                        _amountController.text = formatPesoInput(selectedLand.remainingAmount);
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Who made this payment?', style: tt.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final ct in controller.caretakers)
                    OrchardFilterChip(
                      label: ct.isSelf ? 'You (${ct.initials})' : '${ct.name} (${ct.initials})',
                      selected: selectedPayerId == ct.id,
                      onTap: () => setState(() => _selectedCaretakerId = ct.id),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Step 3: Method & Receipt Proof
        OrchardCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    isDesktop ? '3. Method & Receipt Proof' : '3. Method & receipt',
                    style: tt.titleLarge,
                  ),
                  Text('Optional proof', style: tt.bodySmall),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final method in const ['GCash', 'ShopeePay', 'Maya', 'Bank Transfer', 'Cash'])
                    OrchardFilterChip(
                      label: method,
                      selected: _selectedMethod == method,
                      onTap: () => setState(() => _selectedMethod = method),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text('Reference no. or note (optional)', style: tt.labelLarge),
              const SizedBox(height: 6),
              TextField(
                controller: _noteController,
                decoration: const InputDecoration(
                  hintText: 'e.g. ShopeePay / GCash Ref #904821',
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Save a transaction reference number above for your records. Receipt image uploads are not yet supported.',
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LogPaymentHeader extends StatelessWidget {
  const _LogPaymentHeader({required this.isDesktop, required this.projectedXp});

  final bool isDesktop;
  final int projectedXp;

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
                Text('Log Payment', style: isDesktop ? tt.headlineLarge : tt.headlineSmall),
                Text(
                  isDesktop
                      ? 'Record a payment, credit the owner who paid, and level up your land plot.'
                      : 'Grow your land & earn XP',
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
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: cs.secondaryContainer,
                borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
              ),
              child: Text(
                '+$projectedXp XP',
                style: LoanOwnerTheme.monoSm(context, color: cs.onSecondaryContainer),
              ),
            ),
        ],
      ),
    );
  }
}
