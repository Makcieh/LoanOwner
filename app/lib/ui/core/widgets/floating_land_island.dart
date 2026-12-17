import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../domain/models/models.dart';
import '../utils/formatters.dart';

/// Animated floating pixel-art land plot with caretakers standing directly on the
/// isometric island tiles, faithfully matching the Google Stitch composition.
class FloatingLandIsland extends StatefulWidget {
  const FloatingLandIsland({
    super.key,
    required this.structureType,
    required this.stage,
    this.owners = const [],
    this.height = 192,
    this.showCaretakers = true,
    this.maxCaretakers = 4,
  });

  /// Can be disabled in deterministic widget tests to allow `pumpAndSettle`.
  static bool enableAmbientMotion = true;

  final String structureType;
  final int stage;
  final List<LandOwnerShare> owners;
  final double height;
  final bool showCaretakers;
  final int maxCaretakers;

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

  /// Exact width/height aspect ratio of each tightly-cropped pixel-art island asset.
  double _islandAspectRatio(String structureType, int stage) {
    if (structureType == 'spaylater') {
      if (stage <= 1) return 960 / 572;
      if (stage == 2) return 960 / 658;
      if (stage == 3) return 960 / 711;
      return 960 / 718;
    }
    if (stage <= 1) return 640 / 447;
    if (stage == 2) return 640 / 543;
    if (stage == 3) {
      return switch (structureType) {
        'farm' => 640 / 461,
        'house' => 640 / 530,
        'hotel' => 640 / 542,
        'orchard' => 640 / 450,
        _ => 640 / 461,
      };
    }
    return switch (structureType) {
      'farm' => 640 / 472,
      'house' => 640 / 543,
      'hotel' => 640 / 566,
      'orchard' => 640 / 482,
      _ => 640 / 472,
    };
  }

