import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/brain/memory_match/logic/memory_engine.dart';

int _partner(MemoryEngine e, int i) => [
  for (var j = 0; j < e.faces.length; j++)
    if (j != i && e.faces[j] == e.faces[i]) j,
].single;

void main() {
  test('every face appears exactly twice', () {
    final e = MemoryEngine(pairs: 8, seed: 1);
    expect(e.faces, hasLength(16));
    for (var p = 0; p < 8; p++) {
      expect(e.faces.where((f) => f == p), hasLength(2));
    }
  });

  test('matching pairs stay up; mismatches wait, then hide', () {
    final e = MemoryEngine(pairs: 6, seed: 2);
    expect(e.flip(0), FlipResult.first);
    expect(e.flip(0), FlipResult.ignored);
    final other = List.generate(
      12,
      (i) => i,
    ).firstWhere((i) => i != 0 && e.faces[i] != e.faces[0]);
    expect(e.flip(other), FlipResult.mismatch);
    expect(e.waiting, isTrue);
    expect(e.moves, 1);
    // Flipping a third card hides the mismatched pair first.
    final third = List.generate(
      12,
      (i) => i,
    ).firstWhere((i) => i != 0 && i != other);
    expect(e.flip(third), FlipResult.first);
    expect(e.isFaceUp(0) && third != 0, isFalse);
    e.hideMismatch();
    e.open.clear();
    expect(e.flip(0), FlipResult.first);
    expect(e.flip(_partner(e, 0)), FlipResult.match);
    expect(e.matchedPairs, 1);
    expect(e.flip(0), FlipResult.ignored);
  });

  test('a perfect game scores three stars', () {
    final e = MemoryEngine(pairs: 8, seed: 3);
    for (var i = 0; i < 16; i++) {
      if (e.matched[i]) continue;
      e.flip(i);
      e.flip(_partner(e, i));
    }
    expect(e.isComplete, isTrue);
    expect(e.moves, 8);
    expect(e.stars, 3);
    expect(e.bestStreak, 8);
  });

  test('state survives JSON', () {
    final e = MemoryEngine(pairs: 6, seed: 4);
    e.flip(0);
    e.flip(_partner(e, 0));
    final back = MemoryEngine.fromJson(e.toJson())!;
    expect(back.faces, e.faces);
    expect(back.matched, e.matched);
    expect(back.moves, 1);
  });
}
