import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../domain/models/models.dart';
import '../utils/formatters.dart';

/// Animated floating pixel-art land plot + caretaker sprites directly from Stitch assets.
class FloatingLandIsland extends StatefulWidget {
  const FloatingLandIsland({
    super.key,
    required this.structureType,
    required this.stage,
    this.owners = const [],
    this.height = 175,
    this.showCaretakers = true,
  });

  /// Can be disabled in deterministic widget tests to allow `pumpAndSettle`.
  static bool enableAmbientMotion = true;

  final String structureType;
  final int stage;
  final List<LandOwnerShare> owners;
  final double height;
  final bool showCaretakers;

  @override
  State<FloatingLandIsland> createState() => _FloatingLandIslandState();
}

class _FloatingLandIslandState extends State<FloatingLandIsland>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void initState() {
    super.initState();
    if (FloatingLandIsland.enableAmbientMotion) {
      _controller = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 4200),
      )..repeat();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final asset = landStageAssetPath(widget.structureType, widget.stage);
    final caretakers = widget.showCaretakers ? widget.owners.take(2).toList() : const <LandOwnerShare>[];

    Widget buildScene(double t) {
      final dy = reducedMotion || !FloatingLandIsland.enableAmbientMotion
          ? 0.0
          : math.sin(t * math.pi * 2) * 5.0;
      final caretakerTilt = reducedMotion || !FloatingLandIsland.enableAmbientMotion
          ? 0.0
          : math.sin(t * math.pi * 4) * 0.07;

      return Transform.translate(
        offset: Offset(0, dy),
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Image.asset(
                asset,
                height: widget.height,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) => _FallbackPlotArt(
                  structureType: widget.structureType,
                  stage: widget.stage,
                ),
              ),
              if (caretakers.isNotEmpty)
                Positioned(
                  bottom: widget.height * 0.16,
                  left: widget.height * 0.14,
                  child: Transform.rotate(
                    angle: caretakerTilt,
                    alignment: Alignment.bottomCenter,
                    child: Image.asset(
                      caretakerAssetPath(caretakers.first.avatarKey),
                      height: widget.height * 0.34,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              if (caretakers.length > 1)
                Positioned(
                  bottom: widget.height * 0.18,
                  right: widget.height * 0.14,
                  child: Transform.rotate(
                    angle: -caretakerTilt,
                    alignment: Alignment.bottomCenter,
                    child: Image.asset(
                      caretakerAssetPath(caretakers[1].avatarKey),
                      height: widget.height * 0.32,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    final controller = _controller;
    if (controller == null || reducedMotion) {
      return buildScene(0);
    }
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => buildScene(controller.value),
    );
  }
}

class _FallbackPlotArt extends StatelessWidget {
  const _FallbackPlotArt({required this.structureType, required this.stage});

  final String structureType;
  final int stage;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final icon = switch (structureType) {
      'farm' => Icons.agriculture,
      'house' => Icons.house,
      'hotel' => Icons.apartment,
      'orchard' => Icons.park,
      _ => Icons.landscape,
    };
    return Container(
      width: 140,
      height: 110,
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 42, color: cs.primary),
          const SizedBox(height: 6),
          Text('Stage $stage', style: Theme.of(context).textTheme.labelMedium),
        ],
      ),
    );
  }
}
