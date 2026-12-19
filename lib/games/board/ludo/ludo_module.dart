import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import '../../../shared/dice_face.dart';
import 'logic/ludo_engine.dart';

class LudoModule extends GameModule {
  const LudoModule();

  @override
  GameMeta get meta => const GameMeta(
    id: 'ludo',
    name: 'Ludo',
    tagline: 'Race all four tokens home',
    description:
        'The classic race game for 2 to 4 players. Roll a 6 to bring a '
        'token out, race it around the board and into your home column. '
        'Land on an opponent to send them back to their yard. Play against '
        'the computer or pass the phone around.',
    category: GameCategory.board,
    icon: Icons.casino_rounded,
    accent: Color(0xFFE05A4F),
    minPlayers: 2,
    maxPlayers: 4,
    scoreLabel: 'Wins',
    variants: ['Classic', 'Quick'],
    instructions: [
      'Roll a 6 to move a token out of your yard.',
      'Tap a glowing token to move it. A 6 gives you another roll; three '
          '6s in a row lose the turn.',
      'Land on an opponent to capture it. Stars and start squares are safe.',
      'Reach home with an exact roll. Classic: all four home to win. '
          'Quick: the first token home wins.',
      'Difficulty sets how clever the computer players are.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => LudoSession(launch);
}

const ludoColors = <LudoColor, Color>{
  LudoColor.red: Color(0xFFE05A4F),
  LudoColor.green: Color(0xFF43B581),
  LudoColor.yellow: Color(0xFFE6B85C),
  LudoColor.blue: Color(0xFF4A90D9),
};

/// What the view should animate next.
sealed class LudoEvent {
  const LudoEvent();
}

class RolledEvent extends LudoEvent {
  const RolledEvent(this.roll);
  final LudoRoll roll;
}

class MovedEvent extends LudoEvent {
  const MovedEvent(this.move);
  final LudoMove move;
}

class LudoSession extends GameSession {
  LudoSession(super.launch) {
    final saved = launch.savedState;
    _wins = (saved?['wins'] as int?) ?? 0;
    final cur = saved?['current'];
    if (cur is Map &&
        cur['setup'] == launch.setupKey &&
        cur['difficulty'] == launch.difficulty.name) {
      final restored = LudoEngine.fromJson(
        (cur['state'] as Map).cast<String, Object?>(),
      );
      if (restored != null && !restored.isOver) engine = restored;
    }
    engine ??= _newEngine();
    _hud = ValueNotifier(_hudState());
  }

  LudoEngine? engine;
  LudoEngine get e => engine!;
  final LudoAi _ai = LudoAi();
  late final ValueNotifier<HudState> _hud;
  int _wins = 0;
  Timer? _timer;
  bool busy = false;

  final ValueNotifier<LudoEvent?> lastEvent = ValueNotifier(null);
  final ValueNotifier<int> revision = ValueNotifier(0);

  int get _aiLevel => switch (launch.difficulty) {
    Difficulty.easy => 0,
    Difficulty.medium => 1,
    Difficulty.hard => 2,
  };

  LudoEngine _newEngine() {
    final colors = colorsFor(launch.playerCount.clamp(2, 4));
    return LudoEngine(
      variant: launch.variant == 1 ? LudoVariant.quick : LudoVariant.classic,
      players: [
        for (var i = 0; i < colors.length; i++)
          LudoPlayer(
            color: colors[i],
            isAi: i > 0 && launch.vsComputer,
            name: i == 0
                ? 'You'
                : (launch.vsComputer ? 'CPU $i' : 'Player ${i + 1}'),
          ),
      ],
    );
  }

  bool get _humanTurn => !e.isOver && !e.currentPlayer.isAi;
  bool get canRoll =>
      _humanTurn && !busy && !isPaused && e.phase == LudoPhase.awaitingRoll;
  bool get choosing =>
      _humanTurn && !busy && !isPaused && e.phase == LudoPhase.awaitingMove;

  @override
  ValueListenable<HudState> get hud => _hud;

  HudState _hudState() {
    final p = e.currentPlayer;
    final title = e.isOver
        ? '${e.players[e.winner!].name} won'
        : p.isAi
        ? '${p.name} is playing'
        : (p.name == 'You' ? 'Your turn' : "${p.name}'s turn");
    final detail = e.phase == LudoPhase.awaitingMove && !p.isAi
        ? 'Tap a glowing token'
        : 'Turn ${e.turn}  ·  ${launch.variant == 1 ? 'Quick' : 'Classic'}';
    return HudState(title: title, detail: detail);
  }

  void _refresh() {
    _hud.value = _hudState();
    revision.value++;
  }

  void _haptic(Future<void> Function() f) {
    launch.feel(f);
  }

  void roll() {
    if (!canRoll) return;
    _doRoll();
  }

  void _doRoll() {
    busy = true;
    _haptic(HapticFeedback.selectionClick);
    lastEvent.value = RolledEvent(e.roll());
    _refresh();
  }

  void tapToken(int t) {
    if (!choosing || !e.movable.contains(t)) return;
    _doMove(t);
  }

  void _doMove(int t) {
    _timer?.cancel();
    busy = true;
    lastEvent.value = MovedEvent(e.move(t));
    _refresh();
  }

  /// The view finished animating [ev].
  void animationDone(LudoEvent ev) {
    busy = false;
    switch (ev) {
      case RolledEvent(:final roll):
        if (roll.forfeited) {
          emit(
            GameNotice(
              'Three 6s in a row — ${e.players[roll.player].name} loses the turn',
            ),
          );
        }
      case MovedEvent(:final move):
        if (move.captures.isNotEmpty) _haptic(HapticFeedback.heavyImpact);
        if (move.won) {
          _finish();
          return;
        }
        emit(SaveRequested(_save()));
    }
    _refresh();
    _next();
  }

  void _finish() {
    final w = e.winner!;
    final humanWon = !e.players[w].isAi;
    if (humanWon && launch.vsComputer) {
      _wins++;
      emit(ScoreUpdated(_wins));
    }
    _refresh();
    emit(SaveRequested(_save(includeCurrent: false)));
    final name = e.players[w].name;
    emit(
      GameCompleted(
        won: humanWon,
        score: _wins,
        title: name == 'You' ? 'You win!' : '$name wins',
        message: 'Finished in ${e.turn} turns',
      ),
    );
  }

  /// Schedules whatever happens next without player input.
  void _next() {
    _timer?.cancel();
    if (isPaused || busy || e.isOver) return;
    final p = e.currentPlayer;
    if (e.phase == LudoPhase.awaitingRoll) {
      if (p.isAi) _timer = Timer(const Duration(milliseconds: 650), _doRoll);
      return;
    }
    // Awaiting a move.
    final options = e.movable;
    final tokens = p.tokens;
    final allSame = options.every((t) => tokens[t] == tokens[options.first]);
    if (p.isAi) {
      _timer = Timer(
        const Duration(milliseconds: 420),
        () => _doMove(_ai.choose(e, _aiLevel)),
      );
    } else if (allSame) {
      // Only one real choice: move it for the player.
      _timer = Timer(
        const Duration(milliseconds: 260),
        () => _doMove(options.first),
      );
    }
  }

  void start() => _next();

  @override
  void pause() {
    super.pause();
    _timer?.cancel();
  }

  @override
  void resume() {
    super.resume();
    _next();
  }

  @override
  void restart() {
    _timer?.cancel();
    engine = _newEngine();
    busy = false;
    lastEvent.value = null;
    _refresh();
    emit(SaveRequested(_save()));
    _next();
  }

  Map<String, dynamic> _save({bool includeCurrent = true}) => {
    'wins': _wins,
    if (includeCurrent && !e.isOver)
      'current': {
        'difficulty': launch.difficulty.name,
        'setup': launch.setupKey,
        'state': e.toJson(),
      },
  };

  @override
  Map<String, dynamic>? saveState() => _save();

  @override
  Widget buildView(BuildContext context) => _LudoView(session: this);

  @override
  void dispose() {
    _timer?.cancel();
    _hud.dispose();
    lastEvent.dispose();
    revision.dispose();
    super.dispose();
  }
}

// ---------------------------------------------------------------- geometry

/// Board geometry on a 15 × 15 grid. Returned offsets are cell centres in
/// cell units (multiply by the cell size).
abstract final class LudoGeometry {
  static const List<(int, int)> track = [
    (1, 6),
    (2, 6),
    (3, 6),
    (4, 6),
    (5, 6),
    (6, 5),
    (6, 4),
    (6, 3),
    (6, 2),
    (6, 1),
    (6, 0),
    (7, 0),
    (8, 0),
    (8, 1),
    (8, 2),
    (8, 3),
    (8, 4),
    (8, 5),
    (9, 6),
    (10, 6),
    (11, 6),
    (12, 6),
    (13, 6),
    (14, 6),
    (14, 7),
    (14, 8),
    (13, 8),
    (12, 8),
    (11, 8),
    (10, 8),
    (9, 8),
    (8, 9),
    (8, 10),
    (8, 11),
    (8, 12),
    (8, 13),
    (8, 14),
    (7, 14),
    (6, 14),
    (6, 13),
    (6, 12),
    (6, 11),
    (6, 10),
    (6, 9),
    (5, 8),
    (4, 8),
    (3, 8),
    (2, 8),
    (1, 8),
    (0, 8),
    (0, 7),
    (0, 6),
  ];

  static (int, int) homeColumn(LudoColor c, int i) => switch (c) {
    LudoColor.red => (1 + i, 7),
    LudoColor.green => (7, 1 + i),
    LudoColor.yellow => (13 - i, 7),
    LudoColor.blue => (7, 13 - i),
  };

  static (int, int) yardOrigin(LudoColor c) => switch (c) {
    LudoColor.red => (0, 0),
    LudoColor.green => (9, 0),
    LudoColor.yellow => (9, 9),
    LudoColor.blue => (0, 9),
  };

  static const _spots = [
    Offset(2, 2),
    Offset(4, 2),
    Offset(2, 4),
    Offset(4, 4),
  ];

  static Offset _cell((int, int) c) => Offset(c.$1 + 0.5, c.$2 + 0.5);

  static Offset position(LudoColor color, int progress, int token) {
    if (progress < 0) {
      final o = yardOrigin(color);
      return Offset(o.$1.toDouble(), o.$2.toDouble()) + _spots[token];
    }
    if (progress <= kLastTrackStep) {
      return _cell(track[absoluteSquare(color, progress)!]);
    }
    if (progress < kHome) return _cell(homeColumn(color, progress - 51));
    // Finished: small cluster inside the colour's centre triangle.
    final base = switch (color) {
      LudoColor.red => const Offset(6.55, 7.5),
      LudoColor.green => const Offset(7.5, 6.55),
      LudoColor.yellow => const Offset(8.45, 7.5),
      LudoColor.blue => const Offset(7.5, 8.45),
    };
    final spread = color == LudoColor.red || color == LudoColor.yellow
        ? Offset(0, (token - 1.5) * 0.3)
        : Offset((token - 1.5) * 0.3, 0);
    return base + spread;
  }
}

// ---------------------------------------------------------------- view

class _LudoView extends StatefulWidget {
  const _LudoView({required this.session});
  final LudoSession session;
  @override
  State<_LudoView> createState() => _LudoViewState();
}

class _LudoViewState extends State<_LudoView> with TickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this);
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  )..repeat(reverse: true);
  bool _diceRolling = false;
  LudoMove? _moving;

  LudoSession get s => widget.session;

  @override
  void initState() {
    super.initState();
    s.lastEvent.addListener(_onEvent);
    WidgetsBinding.instance.addPostFrameCallback((_) => s.start());
  }

  Future<void> _onEvent() async {
    final ev = s.lastEvent.value;
    if (ev == null) return;
    switch (ev) {
      case RolledEvent():
        setState(() => _diceRolling = true);
        await Future<void>.delayed(const Duration(milliseconds: 450));
        if (!mounted) return;
        setState(() => _diceRolling = false);
        if (ev.roll.passed) {
          await Future<void>.delayed(const Duration(milliseconds: 450));
        }
        if (mounted) s.animationDone(ev);
      case MovedEvent(:final move):
        _moving = move;
        final steps = move.path.length;
        _anim.duration = Duration(
          milliseconds: 140 * steps + (move.captures.isEmpty ? 0 : 380),
        );
        await _anim.forward(from: 0);
        if (!mounted) return;
        setState(() => _moving = null);
        s.animationDone(ev);
    }
  }

  @override
  void dispose() {
    s.lastEvent.removeListener(_onEvent);
    _anim.dispose();
    _pulse.dispose();
    super.dispose();
  }

  /// Position (cell units) of every token right now, animation included.
  Offset _tokenPos(int p, int t) {
    final e = s.e;
    final color = e.players[p].color;
    final m = _moving;
    if (m == null) {
      return LudoGeometry.position(color, e.players[p].tokens[t], t);
    }
    final steps = m.path.length;
    final total = 140.0 * steps + (m.captures.isEmpty ? 0 : 380);
    final moveFrac = 140.0 * steps / total;
    final v = _anim.value;
    if (m.player == p && m.token == t) {
      final k = (v / moveFrac).clamp(0.0, 1.0) * steps;
      final i = k.floor().clamp(0, steps - 1);
      final f = Curves.easeInOut.transform((k - i).clamp(0.0, 1.0));
      final a = i == 0
          ? LudoGeometry.position(color, m.from, t)
          : LudoGeometry.position(color, m.path[i - 1], t);
      final b = LudoGeometry.position(color, m.path[i], t);
      return Offset.lerp(a, b, f)! - Offset(0, math.sin(f * math.pi) * 0.25);
    }
    for (final c in m.captures) {
      if (c.player == p && c.token == t) {
        final k = ((v - moveFrac) / (1 - moveFrac)).clamp(0.0, 1.0);
        return Offset.lerp(
          LudoGeometry.position(color, c.fromProgress, t),
          LudoGeometry.position(color, -1, t),
          Curves.easeInOutCubic.transform(k),
        )!;
      }
    }
    return LudoGeometry.position(color, e.players[p].tokens[t], t);
  }

  void _onTap(Offset local, double cell) {
    if (!s.choosing) return;
    final p = s.e.current;
    int? best;
    var bestD = 0.75; // cells
    for (final t in s.e.movable) {
      final d = (_tokenPos(p, t) - local / cell).distance;
      if (d < bestD) {
        bestD = d;
        best = t;
      }
    }
    if (best != null) s.tapToken(best);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth > c.maxHeight;
        const pad = Space.md;
        final panel = wide ? 230.0 : 180.0;
        final side = wide
            ? math.min(c.maxHeight - pad * 2, c.maxWidth - panel - pad * 3)
            : math.min(c.maxWidth - pad * 2, c.maxHeight - panel - pad * 2);
        final cell = side / 15;
        final board = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _onTap(d.localPosition, cell),
          child: AnimatedBuilder(
            animation: Listenable.merge([_anim, _pulse, s.revision]),
            builder: (context, _) => CustomPaint(
              size: Size.square(side),
              painter: _LudoPainter(
                view: this,
                cell: cell,
                pulse: _pulse.value,
              ),
            ),
          ),
        );
        final controls = SizedBox(
          width: wide ? panel : null,
          height: wide ? null : panel,
          child: _LudoPanel(view: this),
        );
        return Padding(
          padding: const EdgeInsets.all(pad),
          child: wide
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    board,
                    const SizedBox(width: pad),
                    controls,
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    board,
                    const SizedBox(height: pad),
                    controls,
                  ],
                ),
        );
      },
    );
  }
}

