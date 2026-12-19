import 'dart:math' as math;
import 'dart:typed_data';

import '../../core/constants/game_constants.dart';
import '../../models/game_mode.dart';
import '../../models/snake_skin.dart';
import '../ai/ai_brain.dart';
import '../ai/ai_personality.dart';
import '../collision/spatial_grid.dart';
import '../entities/food_field.dart';
import '../entities/particles.dart';
import '../entities/snake.dart';
import '../systems/mode_rules.dart';
import 'game_events.dart';

enum WorldState { running, over }

/// The whole simulation: snakes, food, particles, collisions, AI and
/// mode rules. Pure Dart with no Flutter widgets, so it is unit-testable
/// and could drive any renderer/platform.
class GameWorld {
  GameWorld({
    required this.rules,
    required SnakeSkin playerSkin,
    required this.aiSkins,
    required this.foodPalette,
    int? seed,
    this.arenaRadius = GameConstants.arenaRadius,
    this.onEvent,
    int? foodTarget,
  }) : rng = math.Random(seed),
       foodTarget = foodTarget ?? GameConstants.foodTarget {
    foodGrid = SpatialGrid(extent: arenaRadius + 200, cellSize: 120);
    segGrid = SpatialGrid(extent: arenaRadius + 200, cellSize: 90);
    timeLeft = rules.timeLimit ?? 0;
    for (var i = 0; i < this.foodTarget; i++) {
      _spawnRandomFood();
    }
    player = _makePlayer(playerSkin, 0, 0);
    snakes.add(player);
    if (rules.waves) {
      _startWave();
    } else {
      for (var i = 0; i < rules.aiCount; i++) {
        spawnAi();
      }
    }
    _rebuildGrids();
    _updateRanking();
  }

  final ModeRules rules;
  final List<SnakeSkin> aiSkins;
  final List<int> foodPalette;
  final math.Random rng;
  final double arenaRadius;
  final int foodTarget;
  void Function(GameEvent e)? onEvent;

  final List<Snake> snakes = [];
  late Snake player;
  final FoodField food = FoodField(GameConstants.foodCapacity);
  final ParticleField particles = ParticleField(GameConstants.particleCapacity);
  late final SpatialGrid foodGrid;
  late final SpatialGrid segGrid;

  // Flattened body segments of every live snake, rebuilt each frame.
  Float64List segX = Float64List(2048);
  Float64List segY = Float64List(2048);
  Float64List segR = Float64List(2048);
  Int32List segOwner = Int32List(2048);
  Int32List segIndex = Int32List(2048);
  int segCount = 0;
  final Map<int, Snake> _byId = {};

  WorldState state = WorldState.running;
  double time = 0;
  double timeLeft = 0;
  double survivalTime = 0;
  bool paused = false;

  // Player totals for the whole game (survive respawns).
  int score = 0;
  int foodEaten = 0;
  int kills = 0;
  int maxLength = 0;
  double boostSeconds = 0;
  int deaths = 0;

  /// Why the player last died: a rival's name, or null for the wall.
  String? lastKilledBy;

  /// Death-cause counters (used by balance tests).
  int wallDeaths = 0, bodyDeaths = 0, headOnDeaths = 0;
  bool lastDeathByWall = false;

  int rank = 1;
  int bestRank = 999;
  final List<Snake> ranking = [];

  int wave = 0;
  double waveTimer = 0;
  int level = 0;
  double respawnTimer = 0;
  double _endTimer = -1;
  double _rankTimer = 0;
  int _nextId = 1;
  int _lastGrowthMark = 0;
  bool _warned = false;
  bool _wasBoosting = false;
  final List<double> _pendingAi = [];
  final List<Snake> _dying = [];
  final List<Snake?> _killers = [];
  final QueryBuffer _buf = QueryBuffer();
  final Set<String> _usedNames = {};

  bool get isOver => state == WorldState.over;
  bool get playerAlive => player.alive;
  int get aliveAi {
    var n = 0;
    for (final s in snakes) {
      if (s.alive && !s.isPlayer) n++;
    }
    return n;
  }

  // ---------------------------------------------------------------- spawn

