import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Every sound the hub can play. All are bundled in assets/audio and were
/// synthesised by tool/generate_audio.dart.
enum Sound { tap, move, good, thud, notice, win, lose }

/// Plays bundled sound effects and the background music loop. Silent until
/// [init] runs (so widget tests never touch the audio plugin). Never loads
/// anything from the network.
class AppAudio {
  AppAudio._();
  static final AppAudio instance = AppAudio._();

  static const _voices = 3;
  final Map<Sound, List<AudioPlayer>> _fx = {};
  final Map<Sound, int> _next = {};
  AudioPlayer? _music;
  bool _ready = false;

  /// Mirrors the Sound effects setting; checked on every play, so toggling
  /// it mid-game takes effect at once.
  bool soundOn = true;
  bool _musicWanted = false;
  bool _foreground = true;

  Future<void> init() async {
    if (_ready) return;
    try {
      // iOS "ambient": obeys the silent switch and mixes with the user's
      // own music. Android: game audio that never takes audio focus, so a
      // podcast or playlist keeps playing.
      await AudioPlayer.global.setAudioContext(
        AudioContext(
          iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
          android: const AudioContextAndroid(
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.game,
            audioFocus: AndroidAudioFocus.none,
          ),
        ),
      );
      for (final s in Sound.values) {
        final players = <AudioPlayer>[];
        for (var i = 0; i < _voices; i++) {
          final p = AudioPlayer();
          await p.setPlayerMode(PlayerMode.lowLatency);
          await p.setReleaseMode(ReleaseMode.stop);
          await p.setSource(AssetSource('audio/${s.name}.wav'));
          players.add(p);
        }
        _fx[s] = players;
      }
      _ready = true;
      if (kDebugMode) debugPrint('Audio ready: ${_fx.length} sounds');
      if (_musicWanted) await _startMusic();
    } catch (e) {
      // Audio is a nicety: a device without it must still run every game.
      debugPrint('Audio unavailable: $e');
    }
  }

  void play(Sound s) {
    final players = _fx[s];
    if (!_ready || !soundOn || players == null) return;
    final i = _next[s] ?? 0;
    _next[s] = (i + 1) % players.length;
    final p = players[i];
    unawaited(p.stop().then((_) => p.resume()).catchError((_) {}));
  }

  /// Sound that matches a haptic, so games that already give haptic
  /// feedback get audio for free.
  void playForHaptic(Future<void> Function() haptic) {
    if (haptic == HapticFeedback.selectionClick) {
      play(Sound.tap);
    } else if (haptic == HapticFeedback.lightImpact) {
      play(Sound.move);
    } else if (haptic == HapticFeedback.mediumImpact) {
      play(Sound.good);
    } else if (haptic == HapticFeedback.heavyImpact) {
      play(Sound.thud);
    }
  }

  /// Turns the background music on or off.
  Future<void> setMusic(bool on) async {
    _musicWanted = on;
    if (!_ready) return;
    if (on && _foreground) {
      await _startMusic();
    } else {
      await _music?.pause();
    }
  }

  /// Pauses music while the app is in the background.
  Future<void> setForeground(bool fg) async {
    _foreground = fg;
    await setMusic(_musicWanted);
  }

  Future<void> _startMusic() async {
    try {
      var m = _music;
      if (m == null) {
        m = _music = AudioPlayer();
        await m.setReleaseMode(ReleaseMode.loop);
        await m.setVolume(0.35);
        await m.setSource(AssetSource('audio/music.m4a'));
      }
      await m.resume();
      if (kDebugMode) debugPrint('Music state: ${m.state}');
    } catch (e) {
      debugPrint('Music unavailable: $e');
    }
  }
}
