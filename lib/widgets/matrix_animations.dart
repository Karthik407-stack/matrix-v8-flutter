import 'package:flutter/material.dart';

/// Pulsing mini equalizer bars shown next to the currently playing track.
class PulsingEqBars extends StatefulWidget {
  final Color color;
  final bool playing;
  final double height;

  const PulsingEqBars({
    super.key,
    required this.color,
    required this.playing,
    this.height = 16,
  });

  @override
  State<PulsingEqBars> createState() => _PulsingEqBarsState();
}

class _PulsingEqBarsState extends State<PulsingEqBars> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.playing) {
      return Icon(Icons.graphic_eq_rounded, color: widget.color, size: widget.height + 2);
    }
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) {
        final v = _ctrl.value;
        final h1 = 0.25 + 0.75 * v;
        final h2 = 0.9 - 0.55 * v;
        final h3 = 0.4 + 0.6 * ((v + 0.5) % 1.0);
        return SizedBox(
          width: 16,
          height: widget.height,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _bar(h1),
              _bar(h2),
              _bar(h3),
            ],
          ),
        );
      },
    );
  }

  Widget _bar(double factor) => Container(
        width: 3.2,
        height: (widget.height * factor).clamp(3.0, widget.height),
        decoration: BoxDecoration(
          color: widget.color,
          borderRadius: BorderRadius.circular(3),
        ),
      );
}

/// Warm editorial shimmer skeleton card while albums or search results load.
class WarmShimmerBox extends StatefulWidget {
  final double width;
  final double height;
  final double radius;

  const WarmShimmerBox({
    super.key,
    required this.width,
    required this.height,
    this.radius = 16,
  });

  @override
  State<WarmShimmerBox> createState() => _WarmShimmerBoxState();
}

class _WarmShimmerBoxState extends State<WarmShimmerBox> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(const Color(0xFF1F1B18), const Color(0xFF2D2621), _ctrl.value)!,
              Color.lerp(const Color(0xFF2D2621), const Color(0xFF1A1715), _ctrl.value)!,
            ],
          ),
        ),
      ),
    );
  }
}

/// Springy press-scale micro-interaction wrapper for album cards & buttons.
class PressScaleCard extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const PressScaleCard({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
  });

  @override
  State<PressScaleCard> createState() => _PressScaleCardState();
}

class _PressScaleCardState extends State<PressScaleCard> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _down ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}
