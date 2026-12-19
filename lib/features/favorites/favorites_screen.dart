import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../shared/game_card.dart';
import '../details/game_details_screen.dart';

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.storeOf(context);
    final registry = AppScope.registryOf(context);
    final t = Theme.of(context).textTheme;
    final favs = [for (final id in store.favorites) ?registry.byId(id)];

    return SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, c) {
          final cols = gridColumnsFor(c, MediaQuery.orientationOf(context));
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  Space.lg,
                  Space.xl,
                  Space.lg,
                  Space.lg,
                ),
                sliver: SliverToBoxAdapter(
                  child: Text('Favorites', style: t.headlineMedium),
                ),
              ),
              if (favs.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.all(Space.xxl),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.favorite_border_rounded,
                          size: 56,
                          color: AppColors.textMuted,
                        ),
                        const SizedBox(height: Space.lg),
                        Text('No favorites yet', style: t.titleLarge),
                        const SizedBox(height: Space.sm),
                        Text(
                          'Tap the heart on any game to keep it here.',
                          textAlign: TextAlign.center,
                          style: t.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    Space.lg,
                    0,
                    Space.lg,
                    Space.xxl,
                  ),
                  sliver: SliverGrid.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      mainAxisSpacing: Space.md,
                      crossAxisSpacing: Space.md,
                      childAspectRatio: 0.82,
                    ),
                    itemCount: favs.length,
                    itemBuilder: (context, i) => GameCard(
                      meta: favs[i].meta,
                      onTap: () => openGameDetails(context, favs[i]),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
