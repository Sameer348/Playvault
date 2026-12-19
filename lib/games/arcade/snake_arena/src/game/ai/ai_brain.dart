import 'dart:math' as math;

import '../../core/constants/game_constants.dart';
import '../collision/spatial_grid.dart';
import '../engine/game_world.dart';
import '../entities/snake.dart';
import 'ai_personality.dart';

/// What an AI snake is currently trying to do (exposed for tests/debug).
enum AiIntent { wander, food, hunt, encircle, flee, evade }

/// Local, deterministic decision-making for one AI snake.
///
/// Every [SkillProfile.reactionTime] seconds it senses danger along nine
/// candidate headings using the spatial grid, picks a goal (food, a target
/// snake, escape) by personality, then steers toward the safest heading
/// that still serves that goal.
class AiBrain {
  AiBrain({
    required this.personality,
    required this.skill,
    required math.Random rng,
  }) : traits = PersonalityTraits.of(personality),
       _rng = rng,
       _timer = rng.nextDouble() * 0.3,
       _wander = rng.nextDouble() * math.pi * 2;

  final AiPersonality personality;
  final PersonalityTraits traits;
  SkillProfile skill;
  final math.Random _rng;

  double _timer;
  double _wander;
  double _huntTimer = 0;
  double _reflexTimer = 0;
  Snake? _target;
  AiIntent intent = AiIntent.wander;
  double _orbitDir = 1;

  static const _offsets = [0.0, -0.35, 0.35, -0.7, 0.7, -1.1, 1.1, -1.6, 1.6];
  final List<double> _danger = List<double>.filled(9, 0);
  final QueryBuffer _buf = QueryBuffer();

  void update(Snake me, GameWorld w, double dt) {
    _timer -= dt;
    if (_huntTimer > 0) _huntTimer -= dt;
    if (_timer > 0) {
      // Reflex: something right in front of the head forces an early
      // decision (how often depends on awareness/skill).
      _reflexTimer -= dt;
      if (_reflexTimer > 0) return;
      _reflexTimer = 0.05;
      final ahead = me.radius + me.speed * 0.18 + 8;
      final px = me.headX + math.cos(me.angle) * ahead;
      final py = me.headY + math.sin(me.angle) * ahead;
      if (!_blocked(me, w, px, py, me.radius * 1.3 + 4) ||
          _rng.nextDouble() > skill.awareness) {
        return;
      }
    }
    _timer = skill.reactionTime * (0.85 + _rng.nextDouble() * 0.3);
    decide(me, w);
  }