  /// Normalized (x, y) anchor points for caretakers standing directly ON the
  /// walkable isometric ground tiles / paths of each stage & structure artwork.
  List<Offset> _caretakerSlots(String structureType, int stage, int count) {
    if (structureType == 'spaylater') {
      if (stage <= 1) {
        return count <= 1
            ? const [Offset(0.48, 0.44)]
            : const [
                Offset(0.42, 0.40),
                Offset(0.56, 0.50),
                Offset(0.30, 0.34),
                Offset(0.66, 0.46),
                Offset(0.48, 0.58),
                Offset(0.36, 0.48),
              ];
      }
      if (stage == 2) {
        return count <= 1
            ? const [Offset(0.46, 0.56)]
            : const [
                Offset(0.46, 0.56),
                Offset(0.34, 0.50),
                Offset(0.56, 0.62),
                Offset(0.40, 0.63),
                Offset(0.68, 0.61),
                Offset(0.28, 0.57),
              ];
      }
      // Stages 3 & 4: grand open cobblestone bazaar courtyard
      return count <= 1
          ? const [Offset(0.48, 0.54)]
          : const [
              Offset(0.48, 0.54),
              Offset(0.36, 0.50),
              Offset(0.58, 0.51),
              Offset(0.28, 0.62),
              Offset(0.44, 0.60),
              Offset(0.72, 0.47),
            ];
    }
    if (stage <= 1) {
      if (count <= 1) return const [Offset(0.45, 0.48)];
      return const [
        Offset(0.40, 0.46),
        Offset(0.56, 0.54),
        Offset(0.31, 0.52),
        Offset(0.48, 0.60),
      ];
    }
    if (stage == 2) {
      if (count <= 1) return const [Offset(0.47, 0.44)];
      return const [
        Offset(0.58, 0.35), // Builder near wooden frame
        Offset(0.38, 0.44), // Farmer on tilled rows
        Offset(0.50, 0.52), // Path between house and field
        Offset(0.65, 0.46), // Lumber yard
      ];
    }
    // Stage 3 & Stage 4: walkable stone/dirt courtyard paths specific to each plot
    return switch (structureType) {
      'house' => count <= 1
          ? const [Offset(0.59, 0.56)]
          : const [
              Offset(0.59, 0.56), // Front door cobblestone path
              Offset(0.69, 0.61), // Garden entrance
              Offset(0.65, 0.49), // Near wooden bench
              Offset(0.47, 0.56), // Beside stone well
            ],
      'hotel' => count <= 1
          ? const [Offset(0.44, 0.59)]
          : const [
              Offset(0.44, 0.59), // Entrance plaza
              Offset(0.66, 0.62), // South-east promenade
              Offset(0.34, 0.53), // Cafe terrace path
              Offset(0.76, 0.54), // East walkway
            ],
      'orchard' => count <= 1
          ? const [Offset(0.38, 0.55)]
          : const [
              Offset(0.38, 0.55), // West stone path by well
              Offset(0.62, 0.49), // East orchard path
              Offset(0.56, 0.61), // South-east crates path
              Offset(0.32, 0.62), // South-west harvest path
            ],
      _ => count <= 1
          ? const [Offset(0.52, 0.46)]
          : const [
              Offset(0.52, 0.46), // Central dirt crossroads
              Offset(0.38, 0.56), // Lower-left orchard path
              Offset(0.65, 0.54), // Pasture gate path
              Offset(0.45, 0.38), // Barn courtyard
            ],
    };
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final asset = landStageAssetPath(widget.structureType, widget.stage);
    final aspect = _islandAspectRatio(widget.structureType, widget.stage);
    final caretakers = widget.showCaretakers
        ? widget.owners.take(widget.maxCaretakers).toList()
        : const <LandOwnerShare>[];
    final slots = _caretakerSlots(widget.structureType, widget.stage, caretakers.length);
    final islandBoxHeight = (widget.height - 16).clamp(80.0, 400.0);

    Widget buildScene(double t) {
      final animate = !reducedMotion && FloatingLandIsland.enableAmbientMotion;
      final wave = animate ? math.sin(t * math.pi * 2) : 0.0;
      final dy = wave * 4.5;
      final shadowScale = 1.0 - (wave * 0.04);

      return SizedBox(
        height: widget.height,
        width: double.infinity,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              height: islandBoxHeight,
              width: double.infinity,
              child: Transform.translate(
                offset: Offset(0, dy),
                child: Center(
                  child: AspectRatio(
                    aspectRatio: aspect,
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final iw = box.maxWidth;
                        final ih = box.maxHeight;
                        final spriteHeight = (ih * 0.23).clamp(24.0, 48.0);
                        final spriteWidth = spriteHeight * 0.80;

                        return Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned.fill(
                              child: Image.asset(
                                asset,
                                fit: BoxFit.contain,
                                filterQuality: FilterQuality.medium,
                                errorBuilder: (_, _, _) => _FallbackPlotArt(
                                  structureType: widget.structureType,
                                  stage: widget.stage,
                                ),
                              ),
                            ),
                            for (var i = 0; i < caretakers.length && i < slots.length; i++)
                              _IslandCaretakerSprite(
                                caretaker: caretakers[i],
                                left: (iw * slots[i].dx) - (spriteWidth / 2),
                                top: (ih * slots[i].dy) - (spriteHeight * 0.78),
                                width: spriteWidth,
                                height: spriteHeight,
                                phase: (t + i * 0.27) % 1.0,
                                animate: animate,
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Transform.scale(
              scaleX: shadowScale,
              child: Container(
                width: (islandBoxHeight * aspect * 0.62).clamp(
                  72.0,
                  widget.structureType == 'spaylater' ? 320.0 : 200.0,
                ),
                height: 8,
                decoration: BoxDecoration(
                  color: cs.onSurface.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9999),
                ),
              ),
            ),
          ],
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

class _IslandCaretakerSprite extends StatelessWidget {
  const _IslandCaretakerSprite({
    required this.caretaker,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.phase,
    required this.animate,
  });

  final LandOwnerShare caretaker;
  final double left;
  final double top;
  final double width;
  final double height;
  final double phase;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tilt = animate ? math.sin(phase * math.pi * 4) * 0.11 : 0.0;
    final bob = animate ? math.sin(phase * math.pi * 4).abs() * -1.8 : 0.0;
    final particleOpacity = animate ? ((math.sin(phase * math.pi * 2) + 1) / 2).clamp(0.0, 0.9) : 0.0;
    final particleDy = animate ? -6.0 * ((phase * 2) % 1.0) : 0.0;

    final particleColor = switch (caretaker.avatarKey) {
      'builder' => const Color(0xFFFBBF24),
      'gardener' => cs.tertiary,
      'harvester' => cs.secondary,
      _ => cs.primary,
    };

    return Positioned(
      left: left,
      top: top,
      child: IgnorePointer(
        child: SizedBox(
          width: width,
          height: height + 4,
          child: Stack(
            alignment: Alignment.bottomCenter,
            clipBehavior: Clip.none,
            children: [
              // Ground contact shadow directly beneath caretaker's boots
              Positioned(
                bottom: 0,
                child: Container(
                  width: width * 0.62,
                  height: 5,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.34),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                ),
              ),
              // Caretaker pixel-art sprite
              Positioned(
                bottom: 2,
                child: Transform.translate(
                  offset: Offset(0, bob),
                  child: Transform.rotate(
                    angle: tilt,
                    alignment: Alignment.bottomCenter,
                    child: Image.asset(
                      caretakerAssetPath(caretaker.avatarKey),
                      width: width,
                      height: height,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.medium,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
              // Subtle work sparkle / action particle matching Stitch
              if (animate && particleOpacity > 0.15)
                Positioned(
                  left: 0,
                  bottom: height * 0.35 - particleDy,
                  child: Opacity(
                    opacity: particleOpacity,
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: particleColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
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
      'spaylater' => Icons.storefront,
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
