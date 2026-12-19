import 'dart:math';
import 'dart:ui';

import 'package:flame/game.dart';
import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle;

import '../../../app/theme.dart';
import 'logic/water_sort_logic.dart';

/// Liquid colours: distinct in hue and lightness so neighbours stay
/// readable on the dark glass, including for common colour-vision deficits.
const liquidColors = <Color>[
  Color(0xFFE05A4F), // red
  Color(0xFF3E8EDE), // blue
  Color(0xFFF2C94C), // yellow
  Color(0xFF43B581), // emerald
  Color(0xFF9B6ADE), // violet
  Color(0xFFF2994A), // orange
  Color(0xFFEB6FA8), // pink
  Color(0xFF56CCF2), // sky
  Color(0xFF8D6E4F), // brown
  Color(0xFFB6E36B), // lime
  Color(0xFFF2EBDD), // cream
  Color(0xFF2F6E5B), // deep teal
];

enum _Phase { idle, lift, pour, back }

/// Flame renderer + input for Water Sort. Holds no rules: it reads and
/// mutates [WaterSortLogic] only through its public API, so layout can be
/// recomputed at any time (rotation) without touching game state.
class WaterSortGame extends FlameGame {
  WaterSortGame({
    required this.logic,
    required this.onPoured,
    required this.onSelect,
    required this.onSolved,
  });

  WaterSortLogic logic;
  final void Function(PourMove move, bool tubeCompleted) onPoured;
  final void Function() onSelect;
  final void Function() onSolved;

  // Layout (recomputed on resize).
  final List<Rect> _slots = [];
  double _tubeW = 40;
  double _tubeH = 140;

  // Interaction state.
  int? _selected;
  final List<double> _lift = []; // 0..1 per tube, eased toward target
  ({int from, int to})? _hint;
  double _hintTime = 0;

  // Pour animation state.
  _Phase _phase = _Phase.idle;
  double _t = 0;
  PourMove? _anim;
  int _animColor = 0;
  bool _solvedPending = false;

  static const _liftDur = 0.20, _pourDur = 0.34, _backDur = 0.18;

  @override
  Color backgroundColor() => const Color(0x00000000);

  bool get isAnimating => _phase != _Phase.idle;

  /// Current tube rectangles in view coordinates (for tests and a11y).
  List<Rect> get tubeRects => List.unmodifiable(_slots);
  int? get selectedTube => _selected;

  /// Swap in a new puzzle (next level / restart) and relayout.
  void loadLogic(WaterSortLogic l) {
    logic = l;
    _selected = null;
    _hint = null;
    _phase = _Phase.idle;
    _anim = null;
    _solvedPending = false;
    _layout();
  }

  void showHint(PourMove m) {
    _selected = null;
    _hint = (from: m.from, to: m.to);
    _hintTime = 2.4;
  }

  /// Called after undo so any selection or hint is dropped.
  void clearSelection() {
    _selected = null;
    _hint = null;
  }

