import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import 'logic/hangman_engine.dart';

class HangmanModule extends GameModule {
  const HangmanModule();

  @override
  GameMeta get meta => const GameMeta(
    id: 'hangman',
    name: 'Balloon Words',
    tagline: 'Guess the word before the balloons pop',
    description:
        'A word is hidden behind blanks, and you get a hint of its theme. '
        'Guess one letter at a time. Every wrong letter pops a balloon; '
        'find the word while at least one is still flying.',
    category: GameCategory.word,
    icon: Icons.celebration_outlined,
    accent: Color(0xFFB0703C),
    scoreLabel: 'Best streak',
    instructions: [
      'Tap a letter, or type it on a keyboard.',
      'Right letters fill in the word. Wrong ones pop a balloon.',
      'Hint shows a letter but costs a balloon.',
      'Win in a row to build your streak.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => HangmanSession(launch);
}

class HangmanSession extends GameSession {
  HangmanSession(super.launch, {int? seed}) : _rng = math.Random(seed) {
    final saved = launch.savedState;
    _streak = (saved?['streak'] as int?) ?? 0;
    _recent.addAll(((saved?['recent'] as List?) ?? const []).cast<String>());
    final cur = saved?['current'];
    if (cur is Map && cur['difficulty'] == launch.difficulty.name) {
      final g = Hangman.fromJson((cur['state'] as Map).cast());
      if (g != null && !g.isOver) game = g;
    }
    game ??= _fresh();
    _hud = ValueNotifier(_hudState());
    _actions = [
      GameAction(
        id: 'hint',
        label: 'Hint',
        icon: Icons.lightbulb_outline_rounded,
        onPressed: hint,
      ),
    ];
    _syncHint();
  }

  final math.Random _rng;
  Hangman? game;
  Hangman get g => game!;
  int _streak = 0;
  int get streak => _streak;
  final List<String> _recent = [];
  late final ValueNotifier<HudState> _hud;
  late final List<GameAction> _actions;
  final ValueNotifier<int> revision = ValueNotifier(0);

  int get _lives => switch (launch.difficulty) {
    Difficulty.easy => 8,
    Difficulty.medium => 6,
    Difficulty.hard => 5,
  };

  Hangman _fresh() {
    final (lo, hi) = switch (launch.difficulty) {
      Difficulty.easy => (3, 5),
      Difficulty.medium => (4, 7),
      Difficulty.hard => (6, 20),
    };
    final g = Hangman.random(
      lives: _lives,
      minLen: lo,
      maxLen: hi,
      avoid: _recent,
      rng: _rng,
    );
    _recent.add(g.word);
    if (_recent.length > 30) _recent.removeAt(0);
    return g;
  }

  HudState _hudState() =>
      HudState(title: 'Theme: ${g.theme}', detail: 'Streak $_streak');

  void _haptic(Future<void> Function() f) {
    launch.feel(f);
  }

  void _syncHint() {
    _actions.first.enabled.value = !g.isOver && g.livesLeft > 1;
  }

  void guess(String letter) {
    if (isPaused || g.isOver) return;
    final hit = g.guess(letter);
    if (hit == null) return;
    _haptic(hit ? HapticFeedback.selectionClick : HapticFeedback.mediumImpact);
    _changed();
  }

  void hint() {
    if (isPaused || g.isOver) return;
    if (g.hint(_rng) == null) return;
    _haptic(HapticFeedback.lightImpact);
    _changed();
  }

  void _changed() {
    if (g.isWon) {
      _streak++;
      _haptic(HapticFeedback.heavyImpact);
    } else if (g.isLost) {
      _streak = 0;
    }
    _hud.value = _hudState();
    _syncHint();
    revision.value++;
    emit(SaveRequested(_save()));
    if (g.isWon) {
      emit(ScoreUpdated(_streak));
      emit(
        GameCompleted(
          won: true,
          score: _streak,
          title: g.word,
          message: 'Streak $_streak',
          canContinue: true,
          continueLabel: 'Next word',
        ),
      );
    } else if (g.isLost) {
      emit(
        GameCompleted(
          won: false,
          score: 0,
          title: 'The word was ${g.word}',
          message: 'Streak reset',
        ),
      );
    }
  }

  void _newWord() {
    game = _fresh();
    _hud.value = _hudState();
    _syncHint();
    revision.value++;
    emit(SaveRequested(_save()));
  }

  @override
  void nextRound() => _newWord();

  @override
  void restart() {
    // Giving up a word part-way breaks the streak.
    if (!g.isWon) _streak = 0;
    _newWord();
  }

  Map<String, dynamic> _save() => {
    'streak': _streak,
    'recent': List.of(_recent),
    if (!g.isOver && g.guessed.isNotEmpty)
      'current': {'difficulty': launch.difficulty.name, 'state': g.toJson()},
  };

  @override
  Map<String, dynamic>? saveState() => _save();

  @override
  ValueListenable<HudState> get hud => _hud;

  @override
  List<GameAction> get actions => _actions;

  @override
  Widget buildView(BuildContext context) => _View(session: this);

  @override
  void dispose() {
    _hud.dispose();
    revision.dispose();
    super.dispose();
  }
}

class _View extends StatefulWidget {
  const _View({required this.session});
  final HangmanSession session;

  @override
  State<_View> createState() => _ViewState();
}

class _ViewState extends State<_View> {
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent ev) {
    if (ev is! KeyDownEvent) return KeyEventResult.ignored;
    final c = ev.character?.toUpperCase();
    if (c == null || !RegExp(r'^[A-Z]$').hasMatch(c)) {
      return KeyEventResult.ignored;
    }
    widget.session.guess(c);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: ValueListenableBuilder<int>(
        valueListenable: s.revision,
        builder: (context, _, _) {
          return LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth > c.maxHeight * 1.2;
              final balloons = _Balloons(game: s.g);
              final word = _Word(game: s.g);
              final keys = _Keyboard(game: s.g, onKey: s.guess);
              if (wide) {
                return Row(
                  children: [
                    Expanded(flex: 4, child: balloons),
                    Expanded(
                      flex: 6,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [word, const SizedBox(height: 16), keys],
                        ),
                      ),
                    ),
                  ],
                );
              }
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(
                  children: [
                    Expanded(child: balloons),
                    word,
                    const SizedBox(height: 20),
                    keys,
                    const SizedBox(height: 12),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _Word extends StatelessWidget {
  const _Word({required this.game});
  final Hangman game;

  @override
  Widget build(BuildContext context) {
    final letters = game.word.split('');
    return Semantics(
      label:
          'Word: ${game.masked.split('').map((c) => c == '_' ? 'blank' : c).join(' ')}. '
          '${game.livesLeft} balloon${game.livesLeft == 1 ? '' : 's'} left',
      child: ExcludeSemantics(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final l in letters)
                Container(
                  width: 34,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  padding: const EdgeInsets.only(bottom: 4),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: AppColors.textMuted, width: 3),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    transitionBuilder: (child, a) => ScaleTransition(
                      scale: CurvedAnimation(
                        parent: a,
                        curve: Curves.easeOutBack,
                      ),
                      child: child,
                    ),
                    child: Text(
                      game.guessed.contains(l) || game.isLost ? l : ' ',
                      key: ValueKey(game.guessed.contains(l) || game.isLost),
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: game.guessed.contains(l)
                            ? AppColors.text
                            : AppColors.error,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Keyboard extends StatelessWidget {
  const _Keyboard({required this.game, required this.onKey});
  final Hangman game;
  final ValueChanged<String> onKey;

  static const rows = ['QWERTYUIOP', 'ASDFGHJKL', 'ZXCVBNM'];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = math.min((c.maxWidth - 10 * 6) / 10, 46.0);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final k in row.split(''))
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: _Key(
                          letter: k,
                          width: w,
                          state: !game.guessed.contains(k)
                              ? null
                              : game.word.contains(k),
                          enabled: !game.isOver,
                          onTap: () => onKey(k),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({
    required this.letter,
    required this.width,
    required this.state,
    required this.enabled,
    required this.onTap,
  });
  final String letter;
  final double width;

  /// null: untried; true: in the word; false: a miss.
  final bool? state;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = switch (state) {
      null => AppColors.cardHigh,
      true => AppColors.emerald,
      false => AppColors.surface,
    };
    final fg = switch (state) {
      null => AppColors.text,
      true => const Color(0xFF0E1A14),
      false => AppColors.textMuted.withValues(alpha: 0.5),
    };
    return Semantics(
      button: true,
      enabled: enabled && state == null,
      label:
          '$letter${state == null
              ? ''
              : state!
              ? ', in the word'
              : ', not in the word'}',
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: enabled && state == null ? onTap : null,
          child: SizedBox(
            width: width,
            height: math.max(width * 1.25, 44),
            child: Center(
              child: ExcludeSemantics(
                child: Text(
                  letter,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: fg,
                    decoration: state == false
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A bunch of balloons lifting a small basket. Each miss pops one.
class _Balloons extends StatelessWidget {
  const _Balloons({required this.game});
  final Hangman game;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: game.wrong.toDouble()),
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
        builder: (context, popped, _) => CustomPaint(
          painter: _BalloonPainter(
            total: game.lives,
            popped: popped,
            lost: game.isLost,
            won: game.isWon,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _BalloonPainter extends CustomPainter {
  _BalloonPainter({
    required this.total,
    required this.popped,
    required this.lost,
    required this.won,
  });
  final int total;
  final double popped;
  final bool lost;
  final bool won;

  static const _colours = [
    Color(0xFFE6B85C),
    Color(0xFF43B581),
    Color(0xFFD95D52),
    Color(0xFFF2EBDD),
    Color(0xFFD9825B),
    Color(0xFF6FA8DC),
    Color(0xFF9BC46A),
    Color(0xFFE8A0A0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final unit = math.min(size.width, size.height);
    final r = unit * 0.075;
    // The basket sinks as balloons pop, and floats up on a win.
    final left = total - popped;
    final sink = (1 - left / total) * unit * 0.25;
    final basket = Offset(
      size.width / 2,
      size.height * 0.62 + sink - (won ? unit * 0.06 : 0),
    );
    final rope = Paint()
      ..color = AppColors.textMuted.withValues(alpha: 0.7)
      ..strokeWidth = 1.4;

    for (var i = 0; i < total; i++) {
      // Balloons pop from the outside in: the last one is in the middle.
      final order = _popOrder(i);
      final pop = (popped - order).clamp(0.0, 1.0);
      if (pop >= 1) continue;
      final t = total == 1 ? 0.5 : i / (total - 1);
      // Two staggered rows in a fan, so neighbours never overlap.
      final angle = -math.pi / 2 + (t - 0.5) * math.pi * 0.7;
      final reach = unit * (i.isEven ? 0.44 : 0.29);
      final centre = basket + Offset(math.cos(angle), math.sin(angle)) * reach;
      canvas.drawLine(basket, centre + Offset(0, r), rope);
      final scale = 1 + pop * 0.5;
      final paint = Paint()
        ..color = _colours[i % _colours.length].withValues(alpha: 1 - pop);
      canvas.save();
      canvas.translate(centre.dx, centre.dy);
      canvas.scale(scale);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: r * 1.8, height: r * 2.1),
        paint,
      );
      canvas.drawCircle(
        Offset(-r * 0.3, -r * 0.4),
        r * 0.22,
        Paint()..color = Colors.white.withValues(alpha: 0.35 * (1 - pop)),
      );
      canvas.restore();
    }

    // Basket.
    final bw = unit * 0.16, bh = unit * 0.1;
    final rect = Rect.fromCenter(
      center: basket + Offset(0, bh / 2),
      width: bw,
      height: bh,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(bh * 0.25)),
      Paint()..color = const Color(0xFF8A5A33),
    );
    final weave = Paint()
      ..color = const Color(0xFF5E3C21)
      ..strokeWidth = 1.5;
    for (var k = 1; k < 4; k++) {
      final x = rect.left + rect.width * k / 4;
      canvas.drawLine(Offset(x, rect.top), Offset(x, rect.bottom), weave);
    }
    // Ground line, reached when every balloon is gone.
    final ground = size.height * 0.62 + unit * 0.25 + bh + 4;
    canvas.drawLine(
      Offset(size.width * 0.2, ground),
      Offset(size.width * 0.8, ground),
      Paint()
        ..color = (lost ? AppColors.error : AppColors.cardHigh)
        ..strokeWidth = 2,
    );
  }

  int _popOrder(int i) {
    // Alternate from the ends towards the middle.
    final fromLeft = i, fromRight = total - 1 - i;
    return fromLeft <= fromRight ? fromLeft * 2 : fromRight * 2 + 1;
  }

  @override
  bool shouldRepaint(covariant _BalloonPainter old) =>
      old.popped != popped || old.lost != lost || old.won != won;
}
