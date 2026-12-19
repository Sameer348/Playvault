import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../core/app_audio.dart';
import '../../core/game_module.dart';
import '../../core/local_store.dart';

/// Runs one [GameSession]: HUD, controls, pause / victory overlays,
/// orientation and app-lifecycle handling. The session (and its engine) is
/// created here and disposed when the player leaves.
class GameHostScreen extends StatefulWidget {
  const GameHostScreen({
    super.key,
    required this.module,
    required this.difficulty,
    this.variant = 0,
    this.playerCount = 1,
    this.vsComputer = true,
  });
  final GameModule module;
  final Difficulty difficulty;
  final int variant;
  final int playerCount;
  final bool vsComputer;
  @override
  State<GameHostScreen> createState() => _GameHostScreenState();
}

enum _Overlay { none, paused, completed }

class _GameHostScreenState extends State<GameHostScreen>
    with WidgetsBindingObserver {
  late final LocalStore _store;
  late final GameSession _session;
  late final StreamSubscription<GameEvent> _sub;
  // Keeps the engine view alive when rotation swaps the layout around it.
  final _viewKey = GlobalKey(debugLabel: 'game_view');

  _Overlay _overlay = _Overlay.none;
  GameCompleted? _result;
  bool _newBest = false;
  bool _started = false;

  final Stopwatch _clock = Stopwatch();
  Timer? _ticker;

  GameMeta get meta => widget.module.meta;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _store = AppScope.storeOf(context);
    _session = widget.module.createSession(
      GameLaunch(
        difficulty: widget.difficulty,
        savedState: _store.gameState(meta.id),
        hapticsEnabled: _store.hapticsOn,
        soundEnabled: true,
        variant: widget.variant,
        playerCount: widget.playerCount,
        vsComputer: widget.vsComputer,
      ),
    );
    _sub = _session.events.listen(_onEvent);
    _store.markPlayed(meta.id);
    WidgetsBinding.instance.addObserver(this);
    _applyOrientation(meta.orientation);
    if (meta.showTimer) {
      _clock.start();
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted && _clock.isRunning) setState(() {});
      });
    }
  }

  static void _applyOrientation(GameOrientation o) {
    SystemChrome.setPreferredOrientations(switch (o) {
      GameOrientation.portrait => [DeviceOrientation.portraitUp],
      GameOrientation.landscape => [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ],
      GameOrientation.both => [],
    });
  }

  Future<void> _onEvent(GameEvent e) async {
    switch (e) {
      case ScoreUpdated(:final score):
        final best = await _store.submitScore(
          meta.id,
          score,
          higherIsBetter: meta.higherScoreIsBetter,
        );
        if (best) _newBest = true;
      case SaveRequested(:final state):
        await _store.saveGameState(meta.id, state);
      case GameCompleted(:final won):
        _clock.stop();
        AppAudio.instance.play(won ? Sound.win : Sound.lose);
        if (!mounted) return;
        setState(() {
          _result = e;
          _overlay = _Overlay.completed;
        });
      case GameNotice(:final text):
        if (!mounted) return;
        AppAudio.instance.play(Sound.notice);
        // Shown just under the HUD, so it never covers the game's own
        // buttons along the bottom or side.
        final mq = MediaQuery.of(context);
        final bottom = math.max(
          16.0,
          mq.size.height - mq.padding.top - 150 - mq.viewInsets.bottom,
        );
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(text, textAlign: TextAlign.center),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
              margin: EdgeInsets.fromLTRB(24, 0, 24, bottom),
            ),
          );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      final snapshot = _session.saveState();
      if (snapshot != null) _store.saveGameState(meta.id, snapshot);
      if (_overlay == _Overlay.none) _pause();
    }
  }

  void _pause() {
    _session.pause();
    _clock.stop();
    setState(() => _overlay = _Overlay.paused);
  }

  void _resume() {
    _session.resume();
    if (meta.showTimer) _clock.start();
    setState(() => _overlay = _Overlay.none);
  }

  void _restart() {
    _session.resume();
    _session.restart();
    _clock
      ..reset()
      ..start();
    if (!meta.showTimer) _clock.stop();
    setState(() {
      _overlay = _Overlay.none;
      _newBest = false;
    });
  }

  void _next() {
    _session.nextRound();
    _clock
      ..reset()
      ..start();
    if (!meta.showTimer) _clock.stop();
    setState(() {
      _overlay = _Overlay.none;
      _newBest = false;
    });
  }

  void _exit() => Navigator.of(context).pop();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    final snapshot = _session.saveState();
    if (snapshot != null) _store.saveGameState(meta.id, snapshot);
    _sub.cancel();
    _session.dispose();
    SystemChrome.setPreferredOrientations([]);
    super.dispose();
  }

  String get _time {
    final s = _session.elapsedSeconds ?? _clock.elapsed.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final wide =
        MediaQuery.sizeOf(context).width > MediaQuery.sizeOf(context).height;
    final view = KeyedSubtree(
      key: _viewKey,
      child: _session.buildView(context),
    );
    final hud = _Hud(
      session: _session,
      timer: meta.showTimer ? _time : null,
      onPause: _pause,
    );
    final actions = _ActionBar(actions: _session.actions, vertical: wide);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _overlay == _Overlay.none ? _pause() : _exit();
      },
      child: Scaffold(
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.3),
              radius: 1.2,
              colors: [AppColors.surface, AppColors.background],
            ),
          ),
          child: SafeArea(
            child: Stack(
              children: [
                // While a dialog is up, screen readers see only the dialog.
                ExcludeSemantics(
                  excluding: _overlay != _Overlay.none,
                  child: wide
                      ? Row(
                          children: [
                            Expanded(
                              child: Column(
                                children: [
                                  hud,
                                  Expanded(child: view),
                                ],
                              ),
                            ),
                            if (_session.actions.isNotEmpty) actions,
                          ],
                        )
                      : Column(
                          children: [
                            hud,
                            Expanded(child: view),
                            if (_session.actions.isNotEmpty) actions,
                          ],
                        ),
                ),
                if (_overlay == _Overlay.paused)
                  _Dialog(
                    title: 'Paused',
                    subtitle: meta.name,
                    children: [
                      FilledButton.icon(
                        onPressed: _resume,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Resume'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _restart,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Restart'),
                      ),
                      _SoundToggle(store: _store),
                      OutlinedButton.icon(
                        onPressed: _exit,
                        icon: const Icon(Icons.logout_rounded),
                        label: const Text('Exit game'),
                      ),
                    ],
                  ),
                if (_overlay == _Overlay.completed && _result != null)
                  _Dialog(
                    icon: _result!.won
                        ? Icons.emoji_events_rounded
                        : Icons.sentiment_dissatisfied_rounded,
                    iconColor: _result!.won ? AppColors.gold : AppColors.error,
                    title:
                        _result!.title ??
                        (_result!.won ? 'You win!' : 'Game over'),
                    subtitle: [
                      if (_result!.message != null) _result!.message!,
                      if (_newBest) 'New best!',
                    ].join('\n'),
                    children: [
                      if (_result!.won && _result!.canContinue)
                        FilledButton.icon(
                          onPressed: _next,
                          icon: const Icon(Icons.skip_next_rounded),
                          label: Text(_result!.continueLabel),
                        )
                      else
                        FilledButton.icon(
                          onPressed: _restart,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Play again'),
                        ),
                      OutlinedButton.icon(
                        onPressed: _exit,
                        icon: const Icon(Icons.logout_rounded),
                        label: const Text('Exit game'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Hud extends StatelessWidget {
  const _Hud({
    required this.session,
    required this.timer,
    required this.onPause,
  });
  final GameSession session;
  final String? timer;
  final VoidCallback onPause;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.sm,
        Space.xs,
        Space.lg,
        Space.xs,
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Pause',
            onPressed: onPause,
            iconSize: 26,
            style: IconButton.styleFrom(
              backgroundColor: AppColors.card,
              minimumSize: const Size(kMinTouch, kMinTouch),
            ),
            icon: const Icon(Icons.pause_rounded),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: ValueListenableBuilder<HudState>(
              valueListenable: session.hud,
              builder: (context, h, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(h.title, style: t.titleLarge),
                  if (h.detail != null) Text(h.detail!, style: t.bodyMedium),
                ],
              ),
            ),
          ),
          ValueListenableBuilder<HudState>(
            valueListenable: session.hud,
            builder: (context, h, _) => h.score == null
                ? const SizedBox.shrink()
                : _Badge(Icons.star_rounded, '${h.score}'),
          ),
          if (timer != null) ...[
            const SizedBox(width: Space.sm),
            _Badge(Icons.timer_outlined, timer!),
          ],
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: Space.md,
      vertical: Space.sm,
    ),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(Radii.pill),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: AppColors.gold),
        const SizedBox(width: Space.xs),
        Text(
          text,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({required this.actions, required this.vertical});
  final List<GameAction> actions;
  final bool vertical;

  Widget _button(GameAction a) {
    final enabled = a.enabled.value;
    final count = a.badge.value;
    final active = a.active.value;
    return Padding(
      padding: const EdgeInsets.all(Space.xs),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton.filledTonal(
            tooltip: a.label,
            onPressed: enabled ? a.onPressed : null,
            iconSize: 26,
            style: IconButton.styleFrom(
              backgroundColor: active
                  ? AppColors.emerald.withValues(alpha: 0.35)
                  : AppColors.card,
              foregroundColor: AppColors.text,
              side: active
                  ? BorderSide(color: AppColors.emerald, width: 2)
                  : null,
              disabledBackgroundColor: AppColors.card.withValues(alpha: 0.4),
              minimumSize: const Size(56, 56),
            ),
            icon: Badge(
              isLabelVisible: count != null && count > 0,
              backgroundColor: AppColors.gold,
              textColor: AppColors.onGold,
              label: Text('${count ?? 0}'),
              child: Icon(a.icon),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            a.label,
            style: TextStyle(
              fontSize: 12,
              color: enabled
                  ? AppColors.textMuted
                  : AppColors.textMuted.withValues(alpha: 0.4),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final buttons = [
      for (final a in actions)
        ListenableBuilder(
          listenable: Listenable.merge([a.enabled, a.badge, a.active]),
          builder: (context, _) => _button(a),
        ),
    ];
    return Padding(
      padding: const EdgeInsets.all(Space.sm),
      child: vertical
          ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: buttons,
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final b in buttons)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.md),
                    child: b,
                  ),
              ],
            ),
    );
  }
}

class _SoundToggle extends StatelessWidget {
  const _SoundToggle({required this.store});
  final LocalStore store;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => OutlinedButton.icon(
      onPressed: () => store.setSound(!store.soundOn),
      icon: Icon(
        store.soundOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
      ),
      label: Text(store.soundOn ? 'Sound on' : 'Sound off'),
    ),
  );
}

class _Dialog extends StatelessWidget {
  const _Dialog({
    required this.title,
    required this.children,
    this.subtitle,
    this.icon,
    this.iconColor,
  });
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? iconColor;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Positioned.fill(
      child: ColoredBox(
        color: AppColors.background.withValues(alpha: 0.72),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Space.xl),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.92, end: 1),
              duration: Motion.normal,
              curve: Motion.curve,
              builder: (context, s, child) => Opacity(
                opacity: ((s - 0.92) / 0.08).clamp(0, 1),
                child: Transform.scale(scale: s, child: child),
              ),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 360),
                padding: const EdgeInsets.all(Space.xl),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(Radii.lg),
                  border: Border.all(color: AppColors.outline),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x66000000),
                      blurRadius: 32,
                      offset: Offset(0, 12),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (icon != null) Icon(icon, size: 56, color: iconColor),
                    if (icon != null) const SizedBox(height: Space.md),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: t.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: Space.sm),
                      Text(
                        subtitle!,
                        textAlign: TextAlign.center,
                        style: t.bodyLarge?.copyWith(
                          color: AppColors.textMuted,
                          height: 1.5,
                        ),
                      ),
                    ],
                    const SizedBox(height: Space.xl),
                    for (final c in children)
                      Padding(
                        padding: const EdgeInsets.only(bottom: Space.md),
                        child: c,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
