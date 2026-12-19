import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import 'src/features/gameplay/board_controller.dart';
import 'src/game/engine/game_session.dart' as prism;
import 'src/game/engine/rules.dart';
import 'src/game/levels/level_repository.dart';
import 'src/game/models/level.dart' as prism;

/// Prism Pour, ported from the standalone prism_pour app: liquid sorting
/// with mystery layers, tinted bottles and move-limited challenge levels.
/// 1000 hand-checked levels ship as a bundled JSON file.
class PrismPourModule extends GameModule {
  const PrismPourModule();

  @override
  GameMeta get meta => const GameMeta(
    id: 'prism_pour',
    name: 'Prism Pour',
    tagline: 'Liquid sorting with mystery layers',
    description:
        'Pour coloured liquid between glass bottles until each holds one '
        'colour. Later levels hide lower layers until they are uncovered, '
        'add tinted bottles that accept only their own colour, and set '
        'move limits. 1000 levels, every one checked to be solvable.',
    category: GameCategory.sorting,
    icon: Icons.local_drink_rounded,
    accent: Color(0xFF3F8C8A),
    scoreLabel: 'Best level',
    instructions: [
      'Tap a bottle, then tap another to pour into it.',
      'Liquid only lands on the same colour or in an empty bottle.',
      'Grey "?" layers are hidden until the layer above leaves.',
      'Tinted bottles only accept their own colour.',
      'Extra Bottle and Assist can each be used once per level.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => PrismPourSession(launch);
}

/// Bundled levels, parsed once per app run.
Future<LevelRepository>? _levels;
Future<LevelRepository> loadPrismLevels() => _levels ??= rootBundle
    .loadString('assets/games/prism_pour/levels.json')
    .then(LevelRepository.fromJsonString);

/// Stars: 3 at or under par, 2 within 40 % over par, otherwise 1.
int prismStars(int moves, int par) {
  if (par <= 0 || moves <= par) return 3;
  if (moves <= (par * 1.4).floor()) return 2;
  return 1;
}

class PrismPourSession extends GameSession {
  PrismPourSession(super.launch, {Future<LevelRepository>? levels}) {
    final next = launch.savedState?['next'];
    if (next is Map) {
      for (final e in next.entries) {
        if (e.key is String && e.value is int) {
          _next[e.key as String] = e.value as int;
        }
      }
    }
    _hud = ValueNotifier(const HudState(title: 'Loading…'));
    _actions = [
      GameAction(
        id: 'undo',
        label: 'Undo',
        icon: Icons.undo_rounded,
        onPressed: undo,
        enabled: false,
      ),
      GameAction(
        id: 'hint',
        label: 'Hint',
        icon: Icons.lightbulb_outline_rounded,
        onPressed: hint,
        enabled: false,
      ),
      GameAction(
        id: 'bottle',
        label: 'Bottle',
        icon: Icons.add_box_outlined,
        onPressed: extraBottle,
        enabled: false,
      ),
      GameAction(
        id: 'assist',
        label: 'Assist',
        icon: Icons.visibility_rounded,
        onPressed: assist,
        enabled: false,
      ),
    ];
    (levels ?? loadPrismLevels()).then(_ready);
  }

  final Map<String, int> _next = {};
  late final ValueNotifier<HudState> _hud;
  late final List<GameAction> _actions;
  LevelRepository? repo;

  /// The level's rules state; null until the levels have loaded.
  final ValueNotifier<prism.GameSession?> play = ValueNotifier(null);

  /// Set by the board view, which owns the animation ticker.
  BoardController? board;
  bool _ended = false;
  bool _disposed = false;

  prism.LevelConfig get level => play.value!.level;

  int _startFor(LevelRepository r) {
    final tiers = r.tierStarts;
    return switch (launch.difficulty) {
      Difficulty.easy => tiers[prism.Difficulty.beginner] ?? 1,
      Difficulty.medium => tiers[prism.Difficulty.medium] ?? 1,
      Difficulty.hard => tiers[prism.Difficulty.expert] ?? 1,
    };
  }

  void _ready(LevelRepository r) {
    if (_disposed) return;
    repo = r;
    final id = _next[launch.difficulty.name] ?? _startFor(r);
    final lvl = r.level(id);
    prism.GameSession? s;
    final cur = launch.savedState?['current'];
    if (cur is Map &&
        cur['difficulty'] == launch.difficulty.name &&
        cur['level'] == lvl.id &&
        cur['session'] is Map) {
      s = prism.GameSession.fromJson(
        lvl,
        (cur['session'] as Map).cast<String, Object?>(),
      );
    }
    _ended = false;
    play.value = s ?? prism.GameSession(lvl);
    refresh();
  }

  /// Re-reads the play state into the HUD and buttons.
  void refresh() {
    final s = play.value;
    if (s == null || _disposed) return;
    final left = s.movesLeft;
    final modes = s.level.modes
        .where((m) => m != prism.LevelMode.classic)
        .map((m) => m.name)
        .join(' · ');
    _hud.value = HudState(
      title: 'Level ${s.level.id}',
      detail: [
        left == null ? '${s.moves} moves' : '$left moves left',
        if (modes.isNotEmpty) modes,
      ].join('  ·  '),
    );
    final playing = s.status == prism.SessionStatus.playing;
    _actions[0].enabled.value = playing && s.canUndo;
    _actions[1].enabled.value = playing;
    _actions[2].enabled.value = playing && s.canAddExtraBottle;
    _actions[3].enabled.value = playing && s.canAssist;
  }

  void _haptic(Future<void> Function() f) {
    launch.feel(f);
  }

  /// Wires the board view's controller events to the shell.
  void attach(BoardController c) {
    board = c;
    final e = c.events;
    e.onSelect = () => _haptic(HapticFeedback.selectionClick);
    e.onPour = (_) => _haptic(HapticFeedback.lightImpact);
    e.onBottleComplete = () => _haptic(HapticFeedback.mediumImpact);
    e.onInvalid = (reason) {
      _haptic(HapticFeedback.heavyImpact);
      final msg = switch (reason) {
        PourCheck.colorMismatch => 'Colours must match',
        PourCheck.destinationFull => 'That bottle is full',
        PourCheck.tintMismatch => 'Tinted bottles only take their colour',
        PourCheck.sourceLocked => 'This bottle is complete',
        _ => null,
      };
      if (msg != null) emit(GameNotice(msg));
    };
    e.onStateChanged = () {
      refresh();
      if (play.value?.status == prism.SessionStatus.playing) {
        emit(SaveRequested(_save()));
      }
    };
    e.onWin = _win;
    e.onOutOfMoves = _outOfMoves;
  }

  void _win() {
    if (_ended) return;
    _ended = true;
    final s = play.value!;
    final id = s.level.id;
    _next[launch.difficulty.name] = id + 1;
    _haptic(HapticFeedback.heavyImpact);
    emit(ScoreUpdated(id));
    emit(SaveRequested(_save()));
    final stars = prismStars(s.moves, s.level.par);
    emit(
      GameCompleted(
        won: true,
        score: id,
        title: 'Level $id cleared',
        message:
            '${'★' * stars}${'☆' * (3 - stars)}  ·  ${s.moves} moves '
            '(par ${s.level.par})',
        canContinue: true,
      ),
    );
  }

  void _outOfMoves() {
    if (_ended) return;
    _ended = true;
    emit(
      GameCompleted(
        won: false,
        score: 0,
        title: 'Out of moves',
        message: 'Try again: Assist adds 5 moves once per level.',
      ),
    );
  }

  bool get _canAct => !isPaused && board != null && play.value != null;

  void undo() {
    if (_canAct && board!.undo()) _haptic(HapticFeedback.selectionClick);
  }

  Future<void> hint() async {
    if (!_canAct) return;
    final r = await board!.hint();
    if (r == HintResult.noSolution) {
      emit(const GameNotice('No solution from here. Try Undo.'));
    }
  }

  void extraBottle() {
    if (_canAct && board!.addExtraBottle()) {
      _haptic(HapticFeedback.mediumImpact);
    }
  }

  void assist() {
    if (!_canAct) return;
    final r = board!.assist();
    if (r == prism.AssistResult.revealedHidden) {
      emit(const GameNotice('Hidden layers revealed'));
    } else if (r == prism.AssistResult.addedMoves) {
      emit(const GameNotice('+5 moves'));
    }
  }

  void _load(int id) {
    final r = repo;
    if (r == null) return;
    _ended = false;
    play.value = prism.GameSession(r.level(id));
    refresh();
    emit(SaveRequested(_save()));
  }

  @override
  void restart() {
    if (play.value == null) return;
    _ended = false;
    // A fresh session undoes Extra Bottle / Assist too.
    _load(level.id);
  }

  @override
  void nextRound() =>
      _load(_next[launch.difficulty.name] ?? (play.value?.level.id ?? 0) + 1);

  Map<String, dynamic> _save() {
    final s = play.value;
    final playing = s != null && s.status == prism.SessionStatus.playing;
    return {
      'next': {
        ..._next,
        if (s != null && playing) launch.difficulty.name: s.level.id,
      },
      if (playing && s.moves > 0)
        'current': {
          'difficulty': launch.difficulty.name,
          'level': s.level.id,
          'session': s.toJson(),
        },
    };
  }

  @override
  Map<String, dynamic>? saveState() =>
      play.value == null ? launch.savedState : _save();

  @override
  ValueListenable<HudState> get hud => _hud;

  @override
  List<GameAction> get actions => _actions;

  @override
  Widget buildView(BuildContext context) => _PrismView(session: this);

  @override
  void dispose() {
    _disposed = true;
    _hud.dispose();
    play.dispose();
    super.dispose();
  }
}

class _PrismView extends StatelessWidget {
  const _PrismView({required this.session});
  final PrismPourSession session;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<prism.GameSession?>(
        valueListenable: session.play,
        builder: (context, play, _) => play == null
            ? Center(child: CircularProgressIndicator(color: AppColors.emerald))
            // A new level gets a new controller (and fresh animations).
            : _Board(key: ObjectKey(play), session: session, play: play),
      );
}

class _Board extends StatefulWidget {
  const _Board({super.key, required this.session, required this.play});
  final PrismPourSession session;
  final prism.GameSession play;

  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> with TickerProviderStateMixin {
  late final BoardController _c = BoardController(
    session: widget.play,
    vsync: this,
    reducedMotion: MediaQuery.of(context).disableAnimations,
  );
  late final CustomPainter _painter = _c.painter();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.session.attach(_c);
  }

  @override
  void dispose() {
    if (widget.session.board == _c) widget.session.board = null;
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      _c.setSize(Size(c.maxWidth, c.maxHeight));
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          if (!widget.session.isPaused) _c.tapAt(d.localPosition);
        },
        child: Semantics(
          label: 'Board with ${widget.play.board.length} bottles',
          child: RepaintBoundary(
            child: CustomPaint(painter: _painter, size: Size.infinite),
          ),
        ),
      );
    },
  );
}
