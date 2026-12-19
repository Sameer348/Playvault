import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../core/game_module.dart';
import '../../shared/game_card.dart';
import '../game_host/game_host_screen.dart';

void openGameDetails(BuildContext context, GameModule module) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => GameDetailsScreen(module: module)));
}

class GameDetailsScreen extends StatefulWidget {
  const GameDetailsScreen({super.key, required this.module});
  final GameModule module;
  @override
  State<GameDetailsScreen> createState() => _GameDetailsScreenState();
}

class _GameDetailsScreenState extends State<GameDetailsScreen> {
  late Difficulty _difficulty = widget.module.meta.difficulties.first;
  late int _players = widget.module.meta.minPlayers.clamp(2, 4);
  bool _vsComputer = true;
  int _variant = 0;
  bool _difficultyFromSave = false;

  GameLaunch get _setup => GameLaunch(
    difficulty: _difficulty,
    variant: _variant,
    playerCount: widget.module.meta.supportsMultiplayer ? _players : 1,
    vsComputer: _vsComputer,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_difficultyFromSave) return;
    _difficultyFromSave = true;
    // Default to the difficulty of the saved game so "Continue" is offered.
    final saved = AppScope.storeOf(context).gameState(widget.module.meta.id);
    final cur = saved?['current'] as Map?;
    final setup = cur?['setup'];
    if (setup is String) {
      // "variant:players:ai|local", written by multiplayer games.
      final parts = setup.split(':');
      if (parts.length == 3) {
        _variant = int.tryParse(parts[0]) ?? 0;
        _players = int.tryParse(parts[1]) ?? _players;
        _vsComputer = parts[2] == 'ai';
      }
    }
    final d = cur?['difficulty'];
    if (d is String) {
      final match = Difficulty.values.where((x) => x.name == d);
      if (match.isNotEmpty &&
          widget.module.meta.difficulties.contains(match.first)) {
        _difficulty = match.first;
      }
    }
  }

  void _play() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GameHostScreen(
          module: widget.module,
          difficulty: _difficulty,
          variant: _variant,
          playerCount: _setup.playerCount,
          vsComputer: _vsComputer,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.module.meta;
    final store = AppScope.storeOf(context);
    final t = Theme.of(context).textTheme;
    final best = store.bestScore(m.id);
    final fav = store.isFavorite(m.id);
    final saved = store.gameState(m.id);
    final cur = saved?['current'] as Map?;
    final canContinue =
        cur != null &&
        cur['difficulty'] == _difficulty.name &&
        (cur['setup'] == null || cur['setup'] == _setup.setupKey);
    final wide =
        MediaQuery.sizeOf(context).width > MediaQuery.sizeOf(context).height;

    final art = ClipRRect(
      borderRadius: BorderRadius.circular(Radii.lg),
      child: Hero(
        tag: 'art_${m.id}',
        child: GameArt(meta: m, iconScale: 0.5),
      ),
    );

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          m.category.label.toUpperCase(),
          style: t.labelMedium?.copyWith(
            color: AppColors.emerald,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: Space.xs),
        Text(m.name, style: t.headlineMedium),
        const SizedBox(height: Space.sm),
        Text(m.description, style: t.bodyMedium?.copyWith(height: 1.5)),
        const SizedBox(height: Space.lg),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            _Pill(
              Icons.emoji_events_outlined,
              best == null ? '${m.scoreLabel}: —' : '${m.scoreLabel}: $best',
            ),
            _Pill(Icons.screen_rotation_rounded, m.orientation.label),
            _Pill(
              Icons.person_outline_rounded,
              m.supportsMultiplayer
                  ? (m.minPlayers == m.maxPlayers
                        ? '${m.maxPlayers} players'
                        : '${m.minPlayers}–${m.maxPlayers} players')
                  : 'Single player',
            ),
          ],
        ),
        if (m.variants.length > 1) ...[
          const SizedBox(height: Space.xl),
          Text(m.variantLabel, style: t.titleMedium),
          const SizedBox(height: Space.sm),
          _Choice<int>(
            values: [for (var i = 0; i < m.variants.length; i++) i],
            label: (i) => m.variants[i],
            selected: _variant,
            onChanged: (v) => setState(() => _variant = v),
          ),
        ],
        if (m.supportsMultiplayer) ...[
          const SizedBox(height: Space.xl),
          Text('Players', style: t.titleMedium),
          const SizedBox(height: Space.sm),
          if (m.maxPlayers > m.minPlayers.clamp(2, 4)) ...[
            _Choice<int>(
              values: [
                for (var n = m.minPlayers.clamp(2, 4); n <= m.maxPlayers; n++)
                  n,
              ],
              label: (n) => '$n players',
              selected: _players,
              onChanged: (v) => setState(() => _players = v),
            ),
            const SizedBox(height: Space.md),
          ],
          _Choice<bool>(
            values: const [true, false],
            label: (ai) => ai ? 'vs Computer' : 'Pass & play',
            selected: _vsComputer,
            onChanged: (v) => setState(() => _vsComputer = v),
          ),
        ],
        if (m.difficulties.length > 1) ...[
          const SizedBox(height: Space.xl),
          Text('Difficulty', style: t.titleMedium),
          const SizedBox(height: Space.sm),
          SegmentedButton<Difficulty>(
            segments: [
              for (final d in m.difficulties)
                ButtonSegment(value: d, label: Text(d.label)),
            ],
            selected: {_difficulty},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _difficulty = s.first),
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: AppColors.emerald.withValues(
                alpha: 0.22,
              ),
              selectedForegroundColor: AppColors.text,
              foregroundColor: AppColors.textMuted,
              side: BorderSide(color: AppColors.outline),
              minimumSize: const Size(0, kMinTouch),
            ),
          ),
        ],
        const SizedBox(height: Space.xl),
        Text('How to play', style: t.titleMedium),
        const SizedBox(height: Space.sm),
        for (final line in m.instructions)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.only(top: 7, right: Space.md),
                  child: Icon(Icons.circle, size: 6, color: AppColors.gold),
                ),
                Expanded(
                  child: Text(
                    line,
                    style: t.bodyMedium?.copyWith(height: 1.45),
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    final playButton = FilledButton.icon(
      onPressed: _play,
      icon: Icon(
        canContinue
            ? Icons.play_circle_outline_rounded
            : Icons.play_arrow_rounded,
      ),
      label: Text(canContinue ? 'Continue' : 'Play'),
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
    );

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: fav ? 'Remove from favorites' : 'Add to favorites',
            onPressed: () => store.toggleFavorite(m.id),
            icon: Icon(
              fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              color: fav ? AppColors.gold : null,
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: wide
            ? Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.xl,
                  0,
                  Space.xl,
                  Space.lg,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 4,
                      child: Column(
                        children: [
                          Expanded(child: art),
                          const SizedBox(height: Space.lg),
                          playButton,
                        ],
                      ),
                    ),
                    const SizedBox(width: Space.xl),
                    Expanded(
                      flex: 6,
                      child: SingleChildScrollView(child: info),
                    ),
                  ],
                ),
              )
            : Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(
                        Space.lg,
                        0,
                        Space.lg,
                        Space.lg,
                      ),
                      children: [
                        AspectRatio(aspectRatio: 16 / 10, child: art),
                        const SizedBox(height: Space.xl),
                        info,
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Space.lg,
                      Space.sm,
                      Space.lg,
                      Space.lg,
                    ),
                    child: playButton,
                  ),
                ],
              ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: Space.md,
      vertical: Space.sm,
    ),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(Radii.pill),
      border: Border.all(color: AppColors.outline),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: AppColors.gold),
        const SizedBox(width: Space.xs + 2),
        Text(text, style: TextStyle(fontSize: 13, color: AppColors.text)),
      ],
    ),
  );
}