class _LudoPanel extends StatelessWidget {
  const _LudoPanel({required this.view});
  final _LudoViewState view;

  @override
  Widget build(BuildContext context) {
    final s = view.s;
    return ValueListenableBuilder<int>(
      valueListenable: s.revision,
      builder: (context, _, _) {
        final e = s.e;
        final color = ludoColors[e.currentPlayer.color]!;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Wrap(
              alignment: WrapAlignment.center,
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                for (var i = 0; i < e.players.length; i++)
                  _Seat(
                    player: e.players[i],
                    active: i == e.current && !e.isOver,
                  ),
              ],
            ),
            const SizedBox(height: Space.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                DiceFace(
                  value: e.dice,
                  rolling: view._diceRolling,
                  size: 56,
                  color: AppColors.light,
                  pipColor: color.withValues(alpha: 1),
                ),
                const SizedBox(width: Space.lg),
                FilledButton.icon(
                  onPressed: s.canRoll ? s.roll : null,
                  icon: const Icon(Icons.casino_rounded),
                  label: const Text('Roll'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(132, 56),
                    disabledBackgroundColor: AppColors.card,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _Seat extends StatelessWidget {
  const _Seat({required this.player, required this.active});
  final LudoPlayer player;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = ludoColors[player.color]!;
    return AnimatedContainer(
      duration: Motion.normal,
      padding: const EdgeInsets.symmetric(
        horizontal: Space.md,
        vertical: Space.sm,
      ),
      decoration: BoxDecoration(
        color: active ? color.withValues(alpha: 0.18) : AppColors.surface,
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(
          color: active ? color : AppColors.outline,
          width: active ? 1.5 : 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(radius: 6, backgroundColor: color),
          const SizedBox(width: Space.sm),
          Text(
            player.name,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          const SizedBox(width: Space.sm),
          Text(
            '${player.homeCount}/4',
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 13,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _LudoPainter extends CustomPainter {
  _LudoPainter({required this.view, required this.cell, required this.pulse});
  final _LudoViewState view;
  final double cell;
  final double pulse;

  Rect _r(num x, num y, [num w = 1, num h = 1]) =>
      Rect.fromLTWH(x * cell, y * cell, w * cell, h * cell);

  @override
  void paint(Canvas canvas, Size size) {
    final e = view.s.e;
    final present = {for (final p in e.players) p.color};
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, cell * 0.04)
      ..color = AppColors.background.withValues(alpha: 0.18);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(cell * 0.5)),
      Paint()..color = AppColors.light,
    );

    // Yards.
    for (final c in LudoColor.values) {
      final o = LudoGeometry.yardOrigin(c);
      final color = ludoColors[c]!.withValues(
        alpha: present.contains(c) ? 1 : 0.35,
      );
      final outer = RRect.fromRectAndRadius(
        _r(o.$1, o.$2, 6, 6).deflate(cell * 0.12),
        Radius.circular(cell * 0.6),
      );
      canvas.drawRRect(outer, Paint()..color = color);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          _r(o.$1 + 1, o.$2 + 1, 4, 4),
          Radius.circular(cell * 0.45),
        ),
        Paint()..color = AppColors.light,
      );
      for (var t = 0; t < 4; t++) {
        final p = LudoGeometry.position(c, -1, t) * cell;
        canvas.drawCircle(
          p,
          cell * 0.42,
          Paint()..color = color.withValues(alpha: 0.28),
        );
      }
    }

    // Track squares, coloured start squares, stars.
    for (var i = 0; i < LudoGeometry.track.length; i++) {
      final (x, y) = LudoGeometry.track[i];
      final r = _r(x, y);
      LudoColor? startOf;
      for (final c in LudoColor.values) {
        if (startOffset(c) == i) startOf = c;
      }
      if (startOf != null) {
        canvas.drawRect(r, Paint()..color = ludoColors[startOf]!);
      }
      canvas.drawRect(r, line);
      if (kSafeSquares.contains(i) && startOf == null) {
        _star(
          canvas,
          r.center,
          cell * 0.3,
          AppColors.textMuted.withValues(alpha: 0.7),
        );
      }
    }
    // Home columns.
    for (final c in LudoColor.values) {
      for (var i = 0; i < 5; i++) {
        final (x, y) = LudoGeometry.homeColumn(c, i);
        canvas.drawRect(
          _r(x, y),
          Paint()..color = ludoColors[c]!.withValues(alpha: 0.85),
        );
        canvas.drawRect(_r(x, y), line);
      }
    }
    // Centre triangles.
    final ctr = _r(7.5, 7.5, 0, 0).topLeft;
    final corners = [
      _r(6, 6).topLeft,
      _r(9, 6).topLeft,
      _r(9, 9).topLeft,
      _r(6, 9).topLeft,
    ];
    final tri = {
      LudoColor.green: (corners[0], corners[1]),
      LudoColor.yellow: (corners[1], corners[2]),
      LudoColor.blue: (corners[2], corners[3]),
      LudoColor.red: (corners[3], corners[0]),
    };
    for (final entry in tri.entries) {
      canvas.drawPath(
        Path()
          ..moveTo(ctr.dx, ctr.dy)
          ..lineTo(entry.value.$1.dx, entry.value.$1.dy)
          ..lineTo(entry.value.$2.dx, entry.value.$2.dy)
          ..close(),
        Paint()..color = ludoColors[entry.key]!,
      );
    }

    // Tokens: count shared squares so stacked tokens stay visible.
    final occupancy = <String, int>{};
    final drawn = <String, int>{};
    final pos = <(int, int), Offset>{};
    for (var p = 0; p < e.players.length; p++) {
      for (var t = 0; t < 4; t++) {
        final o = view._tokenPos(p, t);
        pos[(p, t)] = o;
        final key = '${o.dx.toStringAsFixed(2)},${o.dy.toStringAsFixed(2)}';
        occupancy[key] = (occupancy[key] ?? 0) + 1;
      }
    }
    final choosing = view.s.choosing;
    for (var p = 0; p < e.players.length; p++) {
      for (var t = 0; t < 4; t++) {
        var o = pos[(p, t)]!;
        final key = '${o.dx.toStringAsFixed(2)},${o.dy.toStringAsFixed(2)}';
        final n = occupancy[key]!;
        final k = drawn[key] = (drawn[key] ?? -1) + 1;
        final finished = e.players[p].tokens[t] == kHome;
        if (n > 1 && !finished) o += Offset((k - (n - 1) / 2) * 0.28, 0);
        final glow = choosing && p == e.current && e.movable.contains(t);
        _token(
          canvas,
          o * cell,
          ludoColors[e.players[p].color]!,
          small: finished || n > 2,
          glow: glow,
        );
      }
    }
  }

  void _token(
    Canvas canvas,
    Offset c,
    Color color, {
    bool small = false,
    bool glow = false,
  }) {
    final r = cell * (small ? 0.26 : 0.36);
    if (glow) {
      canvas.drawCircle(
        c,
        r * (1.45 + 0.25 * pulse),
        Paint()..color = AppColors.gold.withValues(alpha: 0.35 + 0.3 * pulse),
      );
    }
    canvas.drawCircle(
      c + Offset(0, r * 0.22),
      r,
      Paint()..color = const Color(0x55000000),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()..color = Color.lerp(color, Colors.black, 0.25)!,
    );
    canvas.drawCircle(
      c - Offset(0, r * 0.08),
      r * 0.78,
      Paint()..color = color,
    );
    canvas.drawCircle(
      c - Offset(r * 0.25, r * 0.32),
      r * 0.2,
      Paint()..color = Colors.white.withValues(alpha: 0.55),
    );
  }

  void _star(Canvas canvas, Offset c, double r, Color color) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final rr = i.isEven ? r : r * 0.45;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p = c + Offset(math.cos(a), math.sin(a)) * rr;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path..close(), Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _LudoPainter old) => true;
}
