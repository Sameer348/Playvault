import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../animations/bottle_animation.dart';
import '../../animations/pouring_animation.dart';
import '../../core/theme/palette.dart';
import '../../game/algorithms/solver.dart';
import '../../game/engine/game_session.dart';
import '../../game/engine/rules.dart';
import '../../game/models/board.dart';
import '../../rendering/board_layout.dart';
import '../../rendering/bottle_geometry.dart';
import '../../rendering/bottle_painter.dart';
import '../../rendering/bottle_visual.dart';
import '../../rendering/particles.dart';

/// Feedback hooks (audio, haptics, UI) – the controller itself has no
/// knowledge of sound or screens.
class BoardEvents {
  VoidCallback? onSelect;
  VoidCallback? onDeselect;
  void Function(int amount)? onPour;
  void Function(PourCheck reason)? onInvalid;
  VoidCallback? onBottleComplete;
  VoidCallback? onReveal;
  VoidCallback? onWin;
  VoidCallback? onOutOfMoves;
  VoidCallback? onStateChanged;
}

/// Hint lookup outcome.
enum HintResult { shown, noSolution, busy }

/// Bridges the pure [GameSession] with rendering and animation. Owns the
/// frame ticker; the ticker only runs while something is animating, so an
/// idle board costs no frames at all.
class BoardController extends ChangeNotifier {
  BoardController({
    required this.session,
    required TickerProvider vsync,
    this.reducedMotion = false,
    this.symbols = false,
  }) {
    _ticker = vsync.createTicker(_onTick);
    _syncAnims();
  }

  final GameSession session;
  final BoardEvents events = BoardEvents();
  bool reducedMotion;
  bool symbols;

  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _time = 0;

  BoardLayout _layout = BoardLayout.compute(Size.zero, const []);
  Size _size = Size.zero;
  final List<BottleAnimState> _anims = [];
  final List<PourAnimation> _pours = [];
  final ParticleSystem particles = ParticleSystem();
  int? selected;
  bool _victoryFired = false;
  bool _outFired = false;
  int _hintToken = 0;
  bool hinting = false;
  ({int from, int to})? _hint;

  BoardLayout get layout => _layout;
  bool get isPouring => _pours.isNotEmpty;
  Set<int> get busy => {
    for (final p in _pours) ...[p.from, p.to],
  };

  // ---- layout ------------------------------------------------------------

  void setSize(Size size) {
    if (size == _size) return;
    _size = size;
    _relayout(animate: false, notify: false);
  }

  void _relayout({bool animate = true, bool notify = true}) {
    _layout = BoardLayout.compute(_size, session.board.bottles);
    _syncAnims();
    for (var i = 0; i < _anims.length && i < _layout.rects.length; i++) {
      final target = _layout.rects[i].topLeft;
      if (animate && !reducedMotion) {
        _anims[i].target = target;
      } else {
        _anims[i]
          ..home = target
          ..target = target;
      }
    }
    if (notify) {
      _kick();
      notifyListeners();
    }
  }

  void _syncAnims() {
    while (_anims.length < session.board.length) {
      final i = _anims.length;
      final start = i < _layout.rects.length
          ? _layout.rects[i].topLeft + Offset(0, -_layout.size.height * 0.4)
          : Offset.zero;
      _anims.add(BottleAnimState(start));
    }
    while (_anims.length > session.board.length) {
      _anims.removeLast();
    }
    // Completed bottles show their cork without animating on load.
    for (var i = 0; i < _anims.length; i++) {
      if (session.rules.isComplete(session.board[i])) {
        _anims[i].cork = 1;
      } else {
        _anims[i].cork = 0;
      }
    }
  }

  // ---- input ---------------------------------------------------------------

  void tapAt(Offset p) {
    final i = _layout.hitTest(p);
    if (i != null) tapBottle(i);
  }

  void tapBottle(int i) {
    if (session.status != SessionStatus.playing) return;
    if (busy.contains(i)) return;
    _clearHint();
    final b = session.board[i];
    final s = selected;
    if (s == null) {
      if (b.isEmpty || session.rules.isComplete(b)) {
        _anims[i].shake = 0.25;
        events.onInvalid?.call(
          b.isEmpty ? PourCheck.sourceEmpty : PourCheck.sourceLocked,
        );
        _kick();
        return;
      }
      _select(i);
      return;
    }
    if (s == i) {
      _deselect();
      events.onDeselect?.call();
      return;
    }
    final check = session.check(s, i);
    if (check != PourCheck.ok) {
      _anims[i].shake = 0.35;
      _deselect();
      events.onInvalid?.call(check);
      _kick();
      return;
    }
    _startPour(s, i);
  }

