import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_audio.dart';

/// Engine-agnostic contract between the app shell and every game.
///
/// A game can be drawn with Flame, CustomPainter, plain widgets, or (later)
/// a native engine view — the shell only ever talks to [GameModule] and
/// [GameSession], so the engine behind a game is an implementation detail.

enum GameCategory {
  board('Board', Icons.grid_on_rounded),
  sorting('Color & Sort', Icons.science_outlined),
  arrow('Arrow & Logic', Icons.north_east_rounded),
  cards('Cards', Icons.style_outlined),
  puzzle('Number & Puzzle', Icons.extension_outlined),
  arcade('Arcade', Icons.sports_esports_outlined),
  brain('Brain & Memory', Icons.psychology_outlined),
  word('Word', Icons.abc_rounded);

  const GameCategory(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum GameOrientation {
  portrait('Portrait'),
  landscape('Landscape'),
  both('Portrait & landscape');

  const GameOrientation(this.label);
  final String label;
}

enum Difficulty {
  easy('Easy'),
  medium('Medium'),
  hard('Hard');

  const Difficulty(this.label);
  final String label;
}

@immutable
class GameMeta {
  const GameMeta({
    required this.id,
    required this.name,
    required this.tagline,
    required this.description,
    required this.category,
    required this.instructions,
    required this.icon,
    required this.accent,
    this.orientation = GameOrientation.both,
    this.difficulties = Difficulty.values,
    this.minPlayers = 1,
    this.maxPlayers = 1,
    this.showTimer = false,
    this.scoreLabel = 'Score',
    this.higherScoreIsBetter = true,
    this.variants = const [],
    this.variantLabel = 'Mode',
  });

  final String id;
  final String name;
  final String tagline;
  final String description;
  final GameCategory category;
  final List<String> instructions;
  final IconData icon;
  final Color accent;
  final GameOrientation orientation;
  final List<Difficulty> difficulties;
  final int minPlayers;
  final int maxPlayers;
  final bool showTimer;
  final String scoreLabel;
  final bool higherScoreIsBetter;

  /// Optional rule variants (e.g. Classic / Action, Draw 1 / Draw 3).
  final List<String> variants;
  final String variantLabel;

  bool get supportsMultiplayer => maxPlayers > 1;
}

/// Everything the shell hands a game when launching it.
@immutable
class GameLaunch {
  const GameLaunch({
    required this.difficulty,
    this.savedState,
    this.hapticsEnabled = true,
    this.soundEnabled = false,
    this.variant = 0,
    this.playerCount = 1,
    this.vsComputer = true,
  });
  final Difficulty difficulty;
  final Map<String, dynamic>? savedState;
  final bool hapticsEnabled;

  /// Off by default so tests stay silent; the host turns it on from settings.
  final bool soundEnabled;

  /// Touch feedback for a game event: the haptic, plus the matching sound.
  void feel(Future<void> Function() haptic) {
    if (hapticsEnabled) haptic();
    if (soundEnabled) AppAudio.instance.playForHaptic(haptic);
  }

  /// Index into [GameMeta.variants].
  final int variant;

  /// Seats at the table for multiplayer games (player 1 is always human).
  final int playerCount;

  /// True: other seats are computer opponents. False: pass-and-play.
  final bool vsComputer;

  /// Identifies a table setup, so a saved game is only resumed with the
  /// same configuration it was started with.
  String get setupKey => '$variant:$playerCount:${vsComputer ? 'ai' : 'local'}';
}

/// Structured bridge messages. [type] matches the bridge vocabulary
/// (launch_game, pause_game, score_updated, game_completed, save_game ...).
sealed class GameEvent {
  const GameEvent();
  String get type;
  Map<String, dynamic> toMap();
}

class ScoreUpdated extends GameEvent {
  const ScoreUpdated(this.score);
  final int score;
  @override
  String get type => 'score_updated';
  @override
  Map<String, dynamic> toMap() => {'type': type, 'score': score};
}

class GameCompleted extends GameEvent {
  const GameCompleted({
    required this.won,
    required this.score,
    this.title,
    this.message,
    this.canContinue = false,
    this.continueLabel = 'Next level',
  });
  final bool won;
  final int score;
  final String? title;
  final String? message;

  /// True when the game has a "next level" the shell can offer.
  final bool canContinue;

  /// Text on the continue button ("Next level", "Keep playing" ...).
  final String continueLabel;
  @override
  String get type => 'game_completed';
  @override
  Map<String, dynamic> toMap() => {
    'type': type,
    'won': won,
    'score': score,
    'canContinue': canContinue,
  };
}

class SaveRequested extends GameEvent {
  const SaveRequested(this.state);
  final Map<String, dynamic>? state; // null = clear saved state
  @override
  String get type => 'save_game';
  @override
  Map<String, dynamic> toMap() => {'type': type, 'state': state};
}

/// A short message for the player (shown by the shell as a toast).
class GameNotice extends GameEvent {
  const GameNotice(this.text);
  final String text;
  @override
  String get type => 'notice';
  @override
  Map<String, dynamic> toMap() => {'type': type, 'text': text};
}

/// What the shell's HUD shows; games push updates through [GameSession.hud].
@immutable
class HudState {
  const HudState({required this.title, this.score, this.detail});
  final String title;
  final int? score;
  final String? detail;
}

/// A game-specific button the shell renders in its control bar
/// (undo, hint, roll dice ...).
class GameAction {
  GameAction({
    required this.id,
    required this.label,
    required this.icon,
    required this.onPressed,
    bool enabled = true,
    int? badge,
  }) : enabled = ValueNotifier(enabled),
       badge = ValueNotifier(badge);
  final String id;
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final ValueNotifier<bool> enabled;

  /// Small count on the button (e.g. power-ups left); null hides it.
  final ValueNotifier<int?> badge;

  /// Drawn highlighted while true (e.g. a tool waiting for a target).
  final ValueNotifier<bool> active = ValueNotifier(false);

  void dispose() {
    enabled.dispose();
    badge.dispose();
    active.dispose();
  }
}

/// One running game. Created by [GameModule.createSession] and disposed by
/// the shell when the player leaves, so no game keeps resources alive.
abstract class GameSession {
  GameSession(this.launch);

  final GameLaunch launch;
  final _events = StreamController<GameEvent>.broadcast();
  bool _paused = false;

  Stream<GameEvent> get events => _events.stream;
  bool get isPaused => _paused;

  ValueListenable<HudState> get hud;
  List<GameAction> get actions => const [];

  /// The game's view. Must keep its state when rebuilt (e.g. on rotation).
  Widget buildView(BuildContext context);

  @mustCallSuper
  void pause() => _paused = true;
  @mustCallSuper
  void resume() => _paused = false;

  void restart();

  /// Seconds the HUD clock shows, for games that keep their own time
  /// (it survives a saved game and includes hint penalties). Null lets the
  /// host count time on its own.
  int? get elapsedSeconds => null;

  /// Called after a won [GameCompleted] with canContinue = true.
  void nextRound() => restart();

  /// Snapshot for save_game. Null = nothing worth saving.
  Map<String, dynamic>? saveState();

  @protected
  void emit(GameEvent e) {
    if (!_events.isClosed) _events.add(e);
  }

  @mustCallSuper
  void dispose() {
    _events.close();
    for (final a in actions) {
      a.dispose();
    }
  }
}

abstract class GameModule {
  const GameModule();
  GameMeta get meta;
  GameSession createSession(GameLaunch launch);
}
