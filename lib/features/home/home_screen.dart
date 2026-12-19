import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../core/game_module.dart';
import '../../shared/game_card.dart';
import '../details/game_details_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onSearch, required this.onSeeAll});
  final ValueChanged<String> onSearch;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.storeOf(context);
    final registry = AppScope.registryOf(context);
    final t = Theme.of(context).textTheme;
    final all = registry.modules;
    final recent = [for (final id in store.recent) ?registry.byId(id)];
    final continuing = recent
        .where((m) => store.hasSavedGame(m.meta.id))
        .toList();
    // Recently played excludes games already shown under Continue.
    recent.removeWhere(continuing.contains);
    final featured = all.isEmpty ? null : all.first;
    final orientation = MediaQuery.orientationOf(context);

    return SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, c) {
          final cols = gridColumnsFor(c, orientation);
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  Space.lg,
                  Space.xl,
                  Space.lg,
                  0,
                ),
                sliver: SliverList.list(
                  children: [
                    Text('Welcome back', style: t.bodyMedium),
                    const SizedBox(height: Space.xs),
                    Text('What will you play today?', style: t.headlineMedium),
                    const SizedBox(height: Space.lg),
                    _SearchField(onSubmitted: onSearch),
                    if (featured != null) ...[
                      const SizedBox(height: Space.xl),
                      _FeaturedCard(module: featured),
                    ],
                    if (continuing.isNotEmpty) ...[
                      const _SectionTitle('Continue playing'),
                      _HorizontalGames(modules: continuing),
                    ],
                    if (recent.isNotEmpty) ...[
                      const _SectionTitle('Recently played'),
                      _HorizontalGames(modules: recent),
                    ],
                    _SectionTitle(
                      'All games',
                      action: 'See all',
                      onAction: onSeeAll,
                    ),
                  ],
                ),
              ),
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
                  itemCount: all.length,
                  itemBuilder: (context, i) => GameCard(
                    meta: all[i].meta,
                    onTap: () => openGameDetails(context, all[i]),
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

class _SearchField extends StatelessWidget {
  const _SearchField({required this.onSubmitted});
  final ValueChanged<String> onSubmitted;
  @override
  Widget build(BuildContext context) => TextField(
    textInputAction: TextInputAction.search,
    onSubmitted: onSubmitted,
    decoration: InputDecoration(
      hintText: 'Search games',
      prefixIcon: const Icon(Icons.search_rounded),
      filled: true,
      fillColor: AppColors.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.md),
        borderSide: BorderSide.none,
      ),
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.action, this.onAction});
  final String text;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.xl, bottom: Space.sm),
    child: Row(
      children: [
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.titleLarge),
        ),
        if (action != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.gold,
              minimumSize: const Size(kMinTouch, kMinTouch),
            ),
            child: Text(action!),
          ),
      ],
    ),
  );
}

class _FeaturedCard extends StatelessWidget {
  const _FeaturedCard({required this.module});
  final GameModule module;
  @override
  Widget build(BuildContext context) {
    final m = module.meta;
    final t = Theme.of(context).textTheme;
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(Radii.lg),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openGameDetails(context, module),
        child: SizedBox(
          height: 168,
          child: Row(
            children: [
              AspectRatio(aspectRatio: 1, child: GameArt(meta: m)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(Space.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.sm,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(Radii.pill),
                        ),
                        child: Text(
                          'FEATURED',
                          style: t.labelSmall?.copyWith(
                            color: AppColors.gold,
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: Space.sm),
                      Text(m.name, style: t.titleLarge),
                      const SizedBox(height: Space.xs),
                      Text(
                        m.tagline,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HorizontalGames extends StatelessWidget {
  const _HorizontalGames({required this.modules});
  final List<GameModule> modules;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 176,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: modules.length,
      separatorBuilder: (_, _) => const SizedBox(width: Space.md),
      itemBuilder: (context, i) => SizedBox(
        width: 144,
        child: GameCard(
          meta: modules[i].meta,
          onTap: () => openGameDetails(context, modules[i]),
        ),
      ),
    ),
  );
}