  Snake _makePlayer(SnakeSkin skin, double x, double y) {
    final s = Snake(
      id: 0,
      name: 'You',
      skin: skin,
      isPlayer: true,
      x: x,
      y: y,
      angle: -math.pi / 2,
    )..shield = 2.0;
    _byId[0] = s;
    return s;
  }

  double get currentTier {
    var t = rules.baseTier;
    if (rules.escalates) t += level * 0.3;
    if (rules.waves) t += (wave - 1).clamp(0, 99) * 0.35;
    // Dynamic difficulty: a big, dominant player draws sharper rivals.
    if (!rules.softWalls) {
      t += ((player.mass - 60) / 500).clamp(0.0, 0.6);
    }
    return t.clamp(0.0, 3.0);
  }

  /// Spawns an AI snake somewhere safe and away from the player's view.
  Snake spawnAi({
    double? tier,
    double? x,
    double? y,
    double? angle,
    double? mass,
  }) {
    final skill = SkillProfile.forTier(tier ?? currentTier);
    final personality =
        rules.personalities[rng.nextInt(rules.personalities.length)];
    var px = x ?? 0.0, py = y ?? 0.0;
    if (x == null || y == null) {
      for (var attempt = 0; attempt < 30; attempt++) {
        final a = rng.nextDouble() * math.pi * 2;
        final r = arenaRadius * 0.85 * math.sqrt(rng.nextDouble());
        px = math.cos(a) * r;
        py = math.sin(a) * r;
        final dx = px - player.headX, dy = py - player.headY;
        if (dx * dx + dy * dy < 650 * 650) continue;
        if (_segmentNear(px, py, 160)) continue;
        break;
      }
    }
    final big = rng.nextDouble() < 0.25;
    final startMass =
        mass ??
        GameConstants.startMass +
            rng.nextDouble() * skill.massRange * (big ? 2.2 : 0.6) +
            (rules.softWalls ? 0 : player.mass * 0.25 * rng.nextDouble());
    final id = _nextId++;
    final s =
        Snake(
            id: id,
            name: _pickName(),
            skin: aiSkins[rng.nextInt(aiSkins.length)],
            isPlayer: false,
            x: px,
            y: py,
            angle: angle ?? math.atan2(-py, -px) + (rng.nextDouble() - 0.5),
            mass: startMass,
            brain: AiBrain(
              personality: personality,
              skill: skill,
              rng: math.Random(rng.nextInt(1 << 30)),
            ),
          )
          ..turnSkill = skill.turnSkill
          ..shield = 1.0;
    _byId[id] = s;
    snakes.add(s);
    return s;
  }

  bool _segmentNear(double x, double y, double r) {
    final n = segGrid.query(x, y, r, _buf);
    for (var j = 0; j < n; j++) {
      final s = _buf.data[j];
      if (s >= segCount) continue;
      final dx = segX[s] - x, dy = segY[s] - y;
      if (dx * dx + dy * dy < r * r) return true;
    }
    return false;
  }

  static const _names = [
    'Viper',
    'Nyx',
    'Coil',
    'Zephyr',
    'Fang',
    'Ember',
    'Glint',
    'Rogue',
    'Orbit',
    'Pixel',
    'Nova',
    'Rift',
    'Sly',
    'Quasar',
    'Hex',
    'Mamba',
    'Drift',
    'Echo',
    'Blitz',
    'Volt',
    'Saber',
    'Kite',
    'Lumen',
    'Onyx',
    'Pulse',
    'Raze',
    'Strix',
    'Talon',
    'Umbra',
    'Wisp',
    'Jinx',
    'Krait',
    'Lynx',
    'Moss',
    'Neon',
    'Opal',
    'Prism',
    'Quill',
    'Ripple',
    'Shade',
  ];

  String _pickName() {
    if (_usedNames.length >= _names.length) _usedNames.clear();
    while (true) {
      final n = _names[rng.nextInt(_names.length)];
      if (_usedNames.add(n)) return n;
    }
  }

  void _spawnRandomFood() {
    final a = rng.nextDouble() * math.pi * 2;
    final r = (arenaRadius - 30) * math.sqrt(rng.nextDouble());
    final roll = rng.nextDouble();
    final v = roll < 0.85 ? 1.0 : (roll < 0.97 ? 2.0 : 4.0);
    food.spawn(
      math.cos(a) * r,
      math.sin(a) * r,
      v,
      foodPalette[rng.nextInt(foodPalette.length)],
      rng.nextDouble() * math.pi * 2,
    );
  }