  void _select(int i) {
    selected = i;
    _anims[i].liftTarget = 1;
    events.onSelect?.call();
    _kick();
    notifyListeners();
  }

  void _deselect() {
    final s = selected;
    if (s != null && s < _anims.length) _anims[s].liftTarget = 0;
    selected = null;
    _kick();
    notifyListeners();
  }

  void _startPour(int from, int to) {
    final before = session.board;
    final srcSeg = LiquidSegment.fromBottle(before[from]);
    final dstSeg = LiquidSegment.fromBottle(before[to]);
    final ev = session.pour(from, to);
    if (ev == null) return;
    selected = null;
    _anims[from].liftTarget = 0;
    _anims[from].lift = reducedMotion ? 0 : _anims[from].lift;
    _pours.add(
      PourAnimation(
        from: from,
        to: to,
        color: ev.color,
        amount: ev.amount,
        srcBefore: srcSeg,
        dstBefore: dstSeg,
        reducedMotion: reducedMotion,
        revealed: ev.revealed,
      ),
    );
    events.onPour?.call(ev.amount);
    events.onStateChanged?.call();
    _kick();
    notifyListeners();
  }

  /// Instantly completes running pour animations (before undo/restart).
  void _finishPours() {
    if (_pours.isEmpty) return;
    for (final p in List.of(_pours)) {
      p.elapsed = p.duration;
      _completePour(p, silent: true);
    }
    _pours.clear();
  }

  void _completePour(PourAnimation p, {bool silent = false}) {
    final dst = session.board[p.to];
    final da = _anims[p.to];
    if (!silent && !reducedMotion) {
      da.wobble = _layout.baseWidth * 0.06;
      final r = _layout.rects[p.to];
      final g = BottleGeometry.of(dst.shape, r.size);
      da.spawnBubbles(r.width, r.top + g.size.height - g.thickness * 2);
    }
    if (session.rules.isComplete(dst)) {
      da
        ..cork = 0
        ..corkAnimating = true;
      if (!silent) {
        final r = _layout.rects[p.to];
        if (!reducedMotion) {
          particles.burst(r.topCenter, [
            LiquidPalette.of(p.color),
            const Color(0xFFFFFFFF),
            const Color(0xFFFFE08A),
          ]);
        }
        events.onBottleComplete?.call();
      }
    }
    if (p.revealed) {
      final src = session.board[p.from];
      if (src.layers.isNotEmpty) {
        _anims[p.from].reveals[src.layers.length - 1] = 0;
        if (!silent) {
          final r = _layout.rects[p.from];
          if (!reducedMotion) {
            particles.burst(
              r.center,
              [LiquidPalette.of(src.top!.color), const Color(0xFFFFFFFF)],
              count: 10,
              speed: 110,
            );
          }
          events.onReveal?.call();
        }
      }
    }
  }

  // ---- boosters ------------------------------------------------------------

  bool undo() {
    _finishPours();
    _clearHint();
    if (!session.undo()) return false;
    _deselect();
    _victoryFired = false;
    _outFired = false;
    _syncAnims();
    _relayoutIfNeeded();
    events.onStateChanged?.call();
    notifyListeners();
    return true;
  }

  void restart() {
    _finishPours();
    _clearHint();
    session.restart();
    _deselect();
    _victoryFired = false;
    _outFired = false;
    particles.clear();
    _syncAnims();
    _relayout();
    events.onStateChanged?.call();
  }

  bool addExtraBottle() {
    _finishPours();
    if (!session.addExtraBottle()) return false;
    _clearHint();
    _syncAnims();
    _relayout();
    events.onStateChanged?.call();
    return true;
  }

  AssistResult assist() {
    _finishPours();
    final r = session.assist();
    if (r == AssistResult.revealedHidden) {
      for (var i = 0; i < session.board.length; i++) {
        final b = session.board[i];
        for (var j = 0; j < b.layers.length - 1; j++) {
          _anims[i].reveals[j] = 0;
        }
      }
    }
    if (r != AssistResult.unavailable) {
      _outFired = false;
      events.onStateChanged?.call();
      _kick();
      notifyListeners();
    }
    return r;
  }

