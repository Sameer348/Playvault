import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import 'logic/echo_engine.dart';

class EchoPadsModule extends GameModule {
  const EchoPadsModule();

  /// Pads, and how long each pad stays lit at the start (ms).
  static (int, int) setupFor(Difficulty d) => switch (d) {
    Difficulty.easy => (4, 650),
    Difficulty.medium => (4, 480),
    Difficulty.hard => (6, 420),
  };

  @override
  GameMeta get meta => const GameMeta(
    id: 'echo_pads',
    name: 'Echo Pads',
    tagline: 'Watch, remember, repeat',
    description:
        'The pads light up in a sequence. Repeat it by tapping them in the '
        'same order. Every round adds one more step and the playback gets '
        'a little faster. One wrong tap ends the run.',
    category: GameCategory.brain,
    icon: Icons.grid_view_rounded,
    accent: Color(0xFF4F8A9E),
    scoreLabel: 'Longest sequence',
    instructions: [
      'Watch the pads light up.',
      'When it says "Your turn", tap them in the same order.',
      'Each round adds one step.',
      'Hard mode uses six pads.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => EchoPadsSession(launch);
}

const _padColours = [
  Color(0xFF43B581),
  Color(0xFFE6B85C),
  Color(0xFFD95D52),
  Color(0xFF5B9BD5),
  Color(0xFFB48EDB),
  Color(0xFFEB9F5C),
];

enum EchoPhase { ready, watch, repeat, over }

class EchoPadsSession extends GameSession {
  EchoPadsSession(super.launch, {int? seed}) {
    final (pads, lit) = EchoPadsModule.setupFor(launch.difficulty);
    _baseLit = lit;
    engine = EchoEngine(pads: pads, seed: seed);
    _hud = ValueNotifier(_hudState());
    _schedule(const Duration(milliseconds: 700), _nextRound);
  }

  late EchoEngine engine;
  late final int _baseLit;
  late final ValueNotifier<HudState> _hud;

  /// Pad currently lit (by playback or by the player's tap).
  final ValueNotifier<int?> lit = ValueNotifier(null);
  final ValueNotifier<EchoPhase> phase = ValueNotifier(EchoPhase.ready);
  final List<Timer> _timers = [];
  bool _disposed = false;

  HudState _hudState() => HudState(
    title: switch (phase.value) {
      EchoPhase.ready => 'Get ready…',
      EchoPhase.watch => 'Watch',
      EchoPhase.repeat => 'Your turn',
      EchoPhase.over => 'Run over',
    },
    score: engine.completed,
    detail: 'Round ${math.max(engine.sequence.length, 1)}',
  );

  void _setPhase(EchoPhase p) {
    phase.value = p;
    _hud.value = _hudState();
  }

  void _schedule(Duration d, VoidCallback f) {
    _timers.add(
      Timer(d, () {
        if (!_disposed) f();
      }),
    );
  }

  void _cancelTimers() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }

  void _haptic(Future<void> Function() f) {
    launch.feel(f);
  }

  /// Lit time per pad: shortens a little each round, down to 220 ms.
  int get litMs => math.max(220, _baseLit - (engine.sequence.length - 1) * 18);

  void _nextRound() {
    engine.extend();
    _playback();
  }

  void _playback() {
    _cancelTimers();
    engine.restartRound();
    _setPhase(EchoPhase.watch);
    final on = litMs, gap = (litMs * 0.45).round();
    var t = 350;
    for (final pad in engine.sequence) {
      _schedule(Duration(milliseconds: t), () {
        lit.value = pad;
        _haptic(HapticFeedback.selectionClick);
      });
      _schedule(Duration(milliseconds: t + on), () => lit.value = null);
      t += on + gap;
    }
    _schedule(Duration(milliseconds: t), () => _setPhase(EchoPhase.repeat));
  }

  /// Total playback time for the current sequence (for tests).
  Duration get playbackTime {
    final on = litMs, gap = (litMs * 0.45).round();
    return Duration(milliseconds: 350 + engine.sequence.length * (on + gap));
  }

  void tapPad(int pad) {
    if (isPaused || phase.value != EchoPhase.repeat) return;
    final r = engine.press(pad);
    if (r == EchoResult.ignored) return;
    lit.value = pad;
    _schedule(const Duration(milliseconds: 160), () {
      if (lit.value == pad) lit.value = null;
    });
    switch (r) {
      case EchoResult.correct:
        _haptic(HapticFeedback.selectionClick);
      case EchoResult.roundComplete:
        _haptic(HapticFeedback.mediumImpact);
        _hud.value = _hudState();
        emit(ScoreUpdated(engine.completed));
        _setPhase(EchoPhase.ready);
        _schedule(const Duration(milliseconds: 650), _nextRound);
      case EchoResult.wrong:
        _haptic(HapticFeedback.heavyImpact);
        _setPhase(EchoPhase.over);
        final n = engine.completed;
        emit(
          GameCompleted(
            won: n > 0,
            score: n,
            title: n == 0 ? 'Not quite!' : 'Sequence of $n',
            message: n == 0
                ? 'Watch closely and try again.'
                : 'You repeated $n step${n == 1 ? '' : 's'} in a row.',
            continueLabel: 'Play again',
          ),
        );
      case EchoResult.ignored:
        break;
    }
  }

  @override
  void pause() {
    super.pause();
    _cancelTimers();
    lit.value = null;
  }

  @override
  void resume() {
    super.resume();
    // Show the sequence again: the player may have lost track.
    if (phase.value == EchoPhase.over) return;
    if (engine.sequence.isEmpty) {
      _schedule(const Duration(milliseconds: 500), _nextRound);
    } else {
      _playback();
    }
  }

  @override
  void restart() {
    _cancelTimers();
    lit.value = null;
    final (pads, _) = EchoPadsModule.setupFor(launch.difficulty);
    engine = EchoEngine(pads: pads);
    _setPhase(EchoPhase.ready);
    _schedule(const Duration(milliseconds: 700), _nextRound);
  }

  @override
  Map<String, dynamic>? saveState() => null;

  @override
  ValueListenable<HudState> get hud => _hud;

  @override
  List<GameAction> get actions => const [];

  @override
  Widget buildView(BuildContext context) => _Pads(session: this);

  @override
  void dispose() {
    _disposed = true;
    _cancelTimers();
    _hud.dispose();
    lit.dispose();
    phase.dispose();
    super.dispose();
  }
}

class _Pads extends StatelessWidget {
  const _Pads({required this.session});
  final EchoPadsSession session;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final n = session.engine.pads;
        final wide = c.maxWidth > c.maxHeight;
        final cols = n == 4 ? 2 : (wide ? 3 : 2);
        final rows = (n / cols).ceil();
        const gap = 14.0;
        final size = math.min(
          (c.maxWidth - 32 - gap * (cols - 1)) / cols,
          (c.maxHeight - 72 - gap * (rows - 1)) / rows,
        );
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ValueListenableBuilder<EchoPhase>(
              valueListenable: session.phase,
              builder: (context, p, _) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Text(
                  switch (p) {
                    EchoPhase.ready => 'Get ready…',
                    EchoPhase.watch => 'Watch the pads',
                    EchoPhase.repeat => 'Your turn',
                    EchoPhase.over => 'Run over',
                  },
                  key: ValueKey(p),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: p == EchoPhase.repeat
                        ? AppColors.emerald
                        : AppColors.textMuted,
                  ),
                ),
              ),
            ),
            const SizedBox(height: Space.lg),
            ValueListenableBuilder<int?>(
              valueListenable: session.lit,
              builder: (context, lit, _) => SizedBox(
                width: cols * size + (cols - 1) * gap,
                child: Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (var i = 0; i < n; i++)
                      SizedBox.square(
                        dimension: size,
                        child: _Pad(
                          index: i,
                          colour: _padColours[i],
                          lit: lit == i,
                          onTap: () => session.tapPad(i),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Pad extends StatelessWidget {
  const _Pad({
    required this.index,
    required this.colour,
    required this.lit,
    required this.onTap,
  });
  final int index;
  final Color colour;
  final bool lit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Pad ${index + 1}${lit ? ', lit' : ''}',
      child: GestureDetector(
        onTapDown: (_) => onTap(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          decoration: BoxDecoration(
            color: lit
                ? Color.lerp(colour, Colors.white, 0.35)
                : colour.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(Radii.lg),
            border: Border.all(
              color: lit ? AppColors.light : colour.withValues(alpha: 0.6),
              width: lit ? 4 : 2,
            ),
            boxShadow: lit
                ? [
                    BoxShadow(
                      color: colour.withValues(alpha: 0.7),
                      blurRadius: 26,
                    ),
                  ]
                : const [],
          ),
        ),
      ),
    );
  }
}
