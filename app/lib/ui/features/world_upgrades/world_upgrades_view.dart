import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../domain/models/models.dart';
import '../../core/theme/loanowner_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/tactile_components.dart';

class WorldUpgradesView extends StatelessWidget {
  const WorldUpgradesView({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final user = controller.user;
    final caretakers = controller.caretakerUpgrades;
    final landmarks = controller.landmarkUpgrades;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = isDesktopShell(context);
        final caretakerCols = constraints.maxWidth >= 820 ? 4 : 2;
        final landmarkCols = constraints.maxWidth >= 700 ? 2 : 1;
        final tt = Theme.of(context).textTheme;

        return Column(
          children: [
            _UpgradesHeader(isDesktop: isDesktop, availableXp: user.xp),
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
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Caretaker Crew', style: tt.headlineSmall),
                        const SizedBox(height: 12),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: caretakers.length,
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: caretakerCols,
                            mainAxisSpacing: 14,
                            crossAxisSpacing: 14,
                            mainAxisExtent: 268,
                          ),
                          itemBuilder: (context, index) => _CaretakerUpgradeCard(
                            item: caretakers[index],
                            availableXp: user.xp,
                          ),
                        ),
                        const SizedBox(height: 28),
                        Text('Island Landmarks', style: tt.headlineSmall),
                        const SizedBox(height: 12),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: landmarks.length,
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: landmarkCols,
                            mainAxisSpacing: 14,
                            crossAxisSpacing: 14,
                            mainAxisExtent: 172,
                          ),
                          itemBuilder: (context, index) => _LandmarkUpgradeCard(
                            item: landmarks[index],
                            worldLevel: user.worldLevel,
                          ),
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

class _UpgradesHeader extends StatelessWidget {
  const _UpgradesHeader({required this.isDesktop, required this.availableXp});

  final bool isDesktop;
  final int availableXp;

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
          IconButton(
            onPressed: () => context.go('/quests'),
            icon: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('World Upgrades', style: isDesktop ? tt.headlineLarge : tt.headlineSmall),
                Text(
                  isDesktop
                      ? 'Spend earned payoff XP to unlock new caretakers and island landmarks.'
                      : 'Unlock caretakers & props',
                  style: tt.bodySmall,
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: Text(
              isDesktop
                  ? '${formatNumber(availableXp)} XP Available'
                  : '${formatNumber(availableXp)} XP',
              style: LoanOwnerTheme.monoSm(context, color: cs.primary),
            ),
          ),
        ],
      ),
    );
  }
}

class _CaretakerUpgradeCard extends StatelessWidget {
  const _CaretakerUpgradeCard({required this.item, required this.availableXp});

  final UpgradeItem item;
  final int availableXp;

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final canAfford = availableXp >= item.xpCost;

    return OrchardCard(
      padding: const EdgeInsets.all(14),
      borderColor: item.equipped ? cs.secondary : cs.outlineVariant,
      backgroundColor: item.equipped
          ? cs.secondaryContainer.withValues(alpha: 0.22)
          : cs.surfaceContainerLowest,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Center(
              child: Image.asset(
                caretakerAssetPath(item.imageKey),
                height: 92,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => Icon(Icons.person, size: 54, color: cs.primary),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(item.title, style: tt.titleSmall, textAlign: TextAlign.center),
          Text(item.subtitle, style: tt.bodySmall, textAlign: TextAlign.center),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: item.equipped
                ? Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: cs.secondaryContainer,
                      borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                    ),
                    child: Text(
                      'Equipped',
                      style: tt.labelMedium?.copyWith(color: cs.onSecondaryContainer),
                    ),
                  )
                : item.unlocked
                    ? OutlinedButton(
                        onPressed: () async {
                          try {
                            await controller.equipUpgrade(item.id);
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Equipped ${item.title}! Your caretaker on the map is updated.',
                                ),
                              ),
                            );
                          } catch (_) {
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Unable to equip upgrade right now.')),
                            );
                          }
                        },
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 8)),
                        child: const Text('Equip'),
                      )
                    : FilledButton(
                        onPressed: canAfford
                            ? () async {
                                final ok = await controller.unlockUpgrade(item.id);
                                if (!context.mounted) return;
                                if (ok) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('Unlocked ${item.title}!')),
                                  );
                                }
                              }
                            : null,
                        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 8)),
                        child: Text('Unlock · ${item.xpCost} XP'),
                      ),
          ),
        ],
      ),
    );
  }
}

class _LandmarkUpgradeCard extends StatelessWidget {
  const _LandmarkUpgradeCard({required this.item, required this.worldLevel});

  final UpgradeItem item;
  final int worldLevel;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final unlocked = item.unlocked || worldLevel >= item.requiredLevel;

    return OrchardCard(
      padding: const EdgeInsets.all(14),
      backgroundColor: unlocked
          ? cs.secondaryContainer.withValues(alpha: 0.22)
          : cs.surfaceContainerLowest,
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
            child: Image.asset(
              caretakerAssetPath(item.imageKey),
              width: 96,
              height: 82,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Icon(Icons.landscape, size: 48),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.title, style: tt.titleMedium),
                const SizedBox(height: 4),
                Text(item.subtitle, style: tt.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: unlocked ? cs.secondaryContainer : cs.surfaceContainer,
              borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
            ),
            child: Text(
              unlocked ? 'Owned' : 'Lvl ${item.requiredLevel}',
              style: tt.labelMedium?.copyWith(
                color: unlocked ? cs.onSecondaryContainer : cs.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
