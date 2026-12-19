import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/arcade/snake_arena/src/game/ai/ai_brain.dart';
import 'package:offline_games_platform/games/arcade/snake_arena/src/game/ai/ai_personality.dart';
import 'package:offline_games_platform/games/arcade/snake_arena/src/models/game_mode.dart';

import 'helpers.dart';

AiBrain brain(AiPersonality p, [double tier = 3]) => AiBrain(
  personality: p,
  skill: SkillProfile.forTier(tier),
  rng: math.Random(1),
);

void main() {
  test('AI near the wall turns back toward the centre', () {
    final w = makeWorld(0, foodTarget: 0);
    final s = w.spawnAi(x: w.arenaRadius - 120, y: 0, angle: 0, mass: 20)
      ..brain = brain(AiPersonality.passive);
    s.brain!.decide(s, w);
    expect(s.brain!.intent, AiIntent.evade);
    // Target heading points roughly back toward the centre (angle ≈ π).
    expect(math.cos(s.targetAngle), lessThan(0));
  });

  test('food hunter goes for nearby food', () {
    final w = makeWorld(0, foodTarget: 0);
    final s = w.spawnAi(x: 600, y: 600, angle: 0, mass: 20)
      ..brain = brain(AiPersonality.foodHunter);
    w.food.spawn(700, 600, 4, 0xFFFFFFFF, 0);
    w.update(0); // rebuild grids
    s.brain!.decide(s, w);
    expect(s.brain!.intent, AiIntent.food);
    expect(s.targetAngle.abs(), lessThan(0.5));
  });

  test('defensive AI flees a much bigger snake heading at it', () {
    final w = makeWorld(0, foodTarget: 0);
    final me = w.spawnAi(x: 800, y: 0, angle: 0, mass: 20)
      ..brain = brain(AiPersonality.defensive);
    w.spawnAi(x: 600, y: 0, angle: 0, mass: 400).brain =
        null; // behind, facing us
    w.update(0);
    me.brain!.decide(me, w);
    expect(me.brain!.intent, AiIntent.flee);
  });

  test('AI steers away from a body directly ahead', () {
    final w = makeWorld(0, foodTarget: 0);
    // A long rival lying across x = 200.
    w.spawnAi(x: 200, y: 450, angle: math.pi / 2, mass: 250).brain = null;
    final me = w.spawnAi(x: 0, y: 0, angle: 0, mass: 20)
      ..brain = brain(AiPersonality.passive);
    w.update(0);
    me.brain!.decide(me, w);
    // It must not keep heading straight (angle 0) into the body.
    expect(me.targetAngle.abs(), greaterThan(0.3));
  });

  test(
    'aggressive AI hunts a smaller nearby player after the grace period',
    () {
      final w = makeWorld(0, foodTarget: 0);
      w.player.age = 30;
      w.player.shield = 0;
      final me = w.spawnAi(x: 250, y: 0, angle: math.pi, mass: 300)
        ..brain = brain(AiPersonality.aggressive);
      w.update(0);
      var hunted = false;
      for (var i = 0; i < 80 && !hunted; i++) {
        me.brain!.decide(me, w);
        hunted =
            me.brain!.intent == AiIntent.hunt ||
            me.brain!.intent == AiIntent.encircle;
      }
      expect(hunted, isTrue);
    },
  );

  test('every personality has distinct traits and skill rises with tier', () {
    final traits = AiPersonality.values.map(PersonalityTraits.of).toList();
    expect(
      traits
          .map((t) => '${t.aggression}/${t.caution}/${t.greed}')
          .toSet()
          .length,
      AiPersonality.values.length,
    );
    final easy = SkillProfile.forTier(0), expert = SkillProfile.forTier(3);
    expect(expert.reactionTime, lessThan(easy.reactionTime));
    expect(expert.lookahead, greaterThan(easy.lookahead));
    expect(expert.awareness, greaterThan(easy.awareness));
  });

  test('balance: expert AIs crash far less often than easy AIs', () {
    int crashes(Difficulty d) {
      var n = 0;
      for (var seed = 1; seed <= 2; seed++) {
        final w = makeWorld(14, d: d, seed: seed);
        run(w, 90, shieldPlayer: true);
        n += w.bodyDeaths + w.headOnDeaths + w.wallDeaths;
      }
      return n;
    }

    expect(crashes(Difficulty.expert), lessThan(crashes(Difficulty.easy)));
  });
}
