import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Floating virtual joystick. Touch anywhere inside the zone: the base
/// appears under the finger and dragging sets the snake's heading. When
/// idle a faint stick rests at [restAlignment]. Uses raw pointers so it
/// works alongside a held boost button (multi-touch).
class VirtualJoystick extends StatefulWidget {
  const VirtualJoystick({
    super.key,
    required this.onDirection,
    this.sensitivity = 0.6,
    this.restAlignment = const Alignment(-0.45, 0.62),
    this.radius = 58,
  });

  final ValueChanged<double> onDirection;

  /// 0..1: higher = smaller dead zone.
  final double sensitivity;
  final Alignment restAlignment;
  final double radius;

  @override
  State<VirtualJoystick> createState() => _VirtualJoystickState();
}

class _VirtualJoystickState extends State<VirtualJoystick> {
  int? _pointer;
  Offset? _base;
  Offset _knob = Offset.zero;

  double get _deadZone => 20 - widget.sensitivity * 16;

  void _down(PointerDownEvent e) {
    if (_pointer != null) return;
    setState(() {
      _pointer = e.pointer;
      _base = e.localPosition;
      _knob = Offset.zero;
    });
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || _base == null) return;
    var d = e.localPosition - _base!;
    final r = widget.radius;
    if (d.distance > r) {
      // Let the base trail the finger so long drags stay responsive.
      final excess = d - Offset.fromDirection(d.direction, r);
      _base = _base! + excess;
      d = Offset.fromDirection(d.direction, r);
    }
    setState(() => _knob = d);
    if (d.distance > _deadZone) widget.onDirection(math.atan2(d.dy, d.dx));
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    setState(() {
      _pointer = null;
      _base = null;
      _knob = Offset.zero;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: LayoutBuilder(
        builder: (context, c) {
          final rest = widget.restAlignment.alongSize(
            Size(c.maxWidth, c.maxHeight),
          );
          final active = _base != null;
          final base = _base ?? rest;
          final r = widget.radius;
          return Stack(
            children: [
              Positioned(
                left: base.dx - r,
                top: base.dy - r,
                width: r * 2,
                height: r * 2,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: active ? 1 : 0.4,
                    duration: const Duration(milliseconds: 120),
                    child: CustomPaint(
                      painter: _StickPainter(_knob, r, active),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StickPainter extends CustomPainter {
  _StickPainter(this.knob, this.r, this.active);
  final Offset knob;
  final double r;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(r, r);
    canvas.drawCircle(c, r, Paint()..color = const Color(0x33000000));
    canvas.drawCircle(
      c,
      r - 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppColors.cyan.withValues(alpha: 0.5),
    );
    final k = c + knob;
    canvas.drawCircle(
      k,
      r * 0.42,
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.white, active ? AppColors.cyan : AppColors.knobIdle],
        ).createShader(Rect.fromCircle(center: k, radius: r * 0.42)),
    );
  }

  @override
  bool shouldRepaint(_StickPainter old) =>
      old.knob != knob || old.active != active;
}

/// Hold-to-boost button.
class BoostButton extends StatefulWidget {
  const BoostButton({
    super.key,
    required this.onChanged,
    this.enabled = true,
    this.size = 86,
  });

  final ValueChanged<bool> onChanged;
  final bool enabled;
  final double size;

  @override
  State<BoostButton> createState() => _BoostButtonState();
}

class _BoostButtonState extends State<BoostButton> {
  int? _pointer;

  void _set(int? p) {
    setState(() => _pointer = p);
    widget.onChanged(p != null);
  }

  @override
  Widget build(BuildContext context) {
    final on = _pointer != null;
    final s = widget.size;
    return Semantics(
      button: true,
      label: 'Boost',
      child: Listener(
        onPointerDown: (e) => _pointer == null ? _set(e.pointer) : null,
        onPointerUp: (e) => e.pointer == _pointer ? _set(null) : null,
        onPointerCancel: (e) => e.pointer == _pointer ? _set(null) : null,
        child: AnimatedScale(
          scale: on ? 0.92 : 1,
          duration: const Duration(milliseconds: 90),
          child: AnimatedOpacity(
            opacity: widget.enabled ? 1 : 0.45,
            duration: const Duration(milliseconds: 200),
            child: Container(
              width: s,
              height: s,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: on
                      ? [
                          const Color(0xFFFFF3A8),
                          AppColors.gold,
                          const Color(0xFFB37A00),
                        ]
                      : [
                          const Color(0xFF2A3A6E),
                          const Color(0xFF16224A),
                          const Color(0xFF0C1430),
                        ],
                  stops: const [0, 0.6, 1],
                ),
                border: Border.all(
                  color: on
                      ? Colors.white
                      : AppColors.gold.withValues(alpha: 0.7),
                  width: 2.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.gold.withValues(alpha: on ? 0.7 : 0.25),
                    blurRadius: on ? 26 : 14,
                  ),
                ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.bolt_rounded,
                    size: s * 0.42,
                    color: on ? const Color(0xFF3A2500) : AppColors.gold,
                  ),
                  Text(
                    'BOOST',
                    style: TextStyle(
                      fontSize: s * 0.13,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
                      color: on ? const Color(0xFF3A2500) : AppColors.gold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