  // ---------------------------------------------------------------- input

  /// [angle] null keeps the current heading.
  void setPlayerInput({double? angle, required bool boost}) {
    if (!player.alive) return;
    if (angle != null) player.targetAngle = angle;
    player.wantsBoost = boost;
  }

  // --------------------------------------------------------------- update

  void update(double rawDt) {
    if (state == WorldState.over || paused) return;
    final dt = rawDt.clamp(0.0, 1 / 30);
    time += dt;

    if (_endTimer >= 0) {
      _endTimer -= dt;
      if (_endTimer < 0) _finish();
    }

    if (rules.timeLimit != null && _endTimer < 0) {
      timeLeft -= dt;
      if (!_warned && timeLeft <= 10) {
        _warned = true;
        _emit(GameEventType.timeWarning);
      }
      if (timeLeft <= 0) {
        timeLeft = 0;
        _finish();
        return;
      }
    }

    if (player.alive) {
      survivalTime += dt;
      if (rules.survivalPointsPerSecond > 0) {
        _survivalAcc += dt * rules.survivalPointsPerSecond;
        if (_survivalAcc >= 1) {
          final p = _survivalAcc.floor();
          score += p;
          _survivalAcc -= p;
        }
      }
    } else if (rules.playerRespawns && _endTimer < 0) {
      respawnTimer -= dt;
      if (respawnTimer <= 0) _respawnPlayer();
    }

    for (final s in snakes) {
      if (s.alive && s.brain != null) s.brain!.update(s, this, dt);
    }

    for (final s in snakes) {
      if (!s.alive) continue;
      s.update(dt, _dropFn);
      if (s.isPlayer) {
        if (s.boosting) boostSeconds += dt;
        if (s.boosting && !_wasBoosting) _emit(GameEventType.boostStart);
        _wasBoosting = s.boosting;
      }
      _enforceWalls(s);
      if (s.boosting) _boostTrail(s);
      if (s.skin.effect != SkinEffect.none) _skinEffect(s, dt);
    }

    _rebuildGrids();
    _eatFood(dt);
    _collide();
    _applyDeaths();
    _modeTick(dt);
    _replenishFood();
    food.tick(dt);
    particles.update(dt);
    food.compact();

    if (player.alive && player.count > maxLength) maxLength = player.count;
    final mark = player.count ~/ 25;
    if (player.alive && mark > _lastGrowthMark) {
      _lastGrowthMark = mark;
      _emit(GameEventType.growth, player.count);
    }

    _rankTimer -= dt;
    if (_rankTimer <= 0) {
      _rankTimer = 0.25;
      _updateRanking();
    }
  }

  double _survivalAcc = 0;
  late final void Function(Snake, double, double, double) _dropFn = _dropFood;

  void _enforceWalls(Snake s) {
    final hx = s.headX, hy = s.headY;
    final limit = arenaRadius - s.radius;
    final d2 = hx * hx + hy * hy;
    if (d2 <= limit * limit) return;
    if (rules.softWalls || s.shield > 0) {
      // Push back inside and steer toward the centre.
      final d = math.sqrt(d2);
      s.xs[0] = hx / d * limit;
      s.ys[0] = hy / d * limit;
      s.targetAngle = math.atan2(-hy, -hx);
      s.angle = s.angle + _wrap(s.targetAngle - s.angle) * 0.2;
    } else {
      wallDeaths++;
      _queueDeath(s, null);
    }
  }

  void _rebuildGrids() {
    var n = 0;
    for (final s in snakes) {
      if (!s.alive) continue;
      n += s.count;
    }
    if (segX.length < n) {
      final cap = n * 2;
      segX = Float64List(cap);
      segY = Float64List(cap);
      segR = Float64List(cap);
      segOwner = Int32List(cap);
      segIndex = Int32List(cap);
    }
    var k = 0;
    for (final s in snakes) {
      if (!s.alive) continue;
      final r = s.radius;
      for (var i = 0; i < s.count; i++) {
        segX[k] = s.xs[i];
        segY[k] = s.ys[i];
        segR[k] = r;
        segOwner[k] = s.id;
        segIndex[k] = i;
        k++;
      }
    }
    segCount = k;
    segGrid.build(segX, segY, segCount);
    foodGrid.build(food.x, food.y, food.count);
  }

