import 'package:flutter/material.dart';
import '../../../domain/models/models.dart';
import '../theme/loanowner_theme.dart';

/// Official LoanOwner pixel-art logo from the Stitch Sign In design.
class LoanOwnerLogo extends StatelessWidget {
  const LoanOwnerLogo({super.key, this.size = 40, this.borderRadius = 10});

  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.asset(
        'assets/images/loanowner_logo.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(borderRadius)),
          child: Icon(Icons.landscape, color: cs.onPrimary, size: size * 0.55),
        ),
      ),
    );
  }
}

class OrchardCard extends StatelessWidget {
  const OrchardCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(LoanOwnerSpacing.lg),
    this.backgroundColor,
    this.borderColor,
    this.borderRadius = LoanOwnerRadius.xl,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? backgroundColor;
  final Color? borderColor;
  final double borderRadius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(borderRadius);
    final inner = Padding(padding: padding, child: child);

    return Container(
      decoration: BoxDecoration(
        color: backgroundColor ?? cs.surfaceContainerLowest,
        borderRadius: radius,
        border: Border.all(color: borderColor ?? cs.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: cs.shadow.withValues(alpha: cs.brightness == Brightness.light ? .045 : .10),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? inner : InkWell(onTap: onTap, borderRadius: radius, child: inner),
      ),
    );
  }
}

class PlanTypeBadge extends StatelessWidget {
  const PlanTypeBadge({super.key, required this.planType, this.isZeroInterest = false, this.compact = false});

  final String planType;
  final bool isZeroInterest;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (String label, IconData icon, Color bg, Color fg) = switch (planType) {
      'spaylater' => (
        isZeroInterest ? 'PayLater · 0%' : 'PayLater',
        Icons.shopping_bag_outlined,
        cs.primaryContainer.withValues(alpha: 0.2),
        cs.primary,
      ),
      'savings' => (
        'Savings',
        Icons.savings_outlined,
        cs.secondaryContainer.withValues(alpha: 0.75),
        cs.onSecondaryContainer,
      ),
      _ => ('Loan', Icons.account_balance_wallet_outlined, cs.surfaceContainer, cs.onSurfaceVariant),
    };

    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 9, vertical: compact ? 2 : 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(LoanOwnerRadius.full)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 11 : 13, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: fg,
              fontSize: compact ? 10 : 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class StageBadge extends StatelessWidget {
  const StageBadge({super.key, required this.stage, required this.label, this.compact = false});

  final int stage;
  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final Color bg;
    final Color fg;

    switch (stage) {
      case 1:
        bg = cs.errorContainer;
        fg = cs.onErrorContainer;
      case 2:
        bg = cs.surfaceContainer;
        fg = cs.primary;
      case 3:
        bg = cs.tertiaryContainer.withValues(alpha: 0.18);
        fg = cs.tertiary;
      default:
        bg = cs.secondaryContainer;
        fg = cs.onSecondaryContainer;
    }

    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: compact ? 3 : 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(LoanOwnerRadius.full)),
      child: Text(
        'Stage $stage · $label',
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: fg, fontSize: compact ? 11 : 12),
      ),
    );
  }
}

class OwnerAvatarBubble extends StatelessWidget {
  const OwnerAvatarBubble({super.key, required this.initials, this.tone = 'primary', this.size = 32});

