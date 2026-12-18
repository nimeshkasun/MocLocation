import 'package:flutter/material.dart';

import '../theme.dart';

/// Gradient map pin for the selected (not yet mocked) location.
class SelectionPin extends StatefulWidget {
  const SelectionPin({super.key});

  @override
  State<SelectionPin> createState() => _SelectionPinState();
}

class _SelectionPinState extends State<SelectionPin> with SingleTickerProviderStateMixin {
  late final AnimationController _drop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  )..forward();

  @override
  void dispose() {
    _drop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curve = CurvedAnimation(parent: _drop, curve: Curves.elasticOut);
    return AnimatedBuilder(
      animation: curve,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, -18 * (1 - curve.value)),
        child: Opacity(opacity: _drop.value.clamp(0, 1), child: child),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              gradient: AppColors.accentGradient,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: [
                BoxShadow(
                  color: AppColors.violet.withValues(alpha: 0.6),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: const Icon(Icons.place_rounded, color: Colors.white, size: 22),
          ),
          Container(width: 3, height: 12, color: Colors.white),
          Container(
            width: 8,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pulsing "you are here" dot drawn at the mocked location.
class PulsingDot extends StatefulWidget {
  final Color color;
  const PulsingDot({super.key, this.color = AppColors.live});

  @override
  State<PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<PulsingDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        return Stack(
          alignment: Alignment.center,
          children: [
            for (final offset in [0.0, 0.5])
              Builder(builder: (context) {
                final t = (_c.value + offset) % 1.0;
                return Container(
                  width: 24 + 64 * t,
                  height: 24 + 64 * t,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.color.withValues(alpha: 0.35 * (1 - t)),
                  ),
                );
              }),
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: widget.color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3.5),
                boxShadow: [
                  BoxShadow(color: widget.color.withValues(alpha: 0.7), blurRadius: 12),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Small blinking dot used in the "LIVE" status chip.
class LiveDot extends StatefulWidget {
  const LiveDot({super.key});

  @override
  State<LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 0.35, end: 1.0).animate(_c),
        child: Container(
          width: 9,
          height: 9,
          decoration: const BoxDecoration(color: AppColors.live, shape: BoxShape.circle),
        ),
      );
}

/// Real device location – the familiar blue dot with a soft breathing halo.
class BlueDot extends StatefulWidget {
  const BlueDot({super.key});

  @override
  State<BlueDot> createState() => _BlueDotState();
}

class _BlueDotState extends State<BlueDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_c.value);
        return Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 34 + 14 * t,
              height: 34 + 14 * t,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.blueDot.withValues(alpha: 0.22 - 0.1 * t),
              ),
            ),
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: AppColors.blueDot,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 6, offset: const Offset(0, 2)),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
