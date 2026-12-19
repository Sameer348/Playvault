enum GraphicsQuality { low, medium, high }

enum FpsPreference { battery60, max }

class GameSettings {
  GameSettings({
    this.music = true,
    this.sound = true,
    this.vibration = true,
    this.joystickSensitivity = 0.6,
    this.leftHanded = false,
    this.graphics = GraphicsQuality.high,
    this.fps = FpsPreference.max,
    this.reducedMotion = false,
    this.difficulty = 1,
    this.timeChallengeSeconds = 120,
    this.selectedSkin = 'neon_green',
    this.selectedArena = 'neon',
  });

  bool music;
  bool sound;
  bool vibration;

  /// 0..1: higher = smaller dead zone and faster turning response.
  double joystickSensitivity;

  /// Left-handed: joystick on the right, boost on the left.
  bool leftHanded;
  GraphicsQuality graphics;
  FpsPreference fps;
  bool reducedMotion;

  /// Index into [Difficulty.values].
  int difficulty;
  int timeChallengeSeconds;
  String selectedSkin;
  String selectedArena;

  Map<String, Object?> toJson() => {
    'music': music,
    'sound': sound,
    'vibration': vibration,
    'joystickSensitivity': joystickSensitivity,
    'leftHanded': leftHanded,
    'graphics': graphics.index,
    'fps': fps.index,
    'reducedMotion': reducedMotion,
    'difficulty': difficulty,
    'timeChallengeSeconds': timeChallengeSeconds,
    'selectedSkin': selectedSkin,
    'selectedArena': selectedArena,
  };

  factory GameSettings.fromJson(Map<String, Object?> j) {
    final d = GameSettings();
    T pick<T>(String k, T fallback) {
      final v = j[k];
      return v is T ? v : fallback;
    }

    int idx(String k, int len, int fallback) {
      final v = j[k];
      return v is int && v >= 0 && v < len ? v : fallback;
    }

    return GameSettings(
      music: pick('music', d.music),
      sound: pick('sound', d.sound),
      vibration: pick('vibration', d.vibration),
      joystickSensitivity:
          (j['joystickSensitivity'] as num?)?.toDouble().clamp(0.0, 1.0) ??
          d.joystickSensitivity,
      leftHanded: pick('leftHanded', d.leftHanded),
      graphics: GraphicsQuality.values[idx('graphics', 3, d.graphics.index)],
      fps: FpsPreference.values[idx('fps', 2, d.fps.index)],
      reducedMotion: pick('reducedMotion', d.reducedMotion),
      difficulty: idx('difficulty', 4, d.difficulty),
      timeChallengeSeconds: pick(
        'timeChallengeSeconds',
        d.timeChallengeSeconds,
      ),
      selectedSkin: pick('selectedSkin', d.selectedSkin),
      selectedArena: pick('selectedArena', d.selectedArena),
    );
  }
}