  void _eatFood(double dt) {
    for (final s in snakes) {
      if (!s.alive) continue;
      final hx = s.headX, hy = s.headY;
      final eatR = s.radius + 4;
      final magnet = s.radius * 2.6 + 34;
      final n = foodGrid.query(hx, hy, magnet + 12, _buf);
      for (var j = 0; j < n; j++) {
        final f = _buf.data[j];
        if (food.eaten[f] != 0) continue;
        final dx = food.x[f] - hx, dy = food.y[f] - hy;
        final d2 = dx * dx + dy * dy;
        final fr = food.radius[f] * 0.5;
        if (d2 < (eatR + fr) * (eatR + fr)) {
          food.markEaten(f);
          final v = food.value[f];
          s.addMass(v);
          s.foodEaten++;
          if (s.isPlayer) {
            foodEaten++;
            score += (v * GameConstants.pointsPerFood).round();
            _emit(GameEventType.eat, v.round());
            _burst(food.x[f], food.y[f], food.color[f], 4, 70, 0.35, 3);
          }
        } else if (d2 < magnet * magnet) {
          // Orbs drift into nearby mouths.
          final d = math.sqrt(d2);
          final pull = (260 + s.speed) * dt * (1.2 - d / magnet);
          food.x[f] -= dx / d * pull;
          food.y[f] -= dy / d * pull;
        }
      }
    }
  }

  void _collide() {
    for (final a in snakes) {
      if (!a.alive || a.shield > 0) continue;
      final hx = a.headX, hy = a.headY;
      final n = segGrid.query(hx, hy, a.radius + 40, _buf);
      for (var j = 0; j < n; j++) {
        final seg = _buf.data[j];
        final owner = segOwner[seg];
        if (owner == a.id) continue;
        final b = _byId[owner];
        if (b == null || !b.alive || b.shield > 0) continue;
        final rr = a.radius * 0.75 + segR[seg] * 0.8;
        final dx = segX[seg] - hx, dy = segY[seg] - hy;
        if (dx * dx + dy * dy >= rr * rr) continue;
        if (segIndex[seg] == 0) {
          headOnDeaths++;
          // Head-on: the smaller snake loses; near-equal both lose.
          if (a.mass < b.mass * 0.95) {
            _queueDeath(a, b);
          } else if (b.mass < a.mass * 0.95) {
            _queueDeath(b, a);
          } else {
            _queueDeath(a, b);
            _queueDeath(b, a);
          }
        } else {
          bodyDeaths++;
          _queueDeath(a, b);
        }
        break;
      }
    }
  }

  void _queueDeath(Snake s, Snake? killer) {
    if (_dying.contains(s)) return;
    _dying.add(s);
    _killers.add(killer);
  }

  void _applyDeaths() {
    if (_dying.isEmpty) return;
    for (var i = 0; i < _dying.length; i++) {
      final s = _dying[i];
      final killer = _killers[i];
      if (!s.alive) continue;
      killSnake(s, killer);
    }
    _dying.clear();
    _killers.clear();
    snakes.removeWhere((s) => !s.alive && !s.isPlayer);
  }

