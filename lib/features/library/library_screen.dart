import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../core/game_module.dart';
import '../../shared/game_card.dart';
import '../details/game_details_screen.dart';

enum _Sort { az, recent }

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});
  @override
  State<LibraryScreen> createState() => LibraryScreenState();
}

class LibraryScreenState extends State<LibraryScreen> {
  final _query = TextEditingController();
  GameCategory? _category;
  _Sort _sort = _Sort.az;

  void setQuery(String q) => setState(() => _query.text = q);

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.storeOf(context);
    final registry = AppScope.registryOf(context);
    final t = Theme.of(context).textTheme;
    final present = {for (final m in registry.modules) m.meta.category};

    var games = registry
        .search(_query.text)
        .where((m) => _category == null || m.meta.category == _category)
        .toList();
    if (_sort == _Sort.az) {
      games.sort((a, b) => a.meta.name.compareTo(b.meta.name));
    } else {
      final order = store.recent;
      int rank(GameModule m) {
        final i = order.indexOf(m.meta.id);
        return i < 0 ? 1 << 20 : i;
      }

      games.sort((a, b) => rank(a).compareTo(rank(b)));
    }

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
                  Space.sm,
                ),
                sliver: SliverList.list(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text('Game library', style: t.headlineMedium),
                        ),
                        PopupMenuButton<_Sort>(
                          tooltip: 'Sort',
                          initialValue: _sort,
                          onSelected: (s) => setState(() => _sort = s),
                          icon: const Icon(Icons.sort_rounded),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: _Sort.az,
                              child: Text('A – Z'),
                            ),
                            PopupMenuItem(
                              value: _Sort.recent,
                              child: Text('Recently played'),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.md),
                    TextField(
                      controller: _query,
                      onChanged: (_) => setState(() {}),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Search games',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _query.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () => setState(_query.clear),
                              ),
                        filled: true,
                        fillColor: AppColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(Radii.md),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: Space.md),
                    SizedBox(
                      height: kMinTouch,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _chip('All', null),
                          for (final cat in GameCategory.values)
                            if (present.contains(cat)) _chip(cat.label, cat),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (games.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Text(
                      'No games match "${_query.text}"',
                      style: t.bodyMedium,
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    Space.lg,
                    Space.sm,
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
                    itemCount: games.length,
                    itemBuilder: (context, i) => GameCard(
                      meta: games[i].meta,
                      onTap: () => openGameDetails(context, games[i]),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _chip(String label, GameCategory? cat) {
    final selected = _category == cat;
    return Padding(
      padding: const EdgeInsets.only(right: Space.sm),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _category = cat),
        showCheckmark: false,
        selectedColor: AppColors.emerald.withValues(alpha: 0.22),
        backgroundColor: AppColors.surface,
        side: BorderSide(
          color: selected ? AppColors.emerald : AppColors.outline,
        ),
        labelStyle: TextStyle(
          color: selected ? AppColors.text : AppColors.textMuted,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.pill),
        ),
      ),
    );
  }
}
