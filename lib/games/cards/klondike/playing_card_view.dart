import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import 'logic/klondike_engine.dart';

/// A playing card drawn with widgets. Shared by every card game.
class PlayingCardView extends StatelessWidget {
  const PlayingCardView({
    super.key,
    required this.card,
    required this.faceUp,
    this.highlight = false,
    this.lifted = false,
  });

  final PlayingCard card;
  final bool faceUp;
  final bool highlight;
  final bool lifted;

  static const red = Color(0xFFC0443A);
  static const black = Color(0xFF1B2420);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final radius = BorderRadius.circular(w * 0.1);
        final shadow = [
          BoxShadow(
            color: const Color(0x66000000),
            blurRadius: lifted ? 14 : 3,
            offset: Offset(0, lifted ? 8 : 1.5),
          ),
        ];
        final border = Border.all(
          color: highlight ? AppColors.emerald : const Color(0x33000000),
          width: highlight ? 2.5 : 0.8,
        );
        if (!faceUp) {
          return Semantics(
            label: 'Face-down card',
            excludeSemantics: true,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: shadow,
                border: border,
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF2F7F5C), Color(0xFF1C4D3A)],
                ),
              ),
              padding: EdgeInsets.all(w * 0.08),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(w * 0.06),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.7),
                  ),
                ),
                child: Center(
                  child: Icon(
                    Icons.diamond_outlined,
                    color: AppColors.gold.withValues(alpha: 0.7),
                    size: w * 0.34,
                  ),
                ),
              ),
            ),
          );
        }
        final color = card.isRed ? red : black;
        final rank = PlayingCard.ranks[card.rank - 1];
        final suit = PlayingCard.suits[card.suit];
        return Semantics(
          label: card.label,
          // The drawn rank and suit would otherwise be read out again.
          excludeSemantics: true,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.light,
              borderRadius: radius,
              boxShadow: shadow,
              border: border,
            ),
            padding: EdgeInsets.fromLTRB(
              w * 0.08,
              w * 0.04,
              w * 0.08,
              w * 0.06,
            ),
            child: Stack(
              children: [
                Align(
                  alignment: Alignment.topLeft,
                  child: Text(
                    '$rank$suit',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.clip,
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w800,
                      fontSize: w * 0.3,
                      height: 1.05,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
                Align(
                  alignment: const Alignment(0, 0.45),
                  child: Text(
                    suit,
                    style: TextStyle(
                      color: color,
                      fontSize: w * 0.5,
                      height: 1,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Moves the [moved] ids to the end of [order] (drawn on top) while
/// keeping every other card in its pile order. List.sort is not stable, so
/// sorting by "moved or not" would shuffle the z-order of larger tables.
void raiseMoved(List<int> order, Set<int> moved) {
  if (moved.isEmpty) return;
  final top = order.where(moved.contains).toList();
  order
    ..removeWhere(moved.contains)
    ..addAll(top);
}