  /// Finds the next move toward a solution with the local solver, in a
  /// background isolate so the UI never stutters.
  Future<HintResult> hint() async {
    if (hinting || session.status != SessionStatus.playing) {
      return HintResult.busy;
    }
    _finishPours();
    hinting = true;
    notifyListeners();
    final token = ++_hintToken;
    final board = session.board;
    final json = board.toJson();
    List<int>? move;
    try {
      move = await Isolate.run(() => _solveFirstMove(json));
    } catch (_) {
      move = _solveFirstMove(json);
    }
    hinting = false;
    if (token != _hintToken || !identical(board, session.board)) {
      notifyListeners();
      return HintResult.busy;
    }
    if (move == null) {
      notifyListeners();
      return HintResult.noSolution;
    }
    session.hintCount++;
    _deselect();
    _hint = (from: move[0], to: move[1]);
    _anims[move[0]].hint = 2.6;
    _anims[move[1]].hint = 2.6;
    _kick();
    notifyListeners();
    return HintResult.shown;
  }

  ({int from, int to})? get currentHint =>
      _hint != null && _anims[_hint!.from].hint > 0 ? _hint : null;

  void _clearHint() {
    _hintToken++;
    if (_hint != null) {
      for (final a in _anims) {
        a.hint = 0;
      }
      _hint = null;
    }
  }

  void _relayoutIfNeeded() {
    if (_layout.rects.length != session.board.length) _relayout();
  }

  // ---- frame loop ----------------------------------------------------------

  void _kick() {
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    final dt = _last == Duration.zero
        ? 1 / 60
        : math.min(0.05, (elapsed - _last).inMicroseconds / 1e6);
    _last = elapsed;
    _time += dt;

    for (final p in List.of(_pours)) {
      p.elapsed += dt;
      if (p.streaming && !reducedMotion) {
        final lay = _destSurfacePoint(p);
        if (lay != null && _time % 0.05 < dt) {
          particles.splash(lay, LiquidPalette.of(p.color), count: 2);
        }
      }
      if (p.done) {
        _pours.remove(p);
        _completePour(p);
      }
    }
    for (var i = 0; i < _anims.length && i < _layout.rects.length; i++) {
      final r = _layout.rects[i];
      final top = _surfaceY(i);
      _anims[i].update(dt, bottleHeight: r.height, surfaceY: top);
    }
    particles.update(dt);

    if (_pours.isEmpty) _checkEnd();

    final active =
        _pours.isNotEmpty ||
        particles.isActive ||
        _anims.any((a) => a.isAnimating);
    notifyListeners();
    if (!active) _ticker.stop();
  }

  void _checkEnd() {
    final status = session.status;
    if (status == SessionStatus.won && !_victoryFired) {
      _victoryFired = true;
      if (!reducedMotion) {
        particles.confetti(Offset.zero & _size, LiquidPalette.colors);
      }
      events.onWin?.call();
    } else if (status == SessionStatus.outOfMoves && !_outFired) {
      _outFired = true;
      events.onOutOfMoves?.call();
    }
  }

  double _surfaceY(int i) {
    final r = _layout.rects[i];
    final b = session.board[i];
    final g = BottleGeometry.of(b.shape, r.size);
    final frac = b.layers.length / b.capacity;
    final bottom = r.top + g.size.height - g.thickness;
    return bottom - (bottom - (r.top + g.fillTop)) * frac;
  }

  Offset? _destSurfacePoint(PourAnimation p) {
    final r = _layout.rects[p.to];
    final dir = PourAnimation.direction(r, _size.width);
    final lip = PourAnimation.lipTarget(_layout.rects[p.from], r, dir);
    final v = _visualFor(p.to);
    final lay = _approxSurface(v);
    return Offset(lip.dx, lay);
  }

  double _approxSurface(BottleVisual v) {
    final g = v.geometry;
    final total = LiquidSegment.total(v.segments);
    if (total <= 0) return v.origin.dy + g.size.height - g.thickness;
    final poly = transformPoints(g.innerPolygon, v.origin, 0, v.pivot);
    return levelForArea(poly, total * g.unitAreaFor(v.capacity));
  }

  // ---- visuals -------------------------------------------------------------

