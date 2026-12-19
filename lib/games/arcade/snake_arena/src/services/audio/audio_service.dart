import '../../../../../../core/app_audio.dart';

/// Sound effects the arena can request.
enum Sfx { eat, grow, boost, crash, gameOver, click, achievement, kill, wave }

/// Maps arena events onto the hub's shared sound set.
class AudioService {
  AudioService({this.soundEnabled = false});
  bool soundEnabled;

  void play(Sfx sfx) {
    if (!soundEnabled) return;
    final s = switch (sfx) {
      Sfx.eat || Sfx.click => Sound.tap,
      Sfx.grow => Sound.move,
      Sfx.kill || Sfx.achievement => Sound.good,
      Sfx.crash => Sound.thud,
      Sfx.wave => Sound.notice,
      // Boost is continuous; game over is voiced by the host's lose sound.
      Sfx.boost || Sfx.gameOver => null,
    };
    if (s != null) AppAudio.instance.play(s);
  }
}
