import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/puzzle/minesweeper/logic/minesweeper_engine.dart';

MinesweeperEngine _e({int seed = 1}) =>
    MinesweeperEngine(rows: 9, cols: 9, mines: 10, seed: seed);

/// Opens every safe cell (cheating with isMine) to finish a game.
void _solve(MinesweeperEngine e) {
  for (var r = 0; r < e.rows; r++) {
    for (var c = 0; c < e.cols; c++) {
      if (!e.isMine(r, c)) e.reveal(r, c);
    }
  }
}

void main() {
  test('first reveal is safe and opens an area, for many seeds', () {
    for (var seed = 0; seed < 50; seed++) {
      final e = _e(seed: seed);
      final opened = e.reveal(4, 4);
      expect(e.status, SweepStatus.playing);
      expect(e.adjacent(4, 4), 0);
      expect(opened.length, greaterThan(1));
      var mines = 0;
      for (var r = 0; r < 9; r++) {
        for (var c = 0; c < 9; c++) {
          if (e.isMine(r, c)) mines++;
        }
      }
      expect(mines, 10);
    }
  });

  test('numbers count the neighbouring mines', () {
    final e = _e()..reveal(0, 0);
    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        final n = e.neighbours(r, c).where((p) => e.isMine(p.$1, p.$2)).length;
        expect(e.adjacent(r, c), n);
      }
    }
  });

  test('flags toggle on hidden cells only and count down', () {
    final e = _e();
    expect(e.toggleFlag(0, 0), isFalse); // nothing to flag before mines
    e.reveal(4, 4);
    final hidden = [
      for (var r = 0; r < 9; r++)
        for (var c = 0; c < 9; c++)
          if (e.state(r, c) == CellState.hidden) (r, c),
    ].first;
    expect(e.toggleFlag(hidden.$1, hidden.$2), isTrue);
    expect(e.minesLeft, 9);
    expect(e.reveal(hidden.$1, hidden.$2), isEmpty); // flagged cells stay shut
    expect(e.toggleFlag(4, 4), isFalse);
  });

  test('opening a mine loses; opening every safe cell wins', () {
    final lose = _e()..reveal(4, 4);
    final mine = [
      for (var r = 0; r < 9; r++)
        for (var c = 0; c < 9; c++)
          if (lose.isMine(r, c)) (r, c),
    ].first;
    lose.reveal(mine.$1, mine.$2);
    expect(lose.status, SweepStatus.lost);
    expect(lose.exploded, lose.index(mine.$1, mine.$2));

    final win = _e(seed: 2)..reveal(4, 4);
    _solve(win);
    expect(win.status, SweepStatus.won);
    expect(win.minesLeft, 0);
  });

  test('chording opens neighbours once the flags match', () {
    for (var seed = 0; seed < 30; seed++) {
      final e = _e(seed: seed)..reveal(4, 4);
      // Find an opened number with a hidden safe neighbour.
      for (var r = 0; r < 9; r++) {
        for (var c = 0; c < 9; c++) {
          if (e.state(r, c) != CellState.revealed || e.adjacent(r, c) == 0) {
            continue;
          }
          final around = e.neighbours(r, c).toList();
          final safeHidden = around.where(
            (p) =>
                !e.isMine(p.$1, p.$2) &&
                e.state(p.$1, p.$2) == CellState.hidden,
          );
          if (safeHidden.isEmpty) continue;
          expect(e.chord(r, c), isEmpty); // no flags yet
          for (final p in around.where((p) => e.isMine(p.$1, p.$2))) {
            if (e.state(p.$1, p.$2) == CellState.hidden) {
              e.toggleFlag(p.$1, p.$2);
            }
          }
          expect(e.chord(r, c), isNotEmpty);
          expect(e.status, isNot(SweepStatus.lost));
          return;
        }
      }
    }
    fail('no chordable position found');
  });

  test('state survives JSON', () {
    final e = _e(seed: 9)..reveal(2, 2);
    final back = MinesweeperEngine.fromJson(e.toJson())!;
    expect(back.status, e.status);
    expect(back.revealedCount, e.revealedCount);
    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        expect(back.isMine(r, c), e.isMine(r, c));
        expect(back.state(r, c), e.state(r, c));
      }
    }
  });
}