  PourAnimation? _pourFrom(int i) {
    for (final p in _pours) {
      if (p.from == i) return p;
    }
    return null;
  }

  PourAnimation? _pourTo(int i) {
    for (final p in _pours) {
      if (p.to == i) return p;
    }
    return null;
  }

  BottleVisual _visualFor(int i) {
    final b = session.board[i];
    final a = _anims[i];
    final r = _layout.rects[i];
    final hintLift = _hint != null && _hint!.from == i
        ? r.height * 0.07 * a.hintPulse
        : 0.0;
    final liftPx = r.height * 0.13 * a.lift + hintLift;
    final homeLifted = a.home + Offset(a.shakeOffset, -liftPx);
    var origin = homeLifted;
    var angle = 0.0;
    var segments = LiquidSegment.fromBottle(b);

    final out = _pourFrom(i);
    if (out != null) {
      segments = out.sourceSegments();
      final dstRect = _layout.rects[out.to];
      final dir = PourAnimation.direction(dstRect, _size.width);
      final pose = out.pose(
        shape: b.shape,
        size: r.size,
        capacity: b.capacity,
        home: a.home,
        liftedHome: a.home + Offset(0, -r.height * 0.13),
        lipTarget: PourAnimation.lipTarget(r, dstRect, dir),
        dir: dir,
      );
      origin = pose.origin;
      angle = pose.angle;
    }
    final incoming = _pourTo(i);
    if (incoming != null) segments = incoming.destSegments();

    // Hidden-colour reveal animation.
    if (a.reveals.isNotEmpty && out == null && incoming == null) {
      final seg = <LiquidSegment>[];
      for (var j = 0; j < b.layers.length; j++) {
        final l = b.layers[j];
        final rv = a.reveals[j];
        seg.add(LiquidSegment(l.color, 1, hidden: l.hidden, reveal: rv ?? 1));
      }
      segments = seg;
    }

    final hint = currentHint;
    return BottleVisual(
      shape: b.shape,
      size: r.size,
      origin: origin,
      capacity: b.capacity,
      segments: segments,
      angle: angle,
      tint: b.tint,
      lift: a.lift,
      selected: selected == i,
      hint: a.hintPulse,
      complete: session.rules.isComplete(b),
      cork: a.cork,
      wobble: a.wobble,
      time: _time,
      bubbles: a.bubbles,
      homeBase: Offset(r.center.dx, r.bottom),
      symbols: symbols,
      dim: hint != null && hint.from != i && hint.to != i ? 0.5 : 0,
    );
  }

  List<BottleVisual> visuals() {
    final n = math.min(session.board.length, _layout.rects.length);
    return [for (var i = 0; i < n; i++) _visualFor(i)];
  }

  List<PourStream> streams() {
    final out = <PourStream>[];
    for (final p in _pours) {
      if (!p.streaming) continue;
      final srcV = _visualFor(p.from);
      final dstRect = _layout.rects[p.to];
      final dir = PourAnimation.direction(dstRect, _size.width);
      final g = srcV.geometry;
      final lip = srcV.toWorld(dir > 0 ? g.lipRight : g.lipLeft);
      final surface = _approxSurface(_visualFor(p.to));
      final local =
          (p.t - PourAnimation.phaseA) /
          (PourAnimation.phaseB - PourAnimation.phaseA);
      final head = (local * 9).clamp(0.0, 1.0);
      out.add(
        PourStream(
          from: lip,
          to: Offset(lip.dx, surface),
          color: p.color,
          width:
              _layout.baseWidth *
              0.11 *
              (local > 0.92 ? (1 - local) / 0.08 : 1).clamp(0.2, 1.0),
          progress: head,
          time: _time,
        ),
      );
    }
    return out;
  }

  Set<int> frontIndices() => {for (final p in _pours) p.from, ?selected};

  BoardPainter painter() => BoardPainter(
    visuals: visuals,
    streams: streams,
    particles: particles,
    frontIndices: frontIndices,
    repaint: this,
  );

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

/// Runs in a background isolate.
List<int>? _solveFirstMove(List<Object?> boardJson) {
  final board = Board.fromJson(boardJson);
  final r = Solver(maxNodes: 120000).solve(board);
  if (r == null || r.moves.isEmpty) return null;
  return [r.moves.first.from, r.moves.first.to];
}