class _Choice<T> extends StatelessWidget {
  const _Choice({
    required this.values,
    required this.label,
    required this.selected,
    required this.onChanged,
  });
  final List<T> values;
  final String Function(T) label;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) =>
      values.length > 3 ? _chips() : _segments();

  /// Many options: chips that wrap instead of squeezing one row.
  Widget _chips() => Wrap(
    spacing: Space.sm,
    runSpacing: Space.sm,
    children: [
      for (final v in values)
        ChoiceChip(
          label: Text(label(v)),
          selected: v == selected,
          showCheckmark: false,
          onSelected: (_) => onChanged(v),
          selectedColor: AppColors.emerald.withValues(alpha: 0.22),
          backgroundColor: AppColors.surface,
          side: BorderSide(
            color: v == selected ? AppColors.emerald : AppColors.outline,
          ),
          labelStyle: TextStyle(
            color: v == selected ? AppColors.text : AppColors.textMuted,
            fontWeight: FontWeight.w600,
          ),
          materialTapTargetSize: MaterialTapTargetSize.padded,
        ),
    ],
  );

  Widget _segments() => SegmentedButton<T>(
    segments: [
      for (final v in values) ButtonSegment(value: v, label: Text(label(v))),
    ],
    selected: {selected},
    showSelectedIcon: false,
    onSelectionChanged: (s) => onChanged(s.first),
    style: SegmentedButton.styleFrom(
      selectedBackgroundColor: AppColors.emerald.withValues(alpha: 0.22),
      selectedForegroundColor: AppColors.text,
      foregroundColor: AppColors.textMuted,
      side: BorderSide(color: AppColors.outline),
      minimumSize: const Size(0, kMinTouch),
    ),
  );
}
