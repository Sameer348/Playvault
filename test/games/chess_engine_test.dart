import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/board/chess/logic/chess_engine.dart';

ChessMove? _find(Chess g, String uci) {
  for (final m in g.legalMoves()) {
    if (m.uci == uci) return m;
  }
  return null;
}

void _play(Chess g, List<String> moves) {
  for (final u in moves) {
    final m = _find(g, u);
    expect(m, isNotNull, reason: u);
    g.play(m!);
  }
}

void main() {
  // Reference move counts (perft) prove the move generator is correct.
  test('perft from the start position', () {
    final g = Chess();
    expect(g.perft(1), 20);
    expect(g.perft(2), 400);
    expect(g.perft(3), 8902);
  });

  test('perft "Kiwipete": castling, en passant, promotion', () {
    final g = Chess.fromFen(
      'r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1',
    );
    expect(g.perft(1), 48);
    expect(g.perft(2), 2039);
  });

  test('perft: en passant and pins (position 3)', () {
    final g = Chess.fromFen('8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1');
    expect(g.perft(1), 14);
    expect(g.perft(2), 191);
    expect(g.perft(3), 2812);
  });

  test('perft: promotions (position 4)', () {
    final g = Chess.fromFen(
      'r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1',
    );
    expect(g.perft(1), 6);
    expect(g.perft(2), 264);
    expect(g.perft(3), 9467);
  });

  test("fool's mate is checkmate", () {
    final g = Chess();
    _play(g, ['f2f3', 'e7e5', 'g2g4', 'd8h4']);
    expect(g.result, ChessResult.checkmate);
    expect(g.winner, 1);
  });

  test('stalemate and insufficient material are draws', () {
    expect(
      Chess.fromFen('7k/5Q2/6K1/8/8/8/8/8 b - - 0 1').result,
      ChessResult.stalemate,
    );
    expect(
      Chess.fromFen('8/8/4k3/8/8/2KN4/8/8 w - - 0 1').result,
      ChessResult.material,
    );
  });

  test('threefold repetition', () {
    final g = Chess();
    _play(g, ['g1f3', 'g8f6', 'f3g1', 'f6g8', 'g1f3', 'g8f6', 'f3g1', 'f6g8']);
    expect(g.result, ChessResult.repetition);
  });

  test('castling moves the rook; en passant removes the pawn', () {
    final g = Chess.fromFen('r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1');
    g.play(_find(g, 'e1g1')!);
    expect(g.b[61], rook);
    expect(g.b[63], 0);
    final e = Chess.fromFen('4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1');
    e.play(_find(e, 'e5d6')!);
    expect(e.b[27], 0); // d5 pawn gone
  });

  test('the computer takes a free queen and finds mate in one', () {
    final g = Chess.fromFen('4k3/8/8/3q4/8/8/8/3QK3 w - - 0 1');
    expect(g.bestMove(depth: 2).uci, 'd1d5');
    final m = Chess.fromFen('6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1');
    expect(m.bestMove(depth: 2).uci, 'a1a8');
  });

  test('a depth-3 search answers in reasonable time', () {
    final g = Chess();
    _play(g, ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1c4', 'g8f6']);
    final sw = Stopwatch()..start();
    g.bestMove(depth: 3, rng: Random(1));
    // ignore: avoid_print
    print('depth 3: ${sw.elapsedMilliseconds} ms');
    expect(sw.elapsedMilliseconds, lessThan(5000));
  });

  test('JSON round trip', () {
    final g = Chess();
    _play(g, ['e2e4', 'c7c5']);
    final back = Chess.fromJson(g.toJson())!;
    expect(back.b, g.b);
    expect(back.ep, g.ep);
    expect(back.lastMove!.uci, 'c7c5');
    expect(back.keys, g.keys);
  });
}
