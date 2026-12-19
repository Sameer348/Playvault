/// Things that happen in the world that audio, haptics and the HUD react to.
enum GameEventType {
  eat,
  growth,
  boostStart,
  kill,
  playerDeath,
  playerRespawn,
  snakeDeath,
  waveStart,
  timeWarning,
  rankUp,
  gameOver,
}

class GameEvent {
  const GameEvent(this.type, [this.value = 0]);
  final GameEventType type;
  final int value;
}