  // ------------------------------------------------------------------ layout

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _layout();
  }

  void _layout() {
    if (!hasLayout) return;
    final n = logic.tubes.length;
    final w = size.x, h = size.y;
    const pad = 16.0;
    const aspect = 3.6; // height / width of one tube
    var best = 0.0;
    var bestRows = 1;
    for (var rows = 1; rows <= 3; rows++) {
      final cols = (n / rows).ceil();
      final byW = (w - pad * 2) / (cols * 1.55);
      final byH = (h - pad * 2) / (rows * (aspect + 0.9));
      final tw = min(min(byW, byH), 64.0);
      if (tw > best + 0.5) {
        best = tw;
        bestRows = rows;
      }
    }
    _tubeW = best;
    _tubeH = best * aspect;
    final rows = bestRows;
    final perRow = (n / rows).ceil();
    final rowH = _tubeH + _tubeW * 0.9;
    final top = (h - rows * rowH) / 2 + _tubeW * 0.6;
    _slots.clear();
    for (var i = 0; i < n; i++) {
      final r = i ~/ perRow;
      final inRow = r == rows - 1 ? n - perRow * (rows - 1) : perRow;
      final c = i % perRow;
      final gap = _tubeW * 0.55;
      final rowW = inRow * _tubeW + (inRow - 1) * gap;
      final x = (w - rowW) / 2 + c * (_tubeW + gap);
      final y = top + r * rowH;
      _slots.add(Rect.fromLTWH(x, y, _tubeW, _tubeH));
    }
    while (_lift.length < n) {
      _lift.add(0);
    }
    _lift.length = n;
  }

  // ------------------------------------------------------------------ input

  /// Tap at [p] in the game view's local coordinates. Input is routed
  /// from a Flutter GestureDetector so it works the same on every platform.
  void handleTap(Offset p) {
    if (paused || isAnimating) return;
    final hit = _hitTest(p);
    if (hit == null) {
      _selected = null;
      return;
    }
    final sel = _selected;
    if (sel == null) {
      if (logic.tubes[hit].isEmpty || logic.isTubeComplete(hit)) return;
      _selected = hit;
      _hint = null;
      onSelect();
      return;
    }
    if (sel == hit) {
      _selected = null;
      return;
    }
    if (logic.canPour(sel, hit)) {
      _startPour(sel, hit);
    } else if (logic.tubes[hit].isNotEmpty && !logic.isTubeComplete(hit)) {
      _selected = hit; // switch selection instead of failing silently
      onSelect();
    } else {
      _selected = null;
    }
  }

  int? _hitTest(Offset p) {
    for (var i = 0; i < _slots.length; i++) {
      final r = _slots[i].inflate(_tubeW * 0.3);
      if (r.contains(p)) return i;
    }
    return null;
  }

  void _startPour(int from, int to) {
    _animColor = logic.tubes[from].last;
    final move = logic.pour(from, to)!;
    _anim = move;
    _selected = null;
    _hint = null;
    _phase = _Phase.lift;
    _t = 0;
    onPoured(move, logic.isTubeComplete(to));
    if (logic.isSolved) _solvedPending = true;
  }

  // ------------------------------------------------------------------ update

  @override
  void update(double dt) {
    super.update(dt);
    for (var i = 0; i < _lift.length; i++) {
      final target = i == _selected ? 1.0 : 0.0;
      _lift[i] += (target - _lift[i]) * min(1, dt * 18);
    }
    if (_hintTime > 0) {
      _hintTime -= dt;
      if (_hintTime <= 0) _hint = null;
    }
    if (_phase == _Phase.idle) return;
    _t += dt;
    switch (_phase) {
      case _Phase.lift when _t >= _liftDur:
        _phase = _Phase.pour;
        _t = 0;
      case _Phase.pour when _t >= _pourDur:
        _phase = _Phase.back;
        _t = 0;
      case _Phase.back when _t >= _backDur:
        _phase = _Phase.idle;
        _anim = null;
        if (_solvedPending) {
          _solvedPending = false;
          onSolved();
        }
      default:
        break;
    }
  }

  // ------------------------------------------------------------------ render

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    if (_slots.length != logic.tubes.length) return;
    final anim = _anim;
    for (var i = 0; i < _slots.length; i++) {
      if (anim != null && i == anim.from) continue; // drawn last, on top
      _drawTube(canvas, i, _slots[i].translate(0, -_lift[i] * _tubeW * 0.5));
    }
    if (anim != null) _drawPouring(canvas, anim);
  }

  void _drawPouring(Canvas canvas, PourMove m) {
    final src = _slots[m.from];
    final dst = _slots[m.to];
    final pourRight = dst.center.dx >= src.center.dx;
    final dir = pourRight ? 1.0 : -1.0;
    // Mouth of the tilted source tube sits just above the target's mouth.
    final aim = Offset(
      dst.center.dx - dir * _tubeH * 0.42,
      dst.top - _tubeW * 0.9,
    );
    final restCenter = src.center;
    final pourCenter = Offset(aim.dx, aim.dy + _tubeH * 0.18);
    const maxAngle = 1.22; // ~70°

    double k; // 0 = at rest, 1 = in pour pose
    switch (_phase) {
      case _Phase.lift:
        k = _Ease.easeOut(_t / _liftDur);
      case _Phase.pour:
        k = 1;
      case _Phase.back:
        k = 1 - _Ease.easeIn(_t / _backDur);
      case _Phase.idle:
        k = 0;
    }
    final center = Offset.lerp(restCenter, pourCenter, k)!;
    final angle = dir * maxAngle * k;
    final flow = _phase == _Phase.pour
        ? _Ease.easeInOut(_t / _pourDur)
        : (_phase == _Phase.back ? 1.0 : 0.0);

    // Stream of liquid falling into the target.
    if (_phase == _Phase.pour) {
      final mouthX = center.dx + dir * (_tubeH / 2) * sin(maxAngle);
      final mouthY = center.dy - (_tubeH / 2) * cos(maxAngle);
      final paint = Paint()
        ..color = liquidColors[_animColor % liquidColors.length]
        ..strokeWidth = _tubeW * 0.16
        ..strokeCap = StrokeCap.round;
      final level =
          dst.bottom -
          (logic.tubes[m.to].length - m.amount * (1 - flow)) *
              (_tubeH * 0.86 / logic.capacity);
      canvas.drawLine(
        Offset(mouthX, mouthY),
        Offset(dst.center.dx, level),
        paint,
      );
    }

    // Target shows liquid arriving gradually.
    _drawTube(
      canvas,
      m.to,
      dst,
      hideTop: m.amount * (1 - flow),
      hideColor: _animColor,
    );

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final local = Rect.fromCenter(
      center: Offset.zero,
      width: src.width,
      height: src.height,
    );
    _drawTube(
      canvas,
      m.from,
      local,
      extraTop: m.amount * (1 - flow),
      extraColor: _animColor,
    );
    canvas.restore();
  }

  /// Draws a tube. [hideTop] removes that many layers from the top (liquid
  /// not yet arrived); [extraTop] adds layers (liquid not yet poured out).
  void _drawTube(
    Canvas canvas,
    int i,
    Rect r, {
    double hideTop = 0,
    int hideColor = 0,
    double extraTop = 0,
    int extraColor = 0,
  }) {
    final w = r.width;
    final radius = Radius.circular(w * 0.5);
    final glass = RRect.fromRectAndCorners(
      r,
      topLeft: Radius.circular(w * 0.16),
      topRight: Radius.circular(w * 0.16),
      bottomLeft: radius,
      bottomRight: radius,
    );

    final isHintTube = _hint != null && (_hint!.from == i || _hint!.to == i);
    final complete = logic.isTubeComplete(i) && _anim?.to != i;

    // Glass body.
    canvas.drawRRect(
      glass,
      Paint()..color = AppColors.card.withValues(alpha: 0.55),
    );

    // Liquid, clipped to the glass.
    canvas.save();
    canvas.clipRRect(glass.deflate(w * 0.07));
    final layerH = r.height * 0.86 / logic.capacity;
    var layers = <(int color, double amount)>[
      for (final c in logic.tubes[i]) (c, 1.0),
    ];
    if (hideTop > 0 && layers.isNotEmpty) {
      var remove = hideTop;
      while (remove > 0 && layers.isNotEmpty) {
        final last = layers.removeLast();
        final keep = last.$2 - remove;
        remove = -keep;
        if (keep > 0) layers.add((last.$1, keep));
      }
    }
    if (extraTop > 0) layers = [...layers, (extraColor, extraTop)];
    var y = r.bottom;
    for (final (color, amount) in layers) {
      final h = layerH * amount;
      final base = liquidColors[color % liquidColors.length];
      final rect = Rect.fromLTRB(r.left, y - h - 0.5, r.right, y);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = Gradient.linear(
            rect.centerLeft,
            rect.centerRight,
            [base, Color.lerp(base, const Color(0xFFFFFFFF), 0.18)!, base],
            const [0, 0.35, 1],
          ),
      );
      y -= h;
    }
    canvas.restore();

    // Glass highlight + rim.
    canvas.drawRRect(
      glass,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.5, w * 0.05)
        ..color = complete
            ? AppColors.gold
            : isHintTube
            ? AppColors.emerald.withValues(
                alpha: 0.55 + 0.45 * sin(_hintTime * 8).abs(),
              )
            : i == _selected
            ? AppColors.text.withValues(alpha: 0.9)
            : AppColors.text.withValues(alpha: 0.28),
    );
    canvas.drawLine(
      Offset(r.left + w * 0.24, r.top + w * 0.35),
      Offset(r.left + w * 0.24, r.bottom - w * 0.55),
      Paint()
        ..color = const Color(0x33FFFFFF)
        ..strokeWidth = w * 0.08
        ..strokeCap = StrokeCap.round,
    );

    if (complete) {
      final tp = TextPainter(
        text: TextSpan(
          text: '✓',
          style: TextStyle(
            color: AppColors.gold,
            fontSize: w * 0.42,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(r.center.dx - tp.width / 2, r.top - tp.height - w * 0.08),
      );
    }
  }
}

/// Small easing helpers (dart:ui has no Curves without importing widgets).
abstract final class _Ease {
  static double easeOut(double t) => 1 - pow(1 - t.clamp(0, 1), 3).toDouble();
  static double easeIn(double t) => pow(t.clamp(0, 1), 3).toDouble();
  static double easeInOut(double t) {
    final x = t.clamp(0.0, 1.0);
    return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2;
  }
}
