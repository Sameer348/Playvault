import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/board/chess/chess_module.dart';
import 'package:offline_games_platform/games/board/chess/logic/chess_engine.dart';

ChessSession _session({
  bool ai = true,
  Difficulty d = Difficulty.medium,
  Map<String, dynamic>? saved,
}) => ChessSession(
  GameLaunch(
    difficulty: d,
    playerCount: 2,
    vsComputer: ai,
    savedState: saved,
    hapticsEnabled: false,
  ),
  seed: 3,
);

int sq(String s) => (8 - int.parse(s[1])) * 8 + s.codeUnitAt(0) - 97;

void main() {
  testWidgets('select a pawn, push it; the computer replies', (tester) async {
    for (final size in const [Size(390, 700), Size(844, 390)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final s = _session(d: Difficulty.hard);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: s.buildView)),
        ),
      );
      await tester.tap(find.bySemanticsLabel('e2, white pawn'));
      await tester.pump();
      expect(find.bySemanticsLabel(RegExp('move here')), findsNWidgets(2));
      await tester.tap(find.bySemanticsLabel('e4, empty, move here'));
      await tester.pump();
      expect(s.p.b[sq('e4')], pawn);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 100));
      expect(s.p.turn, 0);
      expect(tester.takeException(), isNull);
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });

  testWidgets('promotion asks which piece', (tester) async {
    final s = _session(ai: false);
    s.position = Chess.fromFen('4k3/P7/8/8/8/8/8/4K3 w - - 0 1');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: s.buildView)),
      ),
    );
    s.tapSquare(sq('a7'));
    s.tapSquare(sq('a8'));
    await tester.pump();
    expect(s.promotion, hasLength(4));
    await tester.tap(find.bySemanticsLabel('Promote to knight'));
    await tester.pump();
    expect(s.p.b[sq('a8')], knight);
    s.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  test("pass and play: fool's mate ends the game for Black", () async {
    final s = _session(ai: false);
    final events = <GameEvent>[];
    s.events.listen(events.add);
    for (final (a, b) in [
      ('f2', 'f3'),
      ('e7', 'e5'),
      ('g2', 'g4'),
      ('d8', 'h4'),
    ]) {
      s.tapSquare(sq(a));
      s.tapSquare(sq(b));
    }
    await Future<void>.delayed(Duration.zero);
    final done = events.whereType<GameCompleted>().single;
    expect(done.title, 'Black wins!');
    expect(done.message, 'Checkmate.');
    s.dispose();
  });

  test('undo and resume keep the position', () {
    final s = _session(ai: false)
      ..tapSquare(sq('g1'))
      ..tapSquare(sq('f3'));
    final saved = s.saveState();
    expect(_session(ai: false, saved: saved).p.b[sq('f3')], knight);
    s.undo();
    expect(s.p.b[sq('g1')], knight);
    s.dispose();
  });
}
