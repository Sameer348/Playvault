/// Echo Pads: repeat a growing sequence of lit pads. Pure Dart.
library;

import 'dart:math';

enum EchoResult { correct, roundComplete, wrong, ignored }

class EchoEngine {
  EchoEngine({required this.pads, int? seed}) : _rng = Random(seed);

  final int pads;
  final Random _rng;
  final List<int> sequence = [];

  /// How far into the sequence the player has repeated this round.
  int position = 0;

  /// Rounds fully repeated (the score).
  int completed = 0;
  bool over = false;

  /// Adds one pad to the sequence and starts a new round of input.
  void extend() {
    sequence.add(_rng.nextInt(pads));
    position = 0;
  }

  /// Starts the current round's input again (after a pause replay).
  void restartRound() => position = 0;

  EchoResult press(int pad) {
    if (over || sequence.isEmpty || position >= sequence.length) {
      return EchoResult.ignored;
    }
    if (pad != sequence[position]) {
      over = true;
      return EchoResult.wrong;
    }
    position++;
    if (position == sequence.length) {
      completed++;
      return EchoResult.roundComplete;
    }
    return EchoResult.correct;
  }
}
