import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/game_module.dart';
import 'logic/water_sort_logic.dart';
import 'water_sort_game.dart';

class WaterSortModule extends GameModule {
  const WaterSortModule();

  @override
  GameMeta get meta => const GameMeta(
    id: 'water_sort',
    name: 'Water Sort',
    tagline: 'Pour until every glass holds one colour',
    description:
        'Tap a glass, then tap another to pour. Liquid only lands on the '
        'same colour or in an empty glass. Fill every glass with a single '
        'colour to clear the level. Levels never run out and get harder '
        'as you go.',
    category: GameCategory.sorting,
    icon: Icons.science_rounded,
    accent: Color(0xFF3E8EDE),
    scoreLabel: 'Best level',
    instructions: [
      'Tap a glass to pick it up, tap another to pour.',
      'You can pour onto the same colour or into an empty glass.',
      'A glass holds four layers.',
      'Stuck? Use Undo, or Hint to see a move that still wins.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => WaterSortSession(launch);
}

class WaterSortSession extends GameSession {
  WaterSortSession(super.launch) {
    final saved = launch.savedState;
    if (saved != null) {
      final lv = saved['levels'];
      if (lv is Map) {
        for (final e in lv.entries) {
          if (e.value is int) _levels[e.key as String] = e.value as int;
        }
      }
      final cur = saved['current'];
      if (cur is Map<String, dynamic>) {
        final restored = WaterSortLogic.fromJson(cur);
        if (restored != null && restored.difficulty == launch.difficulty) {
          _logic = restored;
        }
      }
    }
    _logic ??= WaterSortLogic.generate(
      _levelFor(launch.difficulty),
      launch.difficulty,
    );
    _hud = ValueNotifier(_hudState());
    _game = WaterSortGame(
      logic: _logic!,
      onSelect: () => _haptic(HapticFeedback.selectionClick),
      onPoured: _onPoured,
      onSolved: _onSolved,
    );
    _actions = [
      GameAction(
        id: 'undo',
        label: 'Undo',
        icon: Icons.undo_rounded,
        onPressed: _undo,
        enabled: _logic!.history.isNotEmpty,
      ),
      GameAction(
        id: 'hint',
        label: 'Hint',
        icon: Icons.lightbulb_outline_rounded,
        onPressed: _hint,
      ),
    ];
  }

  final Map<String, int> _levels = {};
  WaterSortLogic? _logic;
  late final ValueNotifier<HudState> _hud;
  late final WaterSortGame _game;
  late final List<GameAction> _actions;

  WaterSortLogic get logic => _logic!;
  @visibleForTesting
  WaterSortGame get game => _game;
  int _levelFor(Difficulty d) => _levels[d.name] ?? 1;

  @override
  ValueListenable<HudState> get hud => _hud;

  @override
  List<GameAction> get actions => _actions;

  @override
  Widget buildView(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapDown: (d) => _game.handleTap(d.localPosition),
    child: GameWidget(game: _game),
  );

  HudState _hudState() =>
      HudState(title: 'Level ${logic.level}', detail: '${logic.moves} moves');

  void _refresh() {
    _hud.value = _hudState();
    _actions[0].enabled.value = logic.history.isNotEmpty;
  }

  void _haptic(Future<void> Function() f) {
    launch.feel(f);
  }

  void _onPoured(PourMove move, bool tubeCompleted) {
    _haptic(
      tubeCompleted ? HapticFeedback.mediumImpact : HapticFeedback.lightImpact,
    );
    _refresh();
    emit(SaveRequested(saveState()));
  }

  void _onSolved() {
    final cleared = logic.level;
    _levels[logic.difficulty.name] = cleared + 1;
    _haptic(HapticFeedback.heavyImpact);
    emit(ScoreUpdated(cleared));
    emit(SaveRequested(saveState(advanceTo: cleared + 1)));
    emit(
      GameCompleted(
        won: true,
        score: cleared,
        title: 'Level $cleared cleared',
        message:
            '${'★' * logic.stars}${'☆' * (3 - logic.stars)}  ·  ${logic.moves} moves',
        canContinue: true,
      ),
    );
  }

  void _undo() {
    if (_game.isAnimating || isPaused) return;
    if (logic.undo() != null) {
      _game.clearSelection();
      _haptic(HapticFeedback.selectionClick);
      _refresh();
      emit(SaveRequested(saveState()));
    }
  }

  void _hint() {
    if (_game.isAnimating || isPaused) return;
    final m = logic.hint();
    if (m == null) {
      emit(const GameNotice('No winning move from here. Try Undo or Restart.'));
      return;
    }
    logic.hintsUsed++;
    _game.showHint(m);
  }

  void _load(WaterSortLogic l) {
    _logic = l;
    _game.loadLogic(l);
    _refresh();
    emit(SaveRequested(saveState()));
  }

  @override
  void pause() {
    super.pause();
    _game.pauseEngine();
  }

  @override
  void resume() {
    super.resume();
    _game.resumeEngine();
  }

  @override
  void restart() =>
      _load(WaterSortLogic.generate(logic.level, logic.difficulty));

  @override
  void nextRound() => _load(
    WaterSortLogic.generate(_levelFor(logic.difficulty), logic.difficulty),
  );

  @override
  Map<String, dynamic> saveState({int? advanceTo}) => {
    'levels': _levels,
    // Once solved, resume should start the next level, not replay.
    if (advanceTo == null) 'current': logic.toJson(),
  };

  @override
  void dispose() {
    _hud.dispose();
    super.dispose();
  }
}
