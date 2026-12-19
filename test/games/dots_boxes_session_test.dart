import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/board/dots_boxes/dots_boxes_module.dart';

DotsBoxesSession _session({
  bool ai = true,
  int variant = 0,
  Map<String, dynamic>? saved,
}) => DotsBoxesSession(
  GameLaunch(
    difficulty: Difficulty.hard,
    variant: variant,
    playerCount: 2,
    vsComputer: ai,
    savedState: saved,
    hapticsEnabled: false,
  ),
  seed: 2,
);

void main() {
  testWidgets('tapping a line draws it; the computer answers', (tester) async {
    for (final size in const [Size(390, 700), Size(844, 390)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final s = _session();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: s.buildView)),
        ),
      );
      await tester.tap(
        find.bySemanticsLabel('Horizontal line, row 1, column 1'),
      );
      await tester.pump();
      expect(s.p.lines[0], 0);
      await tester.pump(const Duration(milliseconds: 500));
      expect(s.p.free.length, s.p.lines.length - 2);
      expect(s.p.turn, 0);
      expect(tester.takeException(), isNull);
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });

  test('pass and play: closing a box keeps the turn; game ends', () async {
    final s = _session(ai: false, variant: 1);
    final events = <GameEvent>[];
    s.events.listen(events.add);
    final sides = s.p.sides(0);
    s
      ..tapLine(sides[0])
      ..tapLine(sides[1])
      ..tapLine(sides[2]);
    s.tapLine(sides[3]);
    expect(s.p.boxes[0], 1);
    expect(s.p.turn, 1);
    while (!s.p.isOver) {
      s.tapLine(s.p.free.first);
    }
    await Future<void>.delayed(Duration.zero);
    expect(events.whereType<GameCompleted>(), hasLength(1));
    s.dispose();
  });

  test('a saved game resumes', () {
    final s = _session(ai: false)..tapLine(5);
    final again = _session(ai: false, saved: s.saveState());
    expect(again.p.lines[5], 0);
    s.dispose();
    again.dispose();
  });

  testWidgets('the computer keeps playing after closing a box', (tester) async {
    final s = _session(variant: 1);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: s.buildView)),
      ),
    );
    // Give box 0 three sides (two by the human, one already drawn) so the
    // computer can close it and must then move again.
    final sides = s.p.sides(0);
    s.p.lines[sides[0]] = 0;
    s.p.lines[sides[1]] = 0;
    s.tapLine(sides[2]);
    for (var i = 0; i < 10 && s.p.turn == 1; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(s.p.boxes[0], 1);
    expect(s.p.turn, 0);
    s.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('outer lines take taps on their outer half too', (tester) async {
    tester.view.physicalSize = const Size(440, 900);
    tester.view.devicePixelRatio = 1;
    final s = _session(ai: false);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: s.buildView)),
      ),
    );
    final top = find.bySemanticsLabel('Horizontal line, row 1, column 2');
    final r = tester.getRect(top);
    // Just above the drawn line (the strip's top quarter).
    await tester.tapAt(Offset(r.center.dx, r.top + r.height * 0.15));
    await tester.pump();
    expect(s.p.lines[1], 0);
    final left = find.bySemanticsLabel('Vertical line, row 2, column 1');
    final lr = tester.getRect(left);
    await tester.tapAt(Offset(lr.left + lr.width * 0.15, lr.center.dy));
    await tester.pump();
    expect(s.p.lines[s.p.vLine(1, 0)], 1);
    s.dispose();
    await tester.pumpWidget(const SizedBox());
    tester.view.reset();
  });
}
