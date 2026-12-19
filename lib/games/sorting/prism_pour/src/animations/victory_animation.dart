import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../core/theme/palette.dart';
import '../rendering/particles.dart';

/// Continuous confetti rain for the victory screen. Uses the pooled
/// [ParticleSystem] and stops ticking once every particle has landed.
class ConfettiRain extends StatefulWidget {
  const ConfettiRain({super.key});

  @override
  State<ConfettiRain> createState() => _ConfettiRainState();
}

class _ConfettiRainState extends State<ConfettiRain>
    with SingleTickerProviderStateMixin {
  final ParticleSystem _ps = ParticleSystem(capacity: 260);
  final ValueNotifier<int> _frame = ValueNotifier(0);
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  Size _size = Size.zero;
  int _waves = 0;
  double _clock = 0;

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  void _tick(Duration e) {
    final dt = _last == Duration.zero
        ? 1 / 60
        : (e - _last).inMicroseconds / 1e6;
    _last = e;
    _clock += dt;
    if (_size != Size.zero && _waves < 3 && _clock > _waves * 0.7) {
      _ps.confetti(Offset.zero & _size, LiquidPalette.colors, count: 70);
      _waves++;
    }
    _ps.update(dt.clamp(0, 0.05));
    _frame.value++;
    if (_waves >= 3 && !_ps.isActive) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        _size = c.biggest;
        return RepaintBoundary(
          child: CustomPaint(
            painter: ParticlePainter(_ps, repaint: _frame),
            size: c.biggest,
          ),
        );
      },
    );
  }
}