  /// Kills [s], scattering its body as food. Public for tests.
  void killSnake(Snake s, Snake? killer) {
    s.alive = false;
    s.boosting = false;
    final total = s.mass * 0.8;
    final orbs = (s.count ~/ 2).clamp(4, 180);
    final each = total / orbs;
    final step = s.count / orbs;
    for (var k = 0; k < orbs; k++) {
      final i = (k * step).floor().clamp(0, s.count - 1);
      final c = s.skin.segmentColor(i, s.count, time);
      food.spawn(
        s.xs[i] + (rng.nextDouble() - 0.5) * s.radius * 1.6,
        s.ys[i] + (rng.nextDouble() - 0.5) * s.radius * 1.6,
        each,
        c,
        rng.nextDouble() * math.pi * 2,
      );
    }
    for (var k = 0; k < 26; k++) {
      final i = rng.nextInt(s.count);
      _burst(
        s.xs[i],
        s.ys[i],
        s.skin.segmentColor(i, s.count, time),
        1,
        220,
        0.8,
        5,
      );
    }
    if (killer != null && killer.alive) {
      killer.kills++;
      if (killer.isPlayer) {
        kills++;
        score += GameConstants.pointsPerKill;
        _emit(GameEventType.kill, kills);
      }
    }
    if (s.isPlayer) {
      deaths++;
      lastKilledBy = killer?.name;
      lastDeathByWall = killer == null;
      _emit(GameEventType.playerDeath);
      if (rules.playerRespawns) {
        respawnTimer = rules.softWalls ? 1.0 : 1.6;
        if (rules.respawnPenaltySeconds > 0) {
          timeLeft = math.max(0, timeLeft - rules.respawnPenaltySeconds);
        }
      } else {
        _endTimer = 1.4;
      }
    } else {
      if (_nearPlayer(s.headX, s.headY)) _emit(GameEventType.snakeDeath);
      if (rules.respawnAi) _pendingAi.add(1.5 + rng.nextDouble() * 2.5);
    }
  }

  bool _nearPlayer(double x, double y) {
    final dx = x - player.headX, dy = y - player.headY;
    return dx * dx + dy * dy < 900 * 900;
  }

  void _respawnPlayer() {
    var x = 0.0, y = 0.0;
    for (var attempt = 0; attempt < 30; attempt++) {
      final a = rng.nextDouble() * math.pi * 2;
      final r = arenaRadius * 0.7 * math.sqrt(rng.nextDouble());
      x = math.cos(a) * r;
      y = math.sin(a) * r;
      if (!_segmentNear(x, y, 300)) break;
    }
    final skin = player.skin;
    snakes.remove(player);
    player = _makePlayer(skin, x, y);
    snakes.add(player);
    _lastGrowthMark = player.count ~/ 25;
    _emit(GameEventType.playerRespawn);
  }

  void _modeTick(double dt) {
    // Pending AI respawns.
    for (var i = _pendingAi.length - 1; i >= 0; i--) {
      _pendingAi[i] -= dt;
      if (_pendingAi[i] <= 0) {
        _pendingAi.removeAt(i);
        if (aliveAi < targetAiCount) spawnAi();
      }
    }
    if (rules.escalates) {
      final lv = (time / 60).floor();
      if (lv > level) {
        level = lv;
        _emit(GameEventType.waveStart, level + 1);
      }
      // Fill toward the growing target.
      if (aliveAi + _pendingAi.length < targetAiCount) _pendingAi.add(1.0);
    }
    if (rules.waves) {
      waveTimer += dt;
      if (aliveAi == 0 || waveTimer > 50) {
        if (aliveAi == 0 && wave > 0) score += 250 * wave;
        _startWave();
      }
    }
  }

  int get targetAiCount {
    if (rules.escalates) {
      return math.min(rules.maxAiCount, rules.aiCount + level);
    }
    return rules.aiCount;
  }

  void _startWave() {
    wave++;
    waveTimer = 0;
    final count = math.min(
      rules.aiCount + wave - 1,
      rules.maxAiCount - aliveAi,
    );
    for (var i = 0; i < count; i++) {
      spawnAi();
    }
    if (wave > 1) _emit(GameEventType.waveStart, wave);
  }

  void _replenishFood() {
    var budget = 6;
    while (food.count < foodTarget && budget-- > 0) {
      _spawnRandomFood();
    }
  }

  void _dropFood(Snake s, double x, double y, double v) {
    food.spawn(
      x + (rng.nextDouble() - 0.5) * 8,
      y + (rng.nextDouble() - 0.5) * 8,
      v,
      s.skin.glowColor.toARGB32(),
      rng.nextDouble() * 6.28,
    );
  }

  void _burst(
    double x,
    double y,
    int color,
    int n,
    double speed,
    double life,
    double size,
  ) {
    final k = (n * particles.density).ceil();
    for (var i = 0; i < k; i++) {
      final a = rng.nextDouble() * math.pi * 2;
      final v = speed * (0.4 + rng.nextDouble() * 0.6);
      particles.emit(
        x,
        y,
        math.cos(a) * v,
        math.sin(a) * v,
        life * (0.6 + rng.nextDouble() * 0.4),
        size,
        color,
      );
    }
  }

