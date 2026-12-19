/// Minesweeper rules. Pure Dart, unit-testable.
///
/// Mines are placed on the first reveal so the first tap is always safe and
/// always opens an area (none of its neighbours is a mine either).
library;

import 'dart:math';

enum CellState { hidden, revealed, flagged }

enum SweepStatus { ready, playing, won, lost }

class MinesweeperEngine {
  MinesweeperEngine({
    required this.rows,
    required this.cols,
    required this.mines,
    int? seed,
  }) : assert(mines < rows * cols - 9),
       _rng = Random(seed),
       _mine = List.filled(rows * cols, false),
       _state = List.filled(rows * cols, CellState.hidden),
       _count = List.filled(rows * cols, 0);

  final int rows;
  final int cols;
  final int mines;
  final Random _rng;
  final List<bool> _mine;
  final List<CellState> _state;
  final List<int> _count;
  SweepStatus status = SweepStatus.ready;

  /// The mine that ended the game, if any.
  int? exploded;
  int _revealed = 0;

  int index(int r, int c) => r * cols + c;
  bool inside(int r, int c) => r >= 0 && c >= 0 && r < rows && c < cols;

  bool isMine(int r, int c) => _mine[index(r, c)];
  CellState state(int r, int c) => _state[index(r, c)];
  int adjacent(int r, int c) => _count[index(r, c)];

  bool get isOver => status == SweepStatus.won || status == SweepStatus.lost;
  int get flags => _state.where((s) => s == CellState.flagged).length;
  int get minesLeft => mines - flags;
  int get revealedCount => _revealed;

  Iterable<(int, int)> neighbours(int r, int c) sync* {
    for (var dr = -1; dr <= 1; dr++) {
      for (var dc = -1; dc <= 1; dc++) {
        if ((dr != 0 || dc != 0) && inside(r + dr, c + dc)) {
          yield (r + dr, c + dc);
        }
      }
    }
  }

  void _layMines(int sr, int sc) {
    final banned = {
      index(sr, sc),
      for (final (r, c) in neighbours(sr, sc)) index(r, c),
    };
    final pool = [
      for (var i = 0; i < rows * cols; i++)
        if (!banned.contains(i)) i,
    ]..shuffle(_rng);
    for (final i in pool.take(mines)) {
      _mine[i] = true;
    }
    _countAll();
    status = SweepStatus.playing;
  }

  void _countAll() {
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        _count[index(r, c)] = neighbours(
          r,
          c,
        ).where((p) => isMine(p.$1, p.$2)).length;
      }
    }
  }

  /// Opens a cell. Opening a zero floods its area. Returns the cells that
  /// were opened (empty if nothing happened).
  List<(int, int)> reveal(int r, int c) {
    if (isOver || !inside(r, c) || state(r, c) != CellState.hidden) {
      return const [];
    }
    if (status == SweepStatus.ready) _layMines(r, c);
    if (isMine(r, c)) {
      _state[index(r, c)] = CellState.revealed;
      exploded = index(r, c);
      status = SweepStatus.lost;
      return [(r, c)];
    }
    final opened = <(int, int)>[];
    final stack = [(r, c)];
    while (stack.isNotEmpty) {
      final (cr, cc) = stack.removeLast();
      final i = index(cr, cc);
      if (_state[i] != CellState.hidden || _mine[i]) continue;
      _state[i] = CellState.revealed;
      _revealed++;
      opened.add((cr, cc));
      if (_count[i] == 0) stack.addAll(neighbours(cr, cc));
    }
    if (_revealed == rows * cols - mines) {
      status = SweepStatus.won;
      // Flag the rest so the finished board reads clearly.
      for (var i = 0; i < _state.length; i++) {
        if (_mine[i]) _state[i] = CellState.flagged;
      }
    }
    return opened;
  }

  /// Toggles a flag on a hidden cell.
  bool toggleFlag(int r, int c) {
    if (isOver || status == SweepStatus.ready || !inside(r, c)) return false;
    final i = index(r, c);
    switch (_state[i]) {
      case CellState.hidden:
        _state[i] = CellState.flagged;
      case CellState.flagged:
        _state[i] = CellState.hidden;
      case CellState.revealed:
        return false;
    }
    return true;
  }

  /// On an opened number whose flags are all placed, opens the remaining
  /// neighbours ("chording"). Wrong flags can set off a mine.
  List<(int, int)> chord(int r, int c) {
    if (isOver || state(r, c) != CellState.revealed) return const [];
    final around = neighbours(r, c).toList();
    final flagged = around
        .where((p) => state(p.$1, p.$2) == CellState.flagged)
        .length;
    if (flagged != adjacent(r, c) || flagged == 0) return const [];
    final opened = <(int, int)>[];
    for (final (nr, nc) in around) {
      opened.addAll(reveal(nr, nc));
      if (isOver) break;
    }
    return opened;
  }

  Map<String, Object?> toJson() => {
    'v': 1,
    'rows': rows,
    'cols': cols,
    'mines': mines,
    'status': status.name,
    'mine': [
      for (var i = 0; i < _mine.length; i++)
        if (_mine[i]) i,
    ],
    'state': [for (final s in _state) s.index],
  };

  static MinesweeperEngine? fromJson(Map<String, Object?> j, {int? seed}) {
    try {
      if (j['v'] != 1) return null;
      final e = MinesweeperEngine(
        rows: j['rows']! as int,
        cols: j['cols']! as int,
        mines: j['mines']! as int,
        seed: seed,
      );
      final mineIdx = (j['mine']! as List).cast<int>();
      final states = (j['state']! as List).cast<int>();
      if (states.length != e.rows * e.cols) return null;
      e.status = SweepStatus.values.byName(j['status']! as String);
      if (e.status != SweepStatus.ready && mineIdx.length != e.mines) {
        return null;
      }
      for (final i in mineIdx) {
        e._mine[i] = true;
      }
      for (var i = 0; i < states.length; i++) {
        e._state[i] = CellState.values[states[i]];
        if (e._state[i] == CellState.revealed && !e._mine[i]) e._revealed++;
      }
      e._countAll();
      return e;
    } catch (_) {
      return null;
    }
  }
}
