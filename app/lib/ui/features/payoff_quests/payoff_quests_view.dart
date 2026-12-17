import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../data/services/cloudflare_api_client.dart';
import '../../../domain/models/models.dart';
import '../../core/theme/loanowner_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/tactile_components.dart';

class PayoffQuestsView extends StatefulWidget {
  const PayoffQuestsView({super.key});

  @override
  State<PayoffQuestsView> createState() => _PayoffQuestsViewState();
}

class _PayoffQuestsViewState extends State<PayoffQuestsView> {
  String _filter = 'all'; // all | active | claimed

  IconData _questIcon(String key) {
    switch (key) {
      case 'handshake':
        return Icons.handshake_outlined;
      case 'castle':
        return Icons.castle_outlined;
      case 'agriculture':
        return Icons.agriculture_outlined;
      case 'check_circle':
        return Icons.check_circle_outline;
      default:
        return Icons.emoji_events_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final user = controller.user;
    final allQuests = controller.quests;
    final filtered = allQuests.where((q) {
      if (_filter == 'active') return q.status != 'claimed';
      if (_filter == 'claimed') return q.status == 'claimed';
      return true;
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = isDesktopShell(context);
        final useWideLayout = constraints.maxWidth >= 720;
        final cs = Theme.of(context).colorScheme;
        final tt = Theme.of(context).textTheme;
        final xpLeft = user.xpToNextLevel;
        final hasSpentXp = user.xp != user.effectiveLifetimeXp;

        return Column(
          children: [
            _QuestsHeader(isDesktop: isDesktop),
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
                        // World Level & Streak Banner
                        OrchardCard(
                          backgroundColor: cs.surfaceContainerLow,
                          padding: const EdgeInsets.all(20),
                          child: useWideLayout
                              ? Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            spacing: 12,
                                            runSpacing: 6,
                                            crossAxisAlignment: WrapCrossAlignment.center,
                                            children: [
                                              Text('World Level ${user.worldLevel}', style: tt.headlineMedium),
                                              Text(
                                                '${formatNumber(user.effectiveLifetimeXp)} / ${formatNumber(user.nextLevelXp)} XP',
                                                style: LoanOwnerTheme.monoMd(context, color: cs.primary),
                                              ),
                                              if (hasSpentXp)
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: cs.secondaryContainer,
                                                    borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                                                  ),
                                                  child: Text(
                                                    '${formatNumber(user.xp)} XP available',
                                                    style: LoanOwnerTheme.monoSm(
                                                      context,
                                                      color: cs.onSecondaryContainer,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          OrchardProgressBar(
                                            value: user.levelProgressFraction,
                                            color: cs.primary,
                                            height: 12,
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            '${formatNumber(xpLeft)} XP to Level ${user.worldLevel + 1} (${formatNumber(user.levelProgressXp)} / ${formatNumber(user.currentLevelSpanXp)} this level)',
                                            style: tt.bodySmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 24),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                                      decoration: BoxDecoration(
                                        color: cs.surfaceContainerLowest,
                                        borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
                                        border: Border.all(color: cs.outlineVariant),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(Icons.local_fire_department, color: cs.primary, size: 28),
                                          const SizedBox(width: 10),
                                          Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${user.streakDays} ${user.streakDays == 1 ? 'Day' : 'Days'}',
                                                style: tt.titleLarge,
                                              ),
                                              Text('Payoff streak', style: tt.bodySmall),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    FilledButton.tonalIcon(
                                      onPressed: () => context.go('/upgrades'),
                                      icon: const Icon(Icons.auto_awesome, size: 18),
                                      label: const Text('World Upgrades'),
                                    ),
                                  ],
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      spacing: 10,
                                      runSpacing: 8,
                                      children: [
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text('World Level ${user.worldLevel}', style: tt.headlineSmall),
                                            Text(
                                              '${formatNumber(user.effectiveLifetimeXp)} / ${formatNumber(user.nextLevelXp)} XP${hasSpentXp ? ' · ${formatNumber(user.xp)} to spend' : ''}',
                                              style: LoanOwnerTheme.monoSm(context, color: cs.primary),
                                            ),
                                          ],
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                          decoration: BoxDecoration(
                                            color: cs.surfaceContainerLowest,
                                            borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                                            border: Border.all(color: cs.outlineVariant),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.local_fire_department, color: cs.primary, size: 16),
                                              const SizedBox(width: 4),
                                              Text('${user.streakDays}d Streak', style: tt.labelMedium),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    OrchardProgressBar(
                                      value: user.levelProgressFraction,
                                      color: cs.primary,
                                    ),
                                    const SizedBox(height: 10),
                                    Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      spacing: 12,
                                      runSpacing: 8,
                                      children: [
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text('To next level', style: tt.bodySmall),
                                            Text(
                                              '${formatNumber(xpLeft)} XP left',
                                              style: LoanOwnerTheme.monoSm(context, color: cs.secondary),
                                            ),
                                          ],
                                        ),
                                        InkWell(
                                          onTap: () => context.go('/upgrades'),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('World shop', style: tt.bodySmall),
                                              Text(
                                                'View Upgrades →',
                                                style: tt.labelMedium?.copyWith(color: cs.primary),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                        ),
                        const SizedBox(height: 18),

                        // Filter Chips + Quick Upgrades/Insights Links
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Wrap(
                              spacing: 8,
                              children: [
                                OrchardFilterChip(
                                  label: 'All (${allQuests.length})',
                                  selected: _filter == 'all',
                                  onTap: () => setState(() => _filter = 'all'),
                                ),
                                OrchardFilterChip(
                                  label: 'Active',
                                  selected: _filter == 'active',
                                  onTap: () => setState(() => _filter = 'active'),
                                ),
                                OrchardFilterChip(
                                  label: 'Claimed',
                                  selected: _filter == 'claimed',
                                  onTap: () => setState(() => _filter = 'claimed'),
                                ),
                              ],
                            ),
                            if (!isDesktop)
                              TextButton.icon(
                                onPressed: () => context.go('/upgrades'),
                                icon: const Icon(Icons.auto_awesome, size: 16),
                                label: const Text('Upgrades Shop'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Quest Cards
                        if (useWideLayout)
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: filtered.length,
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisSpacing: 16,
                              crossAxisSpacing: 16,
                              mainAxisExtent: 224,
                            ),
                            itemBuilder: (context, index) => _QuestCard(
                              quest: filtered[index],
                              icon: _questIcon(filtered[index].iconKey),
                            ),
                          )
                        else
                          Column(
                            children: [
                              for (final q in filtered) ...[
                                _QuestCard(quest: q, icon: _questIcon(q.iconKey)),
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

class _QuestsHeader extends StatelessWidget {
  const _QuestsHeader({required this.isDesktop});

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
                  isDesktop ? 'Payoff Quests' : 'LoanOwner',
                  style: isDesktop ? tt.headlineLarge : tt.titleMedium,
                ),
                Text(
                  isDesktop
                      ? 'Complete payoff milestones to earn XP and unlock new world upgrades.'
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

class _QuestCard extends StatelessWidget {
  const _QuestCard({required this.quest, required this.icon});

  final QuestItem quest;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final isClaimed = quest.status == 'claimed';
    final isReady = quest.status == 'ready';

    return OrchardCard(
      backgroundColor: isClaimed
          ? cs.secondaryContainer.withValues(alpha: 0.22)
          : cs.surfaceContainerLowest,
      borderColor: isReady ? cs.primary : cs.outlineVariant,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: isClaimed ? cs.secondaryContainer : cs.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                ),
                child: Icon(
                  icon,
                  color: isClaimed ? cs.onSecondaryContainer : cs.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(quest.title, style: tt.titleMedium),
                    Text(quest.description, style: tt.bodySmall),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isClaimed ? cs.secondaryContainer : cs.surfaceContainer,
                  borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                ),
                child: Text(
                  isClaimed ? 'Claimed' : '+${quest.xpReward} XP',
                  style: LoanOwnerTheme.monoSm(
                    context,
                    color: isClaimed ? cs.onSecondaryContainer : cs.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OrchardProgressBar(
            value: quest.progressFraction,
            color: isClaimed || isReady ? cs.secondary : cs.primary,
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  quest.dueLabel,
                  style: tt.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              if (isReady)
                FilledButton(
                  onPressed: () async {
                    try {
                      final xp = await controller.claimQuest(quest.id);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Claimed +$xp XP from ${quest.title}!')),
                      );
                    } catch (e) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(e is ApiException ? e.message : 'Unable to claim quest.'),
                        ),
                      );
                    }
                  },
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  ),
                  child: const Text('Claim XP'),
                )
              else if (!isClaimed)
                OutlinedButton(
                  onPressed: () {
                    final route = quest.actionRoute.isNotEmpty ? quest.actionRoute : '/';
                    context.go(route);
                  },
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                  child: Text('${quest.actionLabel} →'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
