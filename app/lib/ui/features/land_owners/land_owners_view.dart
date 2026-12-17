import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../data/services/cloudflare_api_client.dart';
import '../../../domain/models/models.dart';
import '../../core/theme/loanowner_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/tactile_components.dart';

class LandOwnersView extends StatefulWidget {
  const LandOwnersView({super.key});

  @override
  State<LandOwnersView> createState() => _LandOwnersViewState();
}

class _LandOwnersViewState extends State<LandOwnersView> {
  final _inviteController = TextEditingController();
  String _selectedRole = 'Co-owner';
  String _selectedAvatar = 'gardener';
  bool _inviting = false;

  @override
  void dispose() {
    _inviteController.dispose();
    super.dispose();
  }

  Future<void> _invite(LoanOwnerController controller) async {
    final name = _inviteController.text.trim();
    if (name.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter at least 2 characters for the name.')),
      );
      return;
    }
    setState(() => _inviting = true);
    try {
      final ct = await controller.inviteCaretaker(
        name,
        roleTitle: _selectedRole,
        avatarKey: _selectedAvatar,
      );
      if (!mounted) return;
      _inviteController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Invited ${ct.name} (${ct.initials}) to your world!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is ApiException ? e.message : 'Unable to invite caretaker.')),
      );
    } finally {
      if (mounted) setState(() => _inviting = false);
    }
  }

  Future<void> _confirmDelete(LoanOwnerController controller, Caretaker ct) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${ct.name}?'),
        content: const Text(
          'This removes the caretaker from your world and unassigns them from lands (only allowed if they have no logged payments).',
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
    if (ok != true || !mounted) return;
    try {
      await controller.deleteCaretaker(ct.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Removed ${ct.name}.')),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiException
          ? e.message
          : e is StateError
              ? e.message
              : 'Unable to remove caretaker.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final summary = controller.caretakersSummary;
    final caretakers = controller.caretakers;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = isDesktopShell(context);
        final useTwoColumn = constraints.maxWidth >= 700;
        return Column(
          children: [
            _OwnersHeader(isDesktop: isDesktop),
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
                        if (useTwoColumn)
                          Row(
                            children: [
                              Expanded(
                                child: MetricSummaryCard(
                                  label: 'Active Caretakers',
                                  value:
                                      '${summary.activeCaretakers} ${summary.activeCaretakers == 1 ? 'Person' : 'People'}',
                                  subtitle:
                                      'Across ${summary.sharedLandsCount} shared ${summary.sharedLandsCount == 1 ? 'land' : 'lands'} & ${summary.soloLandsCount} solo ${summary.soloLandsCount == 1 ? 'plot' : 'plots'}',
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: MetricSummaryCard(
                                  label: 'Your Share Paid',
                                  value: formatPeso(summary.yourSharePaid),
                                  valueColor: Theme.of(context).colorScheme.primary,
                                  subtitle: 'Out of ${formatPeso(summary.yourShareTotal)} total share',
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: MetricSummaryCard(
                                  label: 'Co-Owners Paid',
                                  value: formatPeso(summary.coOwnersPaid),
                                  valueColor: Theme.of(context).colorScheme.secondary,
                                  subtitle: 'Out of ${formatPeso(summary.coOwnersTotal)} co-owner share',
                                ),
                              ),
                            ],
                          )
                        else
                          _MobileOwnersSummary(summary: summary),

                        const SizedBox(height: 18),

                        // Invite Co-Owner or Saver Card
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
                                    isDesktop ? 'Invite a Co-Owner or Saver' : 'Invite Caretaker',
                                    style: Theme.of(context).textTheme.titleLarge,
                                  ),
                                  if (!isDesktop)
                                    Text(
                                      'Co-borrower or saver',
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                ],
                              ),
                              if (isDesktop) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Add someone to split loan installments or build a shared savings orchard.',
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                      ),
                                ),
                              ],
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _inviteController,
                                      onSubmitted: (_) => _invite(controller),
                                      decoration: InputDecoration(
                                        hintText: isDesktop
                                            ? 'Full name (e.g. Liza Cruz)'
                                            : 'Name (e.g. Liza Cruz)',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  FilledButton.icon(
                                    onPressed: _inviting ? null : () => _invite(controller),
                                    icon: const Icon(Icons.person_add, size: 18),
                                    label: const Text('Invite'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final role in const ['Co-owner', 'Co-borrower', 'Lender', 'Saver'])
                                    OrchardFilterChip(
                                      label: role,
                                      selected: _selectedRole == role,
                                      onTap: () => setState(() => _selectedRole = role),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final entry in const [
                                    ('gardener', 'Gardener'),
                                    ('builder', 'Builder'),
                                    ('farmer', 'Farmer'),
                                    ('harvester', 'Harvester'),
                                  ])
                                    OrchardFilterChip(
                                      label: entry.$2,
                                      selected: _selectedAvatar == entry.$1,
                                      onTap: () => setState(() => _selectedAvatar = entry.$1),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),

                        // Caretaker Cards Grid / List
                        if (useTwoColumn)
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: caretakers.length,
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisSpacing: 16,
                              crossAxisSpacing: 16,
                              mainAxisExtent: 196,
                            ),
                            itemBuilder: (context, index) => _CaretakerCard(
                              caretaker: caretakers[index],
                              onDelete: caretakers[index].isSelf
                                  ? null
                                  : () => _confirmDelete(controller, caretakers[index]),
                            ),
                          )
                        else
                          Column(
                            children: [
                              for (final ct in caretakers) ...[
                                _CaretakerCard(
                                  caretaker: ct,
                                  onDelete: ct.isSelf ? null : () => _confirmDelete(controller, ct),
                                ),
                                const SizedBox(height: 12),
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
}

class _OwnersHeader extends StatelessWidget {
  const _OwnersHeader({required this.isDesktop});

  final bool isDesktop;

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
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
            const LoanOwnerLogo(size: 36, borderRadius: 10),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isDesktop ? 'Land Owners' : 'LoanOwner',
                  style: isDesktop ? tt.headlineLarge : tt.titleMedium,
                ),
                Text(
                  isDesktop
                      ? 'Track shared responsibilities, caretaker roles, and individual payoff progress.'
                      : '${controller.lands.length} Lands · Level ${controller.user.worldLevel}',
                  style: tt.bodySmall,
                ),
              ],
            ),
          ),
          FilledButton.icon(
            onPressed: () => context.go('/create'),
            style: FilledButton.styleFrom(
              padding: EdgeInsets.symmetric(horizontal: isDesktop ? 16 : 10, vertical: 10),
            ),
            icon: const Icon(Icons.add_location_alt, size: 16),
            label: Text(isDesktop ? 'Claim New Land' : 'Claim'),
          ),
          if (!isDesktop) const MobileAccountMenuButton(),
        ],
      ),
    );
  }
}

