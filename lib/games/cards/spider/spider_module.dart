import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import '../klondike/logic/klondike_engine.dart' show PlayingCard;
import '../klondike/playing_card_view.dart';
import 'logic/spider_engine.dart';

class SpiderModule extends GameModule {
  const SpiderModule();

  static int suitsFor(Difficulty d) => switch (d) {
    Difficulty.easy => 1,
    Difficulty.medium => 2,
    Difficulty.hard => 4,
  };

  @override
  GameMeta get meta => const GameMeta(
    id: 'spider',
    name: 'Spider Solitaire',
    tagline: 'Two decks, eight runs to clear',
    description:
        'Order the cards in ten columns into runs from King down to Ace. '
        'A finished run of one suit leaves the table. Easy uses one suit, '
        'Medium two and Hard all four.',
    category: GameCategory.cards,
    icon: Icons.pest_control_outlined,
    accent: Color(0xFF55745F),
    showTimer: true,
    scoreLabel: 'Best score',
    instructions: [
      'Any card can go on a card one rank higher, whatever its suit.',
      'Only a run of one suit moves together.',
      'A full King-to-Ace run of one suit is cleared away.',
      'Tap the stock (top right) to deal a card onto every column.',
      'You cannot deal while a column is empty.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => SpiderSession(launch);
}

class SpiderSession extends GameSession {
  SpiderSession(super.launch, {this.seed}) {
    final cur = launch.savedState?['current'];
    if (cur is Map && cur['difficulty'] == launch.difficulty.name) {
      game = Spider.fromJson((cur['state'] as Map).cast());
      if (game?.isWon ?? false) game = null;
      if (game != null) {
        history.addAll(
          ((cur['history'] as List?) ?? const []).map(
            (h) => (h as Map).cast<String, Object?>(),
          ),
        );
      }
    }
    game ??= _deal();
    _hud = ValueNotifier(_hudState());
    _actions = [
      GameAction(
        id: 'undo',
        label: 'Undo',
        icon: Icons.undo_rounded,
        onPressed: undo,
        enabled: history.isNotEmpty,
      ),
      GameAction(
        id: 'hint',
        label: 'Hint',
        icon: Icons.lightbulb_outline_rounded,
        onPressed: hint,
      ),
    ];
  }

  final int? seed;
  Spider? game;
  Spider get g => game!;
  final List<Map<String, Object?>> history = [];
  late final ValueNotifier<HudState> _hud;
  late final List<GameAction> _actions;
  final ValueNotifier<int> revision = ValueNotifier(0);

  /// Uids to highlight for a hint, and the column they should go to
  /// (-1: the stock).
  final ValueNotifier<(Set<int>, int)?> hintMove = ValueNotifier(null);
  Set<int> lastMoved = {};
  bool _finished = false;

  Spider _deal() => Spider.deal(
    suits: SpiderModule.suitsFor(launch.difficulty),
    seed: seed ?? math.Random().nextInt(1 << 31),
  );

  HudState _hudState() => HudState(
    title: 'Score ${g.score}',
    detail: '${g.completed.length} / 8 runs  ·  ${g.dealsLeft} deals left',
  );

  void _haptic(Future<void> Function() f) {
    launch.feel(f);
  }

  bool get _locked => isPaused || _finished;

  void _refresh() {
    _hud.value = _hudState();
    _actions.first.enabled.value = history.isNotEmpty && !_finished;
    revision.value++;
  }

  void _snapshot() {
    history.add(g.toJson());
    if (history.length > 200) history.removeAt(0);
  }

  bool tryMove(SpMove m) {
    if (_locked || !g.isLegal(m)) return false;
    final src = g.columns[m.from];
    final ids = {for (final c in src.sublist(src.length - m.count)) c.uid};
    _snapshot();
    final done = g.move(m)!;
    _haptic(
      done >= 0 ? HapticFeedback.mediumImpact : HapticFeedback.selectionClick,
    );
    if (done >= 0) _runCleared(done);
    _after(ids);
    return true;
  }

  bool tapCard(int column, int count) {
    if (_locked) return false;
    final m = g.autoMove(column, count);
    if (m == null) {
      _haptic(HapticFeedback.lightImpact);
      return false;
    }
    return tryMove(m);
  }

  void tapStock() {
    if (_locked) return;
    final why = g.dealBlocker;
    if (why != null) {
      emit(GameNotice(why));
      _haptic(HapticFeedback.lightImpact);
      return;
    }
    _snapshot();
    final top = [
      for (var i = 0; i < 10; i++) g.stock[g.stock.length - 1 - i].uid,
    ];
    final done = g.deal()!;
    _haptic(HapticFeedback.selectionClick);
    for (final s in done) {
      _runCleared(s);
    }
    _after(top.toSet());
  }

  void _runCleared(int suit) {
    emit(GameNotice('${PlayingCard.suits[suit]} run cleared!'));
  }

  void _after(Set<int> moved) {
    lastMoved = moved;
    hintMove.value = null;
    _refresh();
    if (g.isWon) {
      _win();
      return;
    }
    emit(SaveRequested(_save()));
  }

  void _win() {
    if (_finished) return;
    _finished = true;
    _refresh();
    _haptic(HapticFeedback.heavyImpact);
    emit(ScoreUpdated(g.score));
    emit(SaveRequested(_save()));
    emit(
      GameCompleted(
        won: true,
        score: g.score,
        title: 'All runs cleared!',
        message: 'Score ${g.score}  ·  ${g.moves} moves',
      ),
    );
  }

  void undo() {
    if (_locked || history.isEmpty) return;
    game = Spider.fromJson(history.removeLast());
    // Undo costs a point, as in the classic game.
    g.score--;
    lastMoved = {};
    hintMove.value = null;
    _haptic(HapticFeedback.selectionClick);
    _refresh();
    emit(SaveRequested(_save()));
  }

  void hint() {
    if (_locked) return;
    final m = g.hint();
    if (m != null) {
      final src = g.columns[m.from];
      hintMove.value = (
        {for (final c in src.sublist(src.length - m.count)) c.uid},
        m.to,
      );
    } else if (g.dealBlocker == null) {
      hintMove.value = (<int>{}, -1);
    } else {
      emit(
        GameNotice(
          g.stock.isEmpty
              ? 'No helpful moves left. Try Undo.'
              : 'Fill the empty column, then deal.',
        ),
      );
    }
  }

  @override
  void restart() {
    _finished = false;
    game = _deal();
    history.clear();
    lastMoved = {};
    hintMove.value = null;
    _refresh();
    emit(SaveRequested(_save()));
  }

  Map<String, dynamic> _save() => {
    if (!_finished && !g.isWon)
      'current': {
        'difficulty': launch.difficulty.name,
        'state': g.toJson(),
        'history': history.length > 40
            ? history.sublist(history.length - 40)
            : history,
      },
  };

  @override
  Map<String, dynamic>? saveState() => _save();

  @override
  ValueListenable<HudState> get hud => _hud;

  @override
  List<GameAction> get actions => _actions;

  @override
  Widget buildView(BuildContext context) => _View(session: this);

  @override
  void dispose() {
    _hud.dispose();
    revision.dispose();
    hintMove.dispose();
    super.dispose();
  }
}

class _Layout {
  _Layout(Size size, Spider g) {
    final w = size.width, h = size.height;
    gap = (w * 0.01).clamp(2.0, 8.0);
    final byW = (w - gap * 11) / 10;
    final byH = (h - gap * 3) / (1.4 * 4.6);
    cardW = math.min(byW, byH).clamp(20.0, 96.0);
    cardH = cardW * 1.4;
    left = (w - (cardW * 10 + gap * 9)) / 2;
    top = gap;
    tabTop = top + cardH + gap * 2;
    maxBottom = h - gap;
    for (var c = 0; c < 10; c++) {
      final col = g.columns[c];
      final down = col.where((x) => !x.up).length;
      final up = col.length - down;
      var fd = cardH * 0.12, fu = cardH * 0.28;
      final avail = maxBottom - tabTop - cardH;
      if (down * fd + math.max(0, up - 1) * fu > avail) {
        fd = cardH * 0.07;
        if (up > 1) {
          fu = math.max(cardH * 0.12, (avail - down * fd) / (up - 1));
        }
      }
      downStep[c] = fd;
      upStep[c] = fu;
    }
  }

  late final double gap, cardW, cardH, left, top, tabTop, maxBottom;
  final downStep = List.filled(10, 0.0);
  final upStep = List.filled(10, 0.0);

  double colX(int c) => left + c * (cardW + gap);
  Rect slot(int c, double y) => Rect.fromLTWH(colX(c), y, cardW, cardH);
  Rect get stock => slot(9, top);
  Rect done(int i) => slot(0, top).translate(i * cardW * 0.28, 0);
  Rect column(int c) =>
      Rect.fromLTRB(colX(c), tabTop, colX(c) + cardW, maxBottom);
}

class _Drag {
  _Drag(this.from, this.count, this.ids);
  final int from;
  final int count;
  final List<int> ids;
  Offset delta = Offset.zero;
}

class _View extends StatefulWidget {
  const _View({required this.session});
  final SpiderSession session;
  @override
  State<_View> createState() => _ViewState();
}

class _ViewState extends State<_View> {
  SpiderSession get s => widget.session;
  _Drag? _drag;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        return AnimatedBuilder(
          animation: Listenable.merge([s.revision, s.hintMove]),
          builder: (context, _) {
            final g = s.g;
            final l = _Layout(box.biggest, g);
            final hint = s.hintMove.value;
            final drag = _drag;
            final dragging = drag?.ids.toSet() ?? const <int>{};

            // Card placement: uid -> (rect, card, column, index).
            final placed = <int, (Rect, SpCard, int, int)>{};
            final order = <int>[];
            // The stock shows one card back per remaining deal.
            for (var i = 0; i < g.stock.length; i++) {
              final k = (g.stock.length - 1 - i) ~/ 10;
              final r = l.stock.translate(-k * l.cardW * 0.18, 0);
              placed[g.stock[i].uid] = (r, g.stock[i], -1, i);
              order.add(g.stock[i].uid);
            }
            for (var c = 0; c < 10; c++) {
              var y = l.tabTop;
              final col = g.columns[c];
              for (var i = 0; i < col.length; i++) {
                placed[col[i].uid] = (l.slot(c, y), col[i], c, i);
                order.add(col[i].uid);
                y += col[i].up ? l.upStep[c] : l.downStep[c];
              }
            }
            raiseMoved(order, s.lastMoved);

            (int, int)? pick(Offset p) {
              for (final uid in order.reversed) {
                final (r, card, c, i) = placed[uid]!;
                if (!r.contains(p)) continue;
                if (c < 0) return (-1, 0);
                final n = g.columns[c].length - i;
                return card.up && g.canPick(c, n) ? (c, n) : null;
              }
              return null;
            }

            int? dropTarget(Rect dragged) {
              int? best;
              var area = 0.0;
              for (var c = 0; c < 10; c++) {
                final i = l.column(c).intersect(dragged);
                if (i.width <= 0 || i.height <= 0) continue;
                if (i.width * i.height > area) {
                  area = i.width * i.height;
                  best = c;
                }
              }
              return best;
            }

            final children = <Widget>[
              _Slot(
                rect: l.slot(0, l.top),
                text: g.completed.isEmpty ? 'K–A' : '',
                label: '${g.completed.length} of 8 runs cleared',
              ),
              _Slot(
                rect: l.stock,
                text: g.stock.isEmpty ? '' : null,
                label: g.stock.isEmpty
                    ? 'Stock empty'
                    : 'Stock, ${g.dealsLeft} deals left',
                glow: hint?.$2 == -1,
                onTap: s.tapStock,
              ),
              for (var c = 0; c < 10; c++)
                if (g.columns[c].isEmpty)
                  _Slot(
                    rect: l.slot(c, l.tabTop),
                    label: 'Empty column ${c + 1}',
                    glow: hint?.$2 == c,
                  ),
              // Cleared runs, shown as their Kings.
              for (var i = 0; i < g.completed.length; i++)
                Positioned.fromRect(
                  rect: l.done(i),
                  child: PlayingCardView(
                    card: PlayingCard(g.completed[i], 13),
                    faceUp: true,
                  ),
                ),
            ];
            final ordered = [
              ...order.where((id) => !dragging.contains(id)),
              ...?drag?.ids,
            ];
            for (final uid in ordered) {
              final (base, card, c, i) = placed[uid]!;
              final isDragged = dragging.contains(uid);
              final r = isDragged ? base.shift(drag!.delta) : base;
              final target = hint?.$2;
              final targetGlow =
                  target != null &&
                  target >= 0 &&
                  g.columns[target].isNotEmpty &&
                  g.columns[target].last.uid == uid;
              children.add(
                AnimatedPositioned(
                  key: ValueKey(uid),
                  duration: isDragged
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  left: r.left,
                  top: r.top,
                  width: r.width,
                  height: r.height,
                  child: Semantics(
                    onTap: () {
                      if (c < 0) {
                        s.tapStock();
                        return;
                      }
                      final n = g.columns[c].length - i;
                      if (card.up && g.canPick(c, n)) s.tapCard(c, n);
                    },
                    child: PlayingCardView(
                      card: card.card,
                      faceUp: card.up,
                      highlight:
                          (hint?.$1.contains(uid) ?? false) || targetGlow,
                      lifted: isDragged,
                    ),
                  ),
                ),
              );
            }
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTapUp: (d) {
                final hit = pick(d.localPosition);
                if (hit == null) {
                  if (l.stock.contains(d.localPosition)) s.tapStock();
                  return;
                }
                if (hit.$1 < 0) {
                  s.tapStock();
                } else {
                  s.tapCard(hit.$1, hit.$2);
                }
              },
              onPanStart: (d) {
                final hit = pick(d.localPosition);
                if (hit == null || hit.$1 < 0 || s.isPaused) return;
                final col = g.columns[hit.$1];
                setState(
                  () => _drag = _Drag(hit.$1, hit.$2, [
                    for (final c in col.sublist(col.length - hit.$2)) c.uid,
                  ]),
                );
              },
              onPanUpdate: (d) {
                if (_drag == null) return;
                setState(() => _drag!.delta += d.delta);
              },
              onPanEnd: (_) {
                final dr = _drag;
                if (dr == null) return;
                final first = placed[dr.ids.first]!.$1.shift(dr.delta);
                final to = dropTarget(first);
                setState(() => _drag = null);
                if (to == null ||
                    to == dr.from ||
                    !s.tryMove(SpMove(dr.from, dr.count, to))) {
                  s.lastMoved = dr.ids.toSet();
                  s.revision.value++;
                }
              },
              onPanCancel: () => setState(() => _drag = null),
              child: Stack(clipBehavior: Clip.none, children: children),
            );
          },
        );
      },
    );
  }
}

class _Slot extends StatelessWidget {
  const _Slot({
    required this.rect,
    required this.label,
    this.text,
    this.glow = false,
    this.onTap,
  });
  final Rect rect;
  final String label;
  final String? text;
  final bool glow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Positioned.fromRect(
    rect: rect,
    child: Semantics(
      label: label,
      button: onTap != null,
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(rect.width * 0.1),
          border: Border.all(
            color: glow ? AppColors.emerald : AppColors.outline,
            width: glow ? 2.5 : 1.5,
          ),
          color: AppColors.surface.withValues(alpha: 0.6),
        ),
        child: Center(
          child: ExcludeSemantics(
            child: FittedBox(
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Text(
                  text ?? '',
                  style: TextStyle(
                    color: AppColors.textMuted.withValues(alpha: 0.5),
                    fontSize: rect.width * 0.3,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