  final String initials;
  final String tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final Color bg;
    final Color fg;
    switch (tone) {
      case 'secondary':
        bg = cs.secondaryContainer;
        fg = cs.onSecondaryContainer;
      case 'tertiary':
        bg = cs.tertiary;
        fg = cs.onTertiary;
      default:
        bg = cs.primaryContainer;
        fg = cs.onPrimaryContainer;
    }

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(color: cs.surfaceContainerLowest, width: 2),
      ),
      child: Text(
        initials,
        style: Theme.of(
          context,
        ).textTheme.labelMedium?.copyWith(color: fg, fontSize: size * 0.36, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class OwnerAvatarStack extends StatelessWidget {
  const OwnerAvatarStack({super.key, required this.owners, this.onAddPressed, this.size = 32});

  final List<LandOwnerShare> owners;
  final VoidCallback? onAddPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final visible = owners.take(4).toList();
    final step = size * 0.72;
    final totalItems = visible.length + (onAddPressed != null ? 1 : 0);
    final width = totalItems == 0 ? 0.0 : size + (totalItems - 1) * step;

    return SizedBox(
      width: width,
      height: size,
      child: Stack(
        children: [
          for (var i = 0; i < visible.length; i++)
            Positioned(
              left: i * step,
              child: Tooltip(
                message: visible[i].name,
                child: OwnerAvatarBubble(
                  initials: visible[i].initials,
                  tone: visible[i].colorTone,
                  size: size,
                ),
              ),
            ),
          if (onAddPressed != null)
            Positioned(
              left: visible.length * step,
              child: InkWell(
                onTap: onAddPressed,
                borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                child: Container(
                  width: size,
                  height: size,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLowest,
                    shape: BoxShape.circle,
                    border: Border.all(color: cs.outline),
                  ),
                  child: Icon(Icons.add, size: size * 0.5, color: cs.onSurfaceVariant),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class OrchardProgressBar extends StatelessWidget {
  const OrchardProgressBar({super.key, required this.value, this.color, this.height = 10});

  final double value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final clamped = value.clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: clamped),
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      builder: (context, progress, _) => LinearProgressIndicator(
        value: progress,
        minHeight: height,
        borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
        color: color ?? cs.primary,
        backgroundColor: cs.surfaceContainerHigh,
        stopIndicatorRadius: 0,
        trackGap: 0,
      ),
    );
  }
}

class OrchardSegmentedTabs extends StatelessWidget {
  const OrchardSegmentedTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainer,
      borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < labels.length; i++)
              Flexible(
                child: Semantics(
                  selected: i == selectedIndex,
                  button: true,
                  child: Material(
                    borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                    color: i == selectedIndex ? cs.surfaceContainerLowest : Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                      onTap: () => onSelected(i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                        child: Text(
                          labels[i],
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: i == selectedIndex ? cs.primary : cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class OrchardFilterChip extends StatelessWidget {
  const OrchardFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? cs.primary : cs.surfaceContainerLowest,
        shape: StadiumBorder(side: BorderSide(color: selected ? cs.primary : cs.outlineVariant)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: selected ? cs.onPrimary : cs.onSurfaceVariant),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    style: Theme.of(
                      context,
                    ).textTheme.labelMedium?.copyWith(color: selected ? cs.onPrimary : cs.onSurface),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class MetricSummaryCard extends StatelessWidget {
  const MetricSummaryCard({
    super.key,
    required this.label,
    required this.value,
    required this.subtitle,
    this.icon,
    this.valueColor,
    this.highlighted = false,
    this.onTap,
  });

  final bool highlighted;
  final String label;
  final String value;
  final String subtitle;
  final IconData? icon;
  final Color? valueColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final accent = valueColor ?? cs.primary;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 220;
        return OrchardCard(
          onTap: onTap,
          backgroundColor: highlighted
              ? Color.alphaBlend(accent.withValues(alpha: .10), cs.surfaceContainerLowest)
              : null,
          borderColor: highlighted ? accent.withValues(alpha: .32) : null,
          padding: EdgeInsets.all(compact ? 13 : 18),
          borderRadius: LoanOwnerRadius.lg,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (icon != null && !compact) ...[
                    Icon(icon, color: accent, size: 19),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(label, style: tt.labelLarge?.copyWith(color: highlighted ? accent : cs.onSurfaceVariant)),
                  ),
                  if (onTap != null) Icon(Icons.arrow_forward_rounded, size: 16, color: cs.onSurfaceVariant),
                ],
              ),
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: tt.displayMedium?.copyWith(
                    color: valueColor ?? cs.onSurface,
                    fontSize: compact ? 24 : 30,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(subtitle, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ],
          ),
        );
      },
    );
  }
}

class AuthBrandHeader extends StatelessWidget {
  const AuthBrandHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const LoanOwnerLogo(size: 58, borderRadius: 15),
        const SizedBox(width: 14),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('LoanOwner', style: tt.headlineLarge),
              Text('Every payment builds your world.', style: tt.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}
