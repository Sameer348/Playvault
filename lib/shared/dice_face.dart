import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/theme.dart';

/// A die drawn in code. Set [rolling] to tumble through random faces.
class DiceFace extends StatefulWidget {
  const DiceFace({
    super.key,
    required this.value,
    this.size = 64,
    this.rolling = false,
    this.color,
    this.pipColor,
  });

  final int? value;
  final double size;
  final bool rolling;

  /// Defaults to [AppColors.light] / [AppColors.background].
  final Color? color;
  final Color? pipColor;

  @override
  State<DiceFace> createState() => _DiceFaceState();
}

class _DiceFaceState extends State<DiceFace>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 90),
  );
  final _rng = math.Random();
  int _shown = 1;

  @override
  void initState() {
    super.initState();
    _shown = widget.value ?? 1;
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed && widget.rolling) {
        setState(() => _shown = _rng.nextInt(6) + 1);
        _c.forward(from: 0);
      }
    });
    if (widget.rolling) _c.forward();
  }

  @override
  void didUpdateWidget(DiceFace old) {
    super.didUpdateWidget(old);
    if (widget.rolling && !_c.isAnimating) _c.forward(from: 0);
    if (!widget.rolling && widget.value != null) _shown = widget.value!;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.value == null ? 'Die' : 'Die showing ${widget.value}',
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Transform.rotate(
          angle: widget.rolling ? (_c.value - 0.5) * 0.5 : 0,
          child: CustomPaint(
            size: Size.square(widget.size),
            painter: _DicePainter(
              _shown,
              (widget.color ?? AppColors.light),
              (widget.pipColor ?? AppColors.background),
              dim: widget.value == null && !widget.rolling,
            ),
          ),
        ),
      ),
    );
  }
}

class _DicePainter extends CustomPainter {
  _DicePainter(this.value, this.color, this.pip, {this.dim = false});
  final int value;
  final Color color;
  final Color pip;
  final bool dim;

  static const _layouts = <int, List<Offset>>{
    1: [Offset(0.5, 0.5)],
    2: [Offset(0.27, 0.27), Offset(0.73, 0.73)],
    3: [Offset(0.27, 0.27), Offset(0.5, 0.5), Offset(0.73, 0.73)],
    4: [
      Offset(0.27, 0.27),
      Offset(0.73, 0.27),
      Offset(0.27, 0.73),
      Offset(0.73, 0.73),
    ],
    5: [
      Offset(0.27, 0.27),
      Offset(0.73, 0.27),
      Offset(0.5, 0.5),
      Offset(0.27, 0.73),
      Offset(0.73, 0.73),
    ],
    6: [
      Offset(0.27, 0.25),
      Offset(0.73, 0.25),
      Offset(0.27, 0.5),
      Offset(0.73, 0.5),
      Offset(0.27, 0.75),
      Offset(0.73, 0.75),
    ],
  };

  @override
  void paint(Canvas canvas, Size s) {
    final r = RRect.fromRectAndRadius(
      Offset.zero & s,
      Radius.circular(s.width * 0.22),
    );
    canvas.drawRRect(
      r.shift(Offset(0, s.width * 0.05)),
      Paint()..color = const Color(0x55000000),
    );
    canvas.drawRRect(
      r,
      Paint()..color = dim ? color.withValues(alpha: 0.35) : color,
    );
    final p = Paint()..color = pip;
    for (final o in _layouts[value.clamp(1, 6)]!) {
      canvas.drawCircle(
        Offset(o.dx * s.width, o.dy * s.height),
        s.width * 0.085,
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DicePainter old) =>
      old.value != value || old.dim != dim || old.color != color;
}