  /// One full decision. Public so tests can drive it directly.
  void decide(Snake me, GameWorld w) {
    final hx = me.headX, hy = me.headY;
    final r = me.radius;
    final look = skill.lookahead * (me.boosting ? 1.4 : 1) + r * 2;
    final aware = _rng.nextDouble() < skill.awareness;

    // 1. Sense danger along candidate headings.
    var currentDanger = 0.0;
    for (var k = 0; k < _offsets.length; k++) {
      final a = me.angle + _offsets[k];
      _danger[k] = aware ? _probe(me, w, hx, hy, a, look) : 0;
      if (k == 0) currentDanger = _danger[0];
    }

    // 2. Choose a goal.
    double goal;
    var boost = false;
    final threat = _nearestThreat(me, w);
    final fromCenter = math.sqrt(hx * hx + hy * hy);

    if (fromCenter > w.arenaRadius - look * 1.6) {
      // Near the wall: head back toward the middle.
      goal = math.atan2(-hy, -hx);
      intent = AiIntent.evade;
    } else if (threat != null) {
      goal = math.atan2(hy - threat.headY, hx - threat.headX);
      intent = AiIntent.flee;
      boost = traits.boostTendency > 0.25 && me.mass > 30;
    } else {
      _pickTarget(me, w);
      final t = _target;
      if (t != null && t.alive) {
        final lead = 60 + t.radius * 4 + (t.boosting ? 80 : 0);
        final px = t.headX + math.cos(t.angle) * lead;
        final py = t.headY + math.sin(t.angle) * lead;
        if (traits.encircles && me.count > t.count * 1.5) {
          // Circle around the target to trap it inside our body.
          final ang = math.atan2(hy - t.headY, hx - t.headX) + _orbitDir * 1.25;
          final orbit = 90 + t.radius * 3;
          goal = math.atan2(
            t.headY + math.sin(ang) * orbit - hy,
            t.headX + math.cos(ang) * orbit - hx,
          );
          intent = AiIntent.encircle;
        } else {
          goal = math.atan2(py - hy, px - hx);
          intent = AiIntent.hunt;
          final d = _dist(hx, hy, px, py);
          boost = d < 320 && _rng.nextDouble() < traits.boostTendency;
        }
      } else {
        final f = _bestFood(me, w);
        if (f >= 0) {
          goal = math.atan2(w.food.y[f] - hy, w.food.x[f] - hx);
          intent = AiIntent.food;
          boost =
              w.food.value[f] >= 3 &&
              _rng.nextDouble() < traits.boostTendency * 0.5 &&
              me.mass > 25;
        } else {
          _wander += (_rng.nextDouble() - 0.5) * 0.8;
          goal = _wander;
          intent = AiIntent.wander;
        }
      }
    }

    // 3. Pick the safest heading that serves the goal.
    final dangerWeight = 3.0 * traits.caution;
    var best = 0;
    var bestCost = double.infinity;
    for (var k = 0; k < _offsets.length; k++) {
      final a = me.angle + _offsets[k];
      final cost =
          _danger[k] * dangerWeight +
          _angleDiff(a, goal).abs() * 0.9 +
          _offsets[k].abs() * 0.08;
      if (cost < bestCost) {
        bestCost = cost;
        best = k;
      }
    }
    var steer = me.angle + _offsets[best];
    // When the chosen line is clear, aim straight at the goal for precision.
    if (_danger[best] == 0 &&
        _angleDiff(steer, goal).abs() < 0.4 &&
        (!aware || _probe(me, w, hx, hy, goal, look) == 0)) {
      steer = goal;
    }
    steer += (_rng.nextDouble() - 0.5) * skill.aimNoise;
    me.targetAngle = steer;

    // Emergency: danger right ahead and the escape is clean → burst away.
    if (currentDanger >= 2 &&
        _danger[best] == 0 &&
        me.mass > 24 &&
        _rng.nextDouble() < traits.boostTendency) {
      boost = true;
    }
    if (_danger[best] > 0) boost = false;
    me.wantsBoost = boost && me.mass > GameConstants.minBoostMass + 6;
    me.lookX = math.cos(goal);
    me.lookY = math.sin(goal);
  }

  double _probe(
    Snake me,
    GameWorld w,
    double hx,
    double hy,
    double a,
    double look,
  ) {
    final ca = math.cos(a), sa = math.sin(a);
    var danger = 0.0;
    for (var s = 0; s < _fractions.length; s++) {
      final d = me.radius + look * _fractions[s];
      final px = hx + ca * d, py = hy + sa * d;
      if (px * px + py * py >
          (w.arenaRadius - me.radius * 1.5) *
              (w.arenaRadius - me.radius * 1.5)) {
        danger += _weights[s];
        continue;
      }
      if (_blocked(me, w, px, py, me.radius * 1.3 + 6)) danger += _weights[s];
    }
    return danger;
  }

  static const _fractions = [0.0, 0.15, 0.3, 0.5, 0.75, 1.0];
  static const _weights = [5.0, 4.0, 3.0, 2.0, 1.5, 1.0];

  /// Whether a foreign body segment overlaps a circle at (px, py).
  bool _blocked(Snake me, GameWorld w, double px, double py, double probeR) {
    final n = w.segGrid.query(px, py, probeR + 40, _buf);
    for (var j = 0; j < n; j++) {
      final seg = _buf.data[j];
      if (seg >= w.segCount || w.segOwner[seg] == me.id) continue;
      // Other heads move toward us: give them extra room.
      final rr = probeR + w.segR[seg] + (w.segIndex[seg] == 0 ? 34 : 0);
      final dx = w.segX[seg] - px, dy = w.segY[seg] - py;
      if (dx * dx + dy * dy < rr * rr) return true;
    }
    return false;
  }

