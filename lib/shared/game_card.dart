import 'package:flutter/material.dart';

import '../app/app_scope.dart';
import '../app/theme.dart';
import '../core/game_module.dart';

/// Number of grid columns: 2 in portrait, 3–5 in landscape by width.
int gridColumnsFor(BoxConstraints c, Orientation o) {
  if (o == Orientation.portrait && c.maxWidth < 600) return 2;
  if (o == Orientation.portrait) return 3;
  return (c.maxWidth / 210).floor().clamp(3, 5);
}

/// Artwork tile for a game: accent gradient, soft pattern, large glyph.
class GameArt extends StatelessWidget {
  const GameArt({super.key, required this.meta, this.iconScale = 0.42});
  final GameMeta meta;
  final double iconScale;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final s = c.biggest.shortestSide;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(meta.accent, AppColors.card, 0.35)!,
                Color.lerp(meta.accent, AppColors.background, 0.75)!,
              ],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                right: -s * 0.18,
                bottom: -s * 0.22,
                child: Icon(
                  meta.icon,
                  size: s * 0.95,
                  color: Colors.white.withValues(alpha: 0.06),
                ),
              ),
              Center(
                child: Container(
                  padding: EdgeInsets.all(s * 0.1),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.background.withValues(alpha: 0.28),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                      width: 1.2,
                    ),
                  ),
                  child: Icon(
                    meta.icon,
                    size: s * iconScale * 0.62,
                    color: AppColors.light,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class GameCard extends StatelessWidget {
  const GameCard({super.key, required this.meta, required this.onTap});
  final GameMeta meta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.storeOf(context);
    final fav = store.isFavorite(meta.id);
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: '${meta.name}, ${meta.category.label}',
      child: Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(Radii.lg),
        clipBehavior: Clip.antiAlias,
        elevation: 0,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Hero(
                      tag: 'art_${meta.id}',
                      child: GameArt(meta: meta),
                    ),
                    Positioned(
                      top: 2,
                      right: 2,
                      child: IconButton(
                        tooltip: fav
                            ? 'Remove from favorites'
                            : 'Add to favorites',
                        onPressed: () => store.toggleFavorite(meta.id),
                        icon: Icon(
                          fav
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: fav ? AppColors.gold : AppColors.light,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.md,
                  Space.sm,
                  Space.md,
                  Space.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      meta.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      meta.category.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodySmall?.copyWith(color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
