import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import '../../../shared/dice_face.dart';
import 'logic/ai_engine.dart';
import 'logic/board_cell.dart';
import 'logic/board_engine.dart';
import 'logic/game_engine.dart';
import 'logic/game_settings.dart';
import 'logic/game_state.dart';
import 'logic/player.dart';

/// Snakes & Ladders, ported from the standalone Hiss & Climb app.
class SnakesLaddersModule extends GameModule {
  const SnakesLaddersModule();

  @override
  GameMeta get meta => const GameMeta(
    id: 'snakes_ladders',
    name: 'Snakes & Ladders',
    tagline: 'Climb the ladders, dodge the snakes',
    description:
        'Race your token from the start pad to square 100. Ladders carry '
        'you up, snakes send you sliding down. Play against computer '
        'opponents or pass the phone around with friends. Action mode adds '
        'bonus squares: extra rolls, boosts, shields and lucky stars.',
    category: GameCategory.board,
    icon: Icons.stairs_rounded,
    accent: Color(0xFF43B581),
    minPlayers: 2,
    maxPlayers: 4,
    difficulties: [Difficulty.medium],
    scoreLabel: 'Wins',
    variants: ['Classic', 'Action'],
    instructions: [
      'Tap Roll on your turn. Your token moves that many squares.',
      'Land on a ladder to climb it; land on a snake head and slide down.',
      'A 6 gives you another roll. You must land exactly on 100 to win.',
      'Action mode: ★ lets you re-roll, ⟳ rolls again, » jumps 3, '
          '⛨ blocks a snake, ⏸ skips your next turn.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => SnakesLaddersSession(launch);
}

Map<TokenColor, Color> get tokenColors => <TokenColor, Color>{
  TokenColor.red: Color(0xFFE05A4F),
  TokenColor.blue: Color(0xFF4A90D9),
  TokenColor.yellow: AppColors.gold,
  TokenColor.green: AppColors.emerald,
};

String playerName(PlayerSpec p, int i) =>
    p.name.isNotEmpty ? p.name : 'Player ${i + 1}';

class SnakesLaddersSession extends GameSession {
  SnakesLaddersSession(super.launch) {
    final saved = launch.savedState;
    _wins = (saved?['wins'] as int?) ?? 0;
    final cur = saved?['current'];
    if (cur is Map && cur['setup'] == launch.setupKey) {
      try {
        final st = GameState.fromJson(
          (cur['state'] as Map).cast<String, Object?>(),
        );
        if (!st.isOver) engine = GameEngine.resume(st);
      } catch (_) {
        /* corrupt save: start fresh */
      }
    }
    engine ??= _newEngine();
    _hud = ValueNotifier(_hudState());
  }

  GameEngine? engine;
  GameEngine get e => engine!;
  final AiEngine _ai = AiEngine();
  late final ValueNotifier<HudState> _hud;
  int _wins = 0;
  Timer? _aiTimer;

  /// The view animates each turn result, then calls [turnAnimated].
  final ValueNotifier<TurnResult?> lastTurn = ValueNotifier(null);
  final ValueNotifier<int> revision = ValueNotifier(0);
  bool animating = false;

  GameEngine _newEngine() {
    final n = launch.playerCount.clamp(2, 4);
    const colors = TokenColor.values;
    return GameEngine(
      rules: GameRules(
        mode: launch.variant == 1 ? GameMode.action : GameMode.classic,
      ),
      players: [
        for (var i = 0; i < n; i++)
          PlayerSpec(
            name: i == 0
                ? 'You'
                : (launch.vsComputer ? 'CPU $i' : 'Player ${i + 1}'),
            color: colors[i],
            type: i > 0 && launch.vsComputer ? PlayerType.ai : PlayerType.human,
            difficulty: AiDifficulty.hard,
          ),
      ],
    );
  }

  bool get humanTurn => !e.state.isOver && !e.state.currentPlayer.spec.isAi;
  bool get canRoll =>
      humanTurn &&
      !animating &&
      !isPaused &&
      e.state.phase == TurnPhase.awaitingRoll;
  bool get canDecide =>
      humanTurn &&
      !animating &&
      !isPaused &&
      e.state.phase == TurnPhase.awaitingDecision;

  @override
  ValueListenable<HudState> get hud => _hud;

  HudState _hudState() {
    final s = e.state;
    final p = s.currentPlayer;
    final name = playerName(p.spec, s.current);
    return HudState(
      title: s.isOver
          ? '${playerName(s.players[s.winner!].spec, s.winner!)} won'
          : p.spec.isAi
          ? '$name is playing'
          : (name == 'You' ? 'Your turn' : "$name's turn"),
      detail:
          'Turn ${s.turn}  ·  ${launch.variant == 1 ? 'Action' : 'Classic'}',
    );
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
    _play(e.roll());
  }

  void decide(bool reroll) {
    if (!canDecide) return;
    _play(e.decide(reroll: reroll));
  }

  void _play(TurnResult r) {
    _haptic(HapticFeedback.selectionClick);
    animating = !r.needsDecision;
    lastTurn.value = r;
    _refresh();
    if (r.needsDecision) _scheduleAi();
  }

  /// Called by the view once the dice and token animation finished.
  void turnAnimated(TurnResult r) {
    animating = false;
    final o = r.outcome;
    if (o != null) {
      if (o.hitSnake) _haptic(HapticFeedback.heavyImpact);
      if (o.events.contains(MoveEvent.ladder)) {
        _haptic(HapticFeedback.mediumImpact);
      }
    }
    for (final i in r.skipped) {
      emit(
        GameNotice('${playerName(e.state.players[i].spec, i)} skips a turn'),
      );
    }
    _refresh();
    if (e.state.isOver) {
      final w = e.state.winner!;
      final humanWon = !e.state.players[w].spec.isAi;
      if (humanWon && launch.vsComputer) {
        _wins++;
        emit(ScoreUpdated(_wins));
      }
      emit(SaveRequested(_save(includeCurrent: false)));
      final name = playerName(e.state.players[w].spec, w);
      emit(
        GameCompleted(
          won: humanWon,
          score: _wins,
          title: name == 'You' ? 'You win!' : '$name wins',
          message: 'Finished in ${e.state.turn} turns',
        ),
      );
      return;
    }
    emit(SaveRequested(_save()));
    _scheduleAi();
  }

  void _scheduleAi() {
    _aiTimer?.cancel();
    if (isPaused || animating || e.state.isOver) return;
    final p = e.state.currentPlayer;
    if (!p.spec.isAi) return;
    _aiTimer = Timer(_ai.thinkTime(p.spec.difficulty), () {
      if (isPaused || animating || e.state.isOver) return;
      if (e.state.phase == TurnPhase.awaitingDecision) {
        final pending = e.state.pendingRoll!;
        _play(
          e.decide(reroll: _ai.shouldReroll(e, pending, p.spec.difficulty)),
        );
      } else {
        _play(e.roll());
      }
    });
  }

  /// Starts AI play if the opening turn belongs to a computer (after load).
  void start() => _scheduleAi();

  @override
  void pause() {
    super.pause();
    _aiTimer?.cancel();
  }

  @override
  void resume() {
    super.resume();
    _scheduleAi();
  }

  @override
  void restart() {
    _aiTimer?.cancel();
    engine = _newEngine();
    animating = false;
    lastTurn.value = null;
    _refresh();
    emit(SaveRequested(_save()));
    _scheduleAi();
  }

  Map<String, dynamic> _save({bool includeCurrent = true}) => {
    'wins': _wins,
    if (includeCurrent && !e.state.isOver)
      'current': {
        'difficulty': launch.difficulty.name,
        'setup': launch.setupKey,
        'state': e.state.toJson(),
      },
  };

  @override
  Map<String, dynamic>? saveState() => _save();

  @override
  Widget buildView(BuildContext context) => _SnlView(session: this);

  @override
  void dispose() {
    _aiTimer?.cancel();
    _hud.dispose();
    lastTurn.dispose();
    revision.dispose();
    super.dispose();
  }
}

// ---------------------------------------------------------------- view

class _SnlView extends StatefulWidget {
  const _SnlView({required this.session});
  final SnakesLaddersSession session;
  @override
  State<_SnlView> createState() => _SnlViewState();
}

class _SnlViewState extends State<_SnlView> with TickerProviderStateMixin {
  late final AnimationController _move = AnimationController(vsync: this);
  bool _diceRolling = false;
  int? _movingPlayer;
  List<int> _waypoints = const [];
  List<double> _stops = const []; // cumulative time fraction per waypoint
  TurnResult? _current;

  SnakesLaddersSession get s => widget.session;

  @override
  void initState() {
    super.initState();
    s.lastTurn.addListener(_onTurn);
    _move.addStatusListener((st) {
      if (st == AnimationStatus.completed) _finish();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => s.start());
  }

  Future<void> _onTurn() async {
    final r = s.lastTurn.value;
    if (r == null || r.needsDecision) {
      setState(() {});
      return;
    }
    _current = r;
    setState(() => _diceRolling = true);
    await Future<void>.delayed(const Duration(milliseconds: 480));
    if (!mounted) return;
    setState(() => _diceRolling = false);
    final o = r.outcome;
    if (o == null || o.segments.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      _finish();
      return;
    }
    // Build the token's path and per-hop timing.
    final pts = <int>[o.start];
    final durs = <double>[];
    for (final seg in o.segments) {
      final hop = switch (seg.kind) {
        SegmentKind.walk => 0.17,
        SegmentKind.boost => 0.1,
        SegmentKind.ladder || SegmentKind.snake => 0.6,
      };
      for (final c in seg.path) {
        pts.add(c);
        durs.add(hop);
      }
    }
    final total = durs.fold<double>(0, (a, b) => a + b);
    var acc = 0.0;
    _stops = [0, for (final d in durs) (acc += d) / total];
    _waypoints = pts;
    _movingPlayer = r.player;
    _move.duration = Duration(milliseconds: (total * 1000).round());
    _move.forward(from: 0);
  }

  void _finish() {
    final r = _current;
    _current = null;
    setState(() => _movingPlayer = null);
    if (r != null) s.turnAnimated(r);
  }

  /// Interpolated position of the moving token, in board cell units.
  Offset _movingCenter(double cell) {
    final t = _move.value;
    var i = 0;
    while (i < _stops.length - 2 && t > _stops[i + 1]) {
      i++;
    }
    final span = (_stops[i + 1] - _stops[i]).clamp(1e-6, 1.0);
    final k = Curves.easeInOut.transform(
      ((t - _stops[i]) / span).clamp(0.0, 1.0),
    );
    final a = BoardGeometry.center(
      _waypoints[i],
      cell,
      padSlot: _movingPlayer!,
    );
    final b = BoardGeometry.center(
      _waypoints[i + 1],
      cell,
      padSlot: _movingPlayer!,
    );
    final hop = math.sin(k * math.pi) * cell * 0.18;
    return Offset.lerp(a, b, k)! - Offset(0, hop);
  }

  @override
  void dispose() {
    s.lastTurn.removeListener(_onTurn);
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth > c.maxHeight;
        const pad = Space.md;
        final panelExtent = wide ? 260.0 : 190.0;
        final boardW = wide
            ? math.min(
                c.maxWidth - panelExtent - pad * 3,
                (c.maxHeight - pad * 2) * 10 / 11,
              )
            : math.min(
                c.maxWidth - pad * 2,
                (c.maxHeight - panelExtent - pad * 2) * 10 / 11,
              );
        final cell = boardW / 10;
        final board = AnimatedBuilder(
          animation: Listenable.merge([_move, s.revision]),
          builder: (context, _) => CustomPaint(
            size: Size(cell * 10, cell * 11),
            painter: _BoardPainter(
              state: s.e.state,
              board: s.e.board,
              cell: cell,
              action: s.e.rules.isAction,
              movingPlayer: _movingPlayer,
              movingAt: _movingPlayer == null ? null : _movingCenter(cell),
            ),
          ),
        );
        final panel = SizedBox(
          width: wide ? panelExtent : null,
          height: wide ? null : panelExtent,
          child: _Panel(view: this),
        );
        return Padding(
          padding: const EdgeInsets.all(pad),
          child: wide
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    board,
                    const SizedBox(width: pad),
                    panel,
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    board,
                    const SizedBox(height: pad),
                    panel,
                  ],
                ),
        );
      },
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.view});
  final _SnlViewState view;

  @override
  Widget build(BuildContext context) {
    final s = view.s;
    return ValueListenableBuilder<int>(
      valueListenable: s.revision,
      builder: (context, _, _) {
        final st = s.e.state;
        final shown = st.pendingRoll ?? st.lastRoll;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Wrap(
              alignment: WrapAlignment.center,
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                for (var i = 0; i < st.players.length; i++)
                  _PlayerChip(
                    name: playerName(st.players[i].spec, i),
                    color: tokenColors[st.players[i].spec.color]!,
                    position: st.players[i].position,
                    active: i == st.current && !st.isOver,
                    extras: s.e.rules.isAction
                        ? '${'★' * st.players[i].rerolls}${'⛨' * st.players[i].shields}'
                        : '',
                  ),
              ],
            ),
            const SizedBox(height: Space.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                DiceFace(value: shown, rolling: view._diceRolling, size: 58),
                const SizedBox(width: Space.lg),
                if (s.canDecide) ...[
                  FilledButton(
                    onPressed: () => s.decide(false),
                    child: const Text('Keep'),
                  ),
                  const SizedBox(width: Space.sm),
                  OutlinedButton(
                    onPressed: () => s.decide(true),
                    child: const Text('Re-roll ★'),
                  ),
                ] else
                  FilledButton.icon(
                    onPressed: s.canRoll ? s.roll : null,
                    icon: const Icon(Icons.casino_rounded),
                    label: const Text('Roll'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(140, 56),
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

class _PlayerChip extends StatelessWidget {
  const _PlayerChip({
    required this.name,
    required this.color,
    required this.position,
    required this.active,
    required this.extras,
  });
  final String name;
  final Color color;
  final int position;
  final bool active;
  final String extras;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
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
          name,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
        const SizedBox(width: Space.sm),
        Text(
          position == 0 ? 'Start' : '$position',
          style: TextStyle(
            color: AppColors.textMuted,
            fontSize: 13,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        if (extras.isNotEmpty) ...[
          const SizedBox(width: Space.xs),
          Text(extras, style: TextStyle(color: AppColors.gold, fontSize: 12)),
        ],
      ],
    ),
  );
}

class _BoardPainter extends CustomPainter {
  _BoardPainter({
    required this.state,
    required this.board,
    required this.cell,
    required this.action,
    required this.movingPlayer,
    required this.movingAt,
  });

  final GameState state;
  final BoardLayout board;
  final double cell;
  final bool action;
  final int? movingPlayer;
  final Offset? movingAt;

  static const _snakeColors = [
    Color(0xFF3FA26F),
    Color(0xFFC9584D),
    Color(0xFF7E63C9),
    Color(0xFFD28A3C),
  ];
  static const _specialGlyph = {
    SquareEffect.luckyStar: '★',
    SquareEffect.extraRoll: '⟳',
    SquareEffect.boost: '»',
    SquareEffect.skip: '⏸',
    SquareEffect.shield: '⛨',
  };

  void _text(
    Canvas canvas,
    String s,
    Offset at,
    double size,
    Color color, {
    FontWeight w = FontWeight.w600,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(color: color, fontSize: size, fontWeight: w),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final boardRect = Rect.fromLTWH(0, 0, cell * 10, cell * 10);
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(boardRect, Radius.circular(cell * 0.3)),
    );
    for (var c = 1; c <= 100; c++) {
      final (row, col) = BoardGeometry.rowCol(c);
      final r = Rect.fromLTWH(col * cell, row * cell, cell, cell);
      final even = (row + col).isEven;
      canvas.drawRect(
        r,
        Paint()
          ..color = c == 100
              ? AppColors.gold.withValues(alpha: 0.35)
              : (even ? AppColors.card : AppColors.surface),
      );
      _text(
        canvas,
        '$c',
        r.topLeft + Offset(cell * 0.24, cell * 0.2),
        cell * 0.2,
        AppColors.textMuted.withValues(alpha: 0.8),
      );
      final fx = action ? board.specials[c] : null;
      if (fx != null) {
        _text(
          canvas,
          _specialGlyph[fx]!,
          r.center + Offset(0, cell * 0.06),
          cell * 0.42,
          AppColors.gold.withValues(alpha: 0.85),
        );
      }
    }
    canvas.restore();

    // Ladders.
    for (final l in board.ladders) {
      final a = BoardGeometry.center(l.bottom, cell);
      final b = BoardGeometry.center(l.top, cell);
      final dir = b - a;
      final len = dir.distance;
      final n = Offset(-dir.dy, dir.dx) / len * (cell * 0.17);
      final rail = Paint()
        ..color = const Color(0xFFC89B4A)
        ..strokeWidth = cell * 0.07
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(a + n, b + n, rail);
      canvas.drawLine(a - n, b - n, rail);
      final rungs = (len / (cell * 0.4)).floor();
      for (var i = 1; i < rungs; i++) {
        final p = Offset.lerp(a, b, i / rungs)!;
        canvas.drawLine(p + n, p - n, rail..strokeWidth = cell * 0.05);
      }
    }

    // Snakes: an S-curve from head to tail with a tapering body.
    for (var i = 0; i < board.snakes.length; i++) {
      final sn = board.snakes[i];
      final head = BoardGeometry.center(sn.head, cell);
      final tail = BoardGeometry.center(sn.tail, cell);
      final d = tail - head;
      final perp = Offset(-d.dy, d.dx) / d.distance * (cell * 0.7);
      final path = Path()
        ..moveTo(head.dx, head.dy)
        ..cubicTo(
          head.dx + d.dx * 0.33 + perp.dx,
          head.dy + d.dy * 0.33 + perp.dy,
          head.dx + d.dx * 0.66 - perp.dx,
          head.dy + d.dy * 0.66 - perp.dy,
          tail.dx,
          tail.dy,
        );
      final color = _snakeColors[i % _snakeColors.length];
      final metrics = path.computeMetrics().first;
      const segs = 24;
      for (var k = 0; k < segs; k++) {
        final p0 = metrics
            .getTangentForOffset(metrics.length * k / segs)!
            .position;
        final p1 = metrics
            .getTangentForOffset(metrics.length * (k + 1) / segs)!
            .position;
        final w = cell * (0.26 - 0.18 * k / segs);
        canvas.drawLine(
          p0,
          p1,
          Paint()
            ..color = color
            ..strokeWidth = w
            ..strokeCap = StrokeCap.round,
        );
      }
      canvas.drawCircle(head, cell * 0.2, Paint()..color = color);
      final eye = Paint()..color = AppColors.light;
      canvas.drawCircle(
        head + Offset(-cell * 0.07, -cell * 0.05),
        cell * 0.045,
        eye,
      );
      canvas.drawCircle(
        head + Offset(cell * 0.07, -cell * 0.05),
        cell * 0.045,
        eye,
      );
    }

    // Start pad.
    final padRect = Rect.fromLTWH(0, cell * 10.1, cell * 4, cell * 0.8);
    canvas.drawRRect(
      RRect.fromRectAndRadius(padRect, Radius.circular(cell * 0.4)),
      Paint()..color = AppColors.surface,
    );

    // Tokens, grouped per square so they don't overlap.
    final byCell = <int, List<int>>{};
    for (var i = 0; i < state.players.length; i++) {
      if (i == movingPlayer) continue;
      byCell.putIfAbsent(state.players[i].position, () => []).add(i);
    }
    for (final entry in byCell.entries) {
      for (var k = 0; k < entry.value.length; k++) {
        final i = entry.value[k];
        final base = BoardGeometry.center(entry.key, cell, padSlot: i);
        final off = entry.key == 0
            ? Offset.zero
            : BoardGeometry.shareOffset(k, entry.value.length, cell);
        _token(
          canvas,
          base + off,
          i,
          highlight: i == state.current && !state.isOver,
        );
      }
    }
    if (movingPlayer != null && movingAt != null) {
      _token(canvas, movingAt!, movingPlayer!, highlight: true);
    }
  }

  void _token(Canvas canvas, Offset c, int i, {bool highlight = false}) {
    final color = tokenColors[state.players[i].spec.color]!;
    final r = cell * 0.26;
    canvas.drawCircle(
      c + Offset(0, r * 0.25),
      r,
      Paint()..color = const Color(0x66000000),
    );
    if (highlight) {
      canvas.drawCircle(
        c,
        r * 1.35,
        Paint()..color = color.withValues(alpha: 0.25),
      );
    }
    canvas.drawCircle(c, r, Paint()..color = color);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.22
        ..color = AppColors.light,
    );
  }

  @override
  bool shouldRepaint(covariant _BoardPainter old) => true;
}