  /// A bigger snake's head close by, for cautious personalities.
  Snake? _nearestThreat(Snake me, GameWorld w) {
    final fleeR = 150 + 140 * traits.caution;
    Snake? best;
    var bestD = fleeR * fleeR;
    for (final o in w.snakes) {
      if (!o.alive || identical(o, me)) continue;
      if (o.mass < me.mass * (1.6 - traits.caution * 0.35)) continue;
      final dx = o.headX - me.headX, dy = o.headY - me.headY;
      final d2 = dx * dx + dy * dy;
      if (d2 >= bestD) continue;
      // Only a threat if it is heading toward us.
      final toward = math.cos(o.angle) * -dx + math.sin(o.angle) * -dy;
      if (toward > 0) {
        bestD = d2;
        best = o;
      }
    }
    return best;
  }

  void _pickTarget(Snake me, GameWorld w) {
    if (_target != null && (!_target!.alive || _huntTimer <= 0)) _target = null;
    if (_target != null || traits.aggression == 0) return;
    if (_rng.nextDouble() > traits.aggression * 0.3 * skill.huntScale) return;
    final range = 520.0;
    Snake? best;
    var bestScore = 0.0;
    for (final o in w.snakes) {
      if (!o.alive || identical(o, me) || o.shield > 0) continue;
      // A freshly (re)spawned player gets a grace period.
      if (o.isPlayer && o.age < 8) continue;
      final d = _dist(me.headX, me.headY, o.headX, o.headY);
      if (d > range) continue;
      // Prefer targets we can out-size, and the player for focused AIs.
      final sizeEdge = me.mass / (o.mass + 1);
      if (sizeEdge < 1.1) continue;
      // Bigger prey drops more food, so it is worth more.
      var score = (1 - d / range) * sizeEdge * (o.mass / (o.mass + 30));
      if (o.isPlayer) score *= 1 + traits.playerFocus;
      if (score > bestScore) {
        bestScore = score;
        best = o;
      }
    }
    if (best != null) {
      _target = best;
      _huntTimer = 3 + _rng.nextDouble() * 4;
      _orbitDir = _rng.nextBool() ? 1 : -1;
    }
  }

  int _bestFood(Snake me, GameWorld w) {
    final hx = me.headX, hy = me.headY;
    final range = 260 * traits.greed + me.radius * 4;
    final n = w.foodGrid.query(hx, hy, range, _buf);
    var best = -1;
    var bestScore = 0.0;
    // Competitive snakes bias toward food near the player.
    final player = traits.contestsFood ? w.player : null;
    for (var j = 0; j < n; j++) {
      final f = _buf.data[j];
      if (f >= w.food.count || w.food.eaten[f] != 0) continue;
      final dx = w.food.x[f] - hx, dy = w.food.y[f] - hy;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d > range) continue;
      final ahead =
          (math.cos(me.angle) * dx + math.sin(me.angle) * dy) / (d + 1);
      var score =
          w.food.value[f] * (1 + traits.greed * 0.3) / (d + 40) * (1.4 + ahead);
      if (player != null && player.alive) {
        final pd = _dist(player.headX, player.headY, w.food.x[f], w.food.y[f]);
        if (pd < 250) score *= 1.6;
      }
      if (score > bestScore) {
        bestScore = score;
        best = f;
      }
    }
    return best;
  }

  static double _dist(double ax, double ay, double bx, double by) {
    final dx = ax - bx, dy = ay - by;
    return math.sqrt(dx * dx + dy * dy);
  }

  static double _angleDiff(double a, double b) {
    var d = a - b;
    while (d > math.pi) {
      d -= 2 * math.pi;
    }
    while (d < -math.pi) {
      d += 2 * math.pi;
    }
    return d;
  }
}