  void _boostTrail(Snake s) {
    if (particles.density <= 0) return;
    if (!s.isPlayer && !_nearPlayer(s.headX, s.headY)) return;
    final i = (s.count * 0.15).floor();
    particles.emit(
      s.xs[i] + (rng.nextDouble() - 0.5) * s.radius,
      s.ys[i] + (rng.nextDouble() - 0.5) * s.radius,
      -math.cos(s.angle) * 40,
      -math.sin(s.angle) * 40,
      0.45,
      s.radius * 0.5,
      s.skin.glowColor.toARGB32(),
    );
  }

  void _skinEffect(Snake s, double dt) {
    if (particles.density <= 0) return;
    final rate = (s.isPlayer ? 14.0 : 5.0) * particles.density;
    if (!s.isPlayer && !_nearPlayer(s.headX, s.headY)) return;
    if (rng.nextDouble() > rate * dt) return;
    final i = rng.nextInt(s.count);
    final x = s.xs[i], y = s.ys[i];
    final r = s.radius;
    switch (s.skin.effect) {
      case SkinEffect.fire:
        particles.emit(
          x,
          y,
          (rng.nextDouble() - 0.5) * 30,
          -40 - rng.nextDouble() * 40,
          0.6,
          r * 0.45,
          0xFFFF8A2A,
        );
      case SkinEffect.frost:
        particles.emit(
          x,
          y,
          (rng.nextDouble() - 0.5) * 30,
          (rng.nextDouble() - 0.5) * 30,
          0.9,
          r * 0.3,
          0xFFE6F8FF,
        );
      case SkinEffect.bubbles:
        particles.emit(
          x,
          y,
          (rng.nextDouble() - 0.5) * 10,
          -30,
          1.1,
          r * 0.35,
          0xAA9BEFFF,
        );
      case SkinEffect.stardust:
        particles.emit(
          x,
          y,
          (rng.nextDouble() - 0.5) * 20,
          (rng.nextDouble() - 0.5) * 20,
          1.2,
          r * 0.22,
          0xFFFFF1B8,
        );
      case SkinEffect.electric:
        particles.emit(
          x,
          y,
          (rng.nextDouble() - 0.5) * 160,
          (rng.nextDouble() - 0.5) * 160,
          0.25,
          r * 0.25,
          0xFFBFF7FF,
        );
      case SkinEffect.hearts:
        particles.emit(
          x,
          y,
          (rng.nextDouble() - 0.5) * 16,
          -26,
          1.0,
          r * 0.35,
          0xFFFF7EC8,
        );
      case SkinEffect.sparkle:
        particles.emit(x, y, 0, 0, 0.7, r * 0.3, 0xFFFFFFFF);
      case SkinEffect.none:
        break;
    }
  }

  void _updateRanking() {
    ranking
      ..clear()
      ..addAll(snakes.where((s) => s.alive));
    ranking.sort((a, b) => b.mass.compareTo(a.mass));
    if (player.alive) {
      final r = ranking.indexOf(player) + 1;
      if (r == 1 && rank != 1 && time > 1) _emit(GameEventType.rankUp, 1);
      rank = r;
      if (r < bestRank) bestRank = r;
    }
  }

  void _finish() {
    if (state == WorldState.over) return;
    state = WorldState.over;
    if (player.alive && player.count > maxLength) maxLength = player.count;
    _emit(GameEventType.gameOver);
  }

  /// Ends the game now (practice "end session", or quitting).
  void endNow() => _finish();

  /// Whether the game ended by a final death (vs timer / manual end).
  bool get endedByDeath => !player.alive && !rules.playerRespawns;

  void _emit(GameEventType t, [int v = 0]) => onEvent?.call(GameEvent(t, v));

  static double _wrap(double a) {
    while (a > math.pi) {
      a -= 2 * math.pi;
    }
    while (a < -math.pi) {
      a += 2 * math.pi;
    }
    return a;
  }

  Difficulty get difficulty => rules.difficulty;
}