class _MobileOwnersSummary extends StatelessWidget {
  const _MobileOwnersSummary({required this.summary});

  final CaretakersSummary summary;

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
            runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Active Caretakers', style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
                  Text(
                    '${summary.activeCaretakers} ${summary.activeCaretakers == 1 ? 'Person' : 'People'}',
                    style: tt.headlineMedium,
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                ),
                child: Text('${summary.sharedLandsCount} Shared Lands', style: tt.labelMedium),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your share paid', style: tt.bodySmall),
                  Text(
                    '${formatPeso(summary.yourSharePaid)} / ${formatPeso(summary.yourShareTotal)}',
                    style: LoanOwnerTheme.monoSm(context, color: cs.primary),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Co-owners paid', style: tt.bodySmall),
                  Text(
                    '${formatPeso(summary.coOwnersPaid)} / ${formatPeso(summary.coOwnersTotal)}',
                    style: LoanOwnerTheme.monoSm(context, color: cs.secondary),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CaretakerCard extends StatelessWidget {
  const _CaretakerCard({required this.caretaker, this.onDelete});

  final Caretaker caretaker;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final isSavingsGoal = caretaker.primaryLandCategory == 'savings' && caretaker.progressPercent >= 100;

    return OrchardCard(
      onTap: caretaker.primaryLandId == null
          ? null
          : () => context.go('/lands/${caretaker.primaryLandId}'),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              OwnerAvatarBubble(initials: caretaker.initials, tone: caretaker.colorTone, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(caretaker.name, style: tt.titleMedium),
                    Text(
                      caretaker.isSelf
                          ? '${caretaker.landsCount} ${caretaker.landsCount == 1 ? 'Land' : 'Lands'} · ${caretaker.roleTitle}'
                          : '${caretaker.primaryLandName ?? 'Unassigned'} · ${caretaker.roleTitle}',
                      style: tt.bodySmall,
                    ),
                  ],
                ),
              ),
              Image.asset(
                caretakerAssetPath(caretaker.avatarKey),
                height: 46,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
              if (onDelete != null)
                IconButton(
                  tooltip: 'Remove caretaker',
                  onPressed: onDelete,
                  icon: Icon(Icons.delete_outline, size: 18, color: cs.onSurfaceVariant),
                ),
            ],
          ),
          const SizedBox(height: 10),
          OrchardProgressBar(
            value: caretaker.progressPercent / 100,
            color: isSavingsGoal ? cs.secondary : cs.primary,
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                '${formatPeso(caretaker.totalPaid)} / ${formatPeso(caretaker.totalShare)} ${isSavingsGoal ? 'saved' : 'paid'}',
                style: LoanOwnerTheme.monoSm(context),
              ),
              if (isSavingsGoal)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: cs.secondaryContainer,
                    borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                  ),
                  child: Text(
                    'Goal Done',
                    style: tt.labelMedium?.copyWith(color: cs.onSecondaryContainer),
                  ),
                )
              else if (!caretaker.isSelf && caretaker.primaryLandName != null)
                Text(
                  'View ${caretaker.primaryLandName} →',
                  style: tt.labelMedium?.copyWith(color: cs.primary),
                )
              else
                Text(
                  '${caretaker.progressPercent}%',
                  style: LoanOwnerTheme.monoSm(context, color: cs.primary),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
