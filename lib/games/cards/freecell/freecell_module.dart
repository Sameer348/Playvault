import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import '../klondike/logic/klondike_engine.dart' show PlayingCard;
import '../klondike/playing_card_view.dart';
import 'logic/freecell_engine.dart';

class FreeCellModule extends GameModule {
  const FreeCellModule();

  @override
  GameMeta get meta => const GameMeta(
    id: 'freecell',
    name: 'FreeCell',
    tagline: 'Solitaire where every card is face up',
    description:
        'All 52 cards are dealt face up into eight columns. Use the four free '
        'cells to park cards while you dig out the Aces, then build each suit '
        'up from Ace to King. Almost every deal can be won with careful play.',
    category: GameCategory.cards,
    icon: Icons.filter_none_rounded,
    accent: Color(0xFF3E7A63),
    showTimer: true,
    scoreLabel: 'Fewest moves',
    higherScoreIsBetter: false,
    instructions: [
      'Columns build down in alternating colours: a red 7 on a black 8.',
      'Any card can go into an empty free cell (top left).',
      'Any card or run can go into an empty column.',
      'Free cells and empty columns let you move runs of several cards.',
      'Easy deals the Aces to the front. Hard has no hints.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => FreeCellSession(launch);
}

class FreeCellSession extends GameSession {
  FreeCellSession(super.launch, {this.seed}) {
    final cur = launch.savedState?['current'];
    if (cur is Map && cur['difficulty'] == launch.difficulty.name) {
      game = FreeCell.fromJson((cur['state'] as Map).cast());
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
      if (launch.difficulty != Difficulty.hard)
        GameAction(
          id: 'hint',
          label: 'Hint',
          icon: Icons.lightbulb_outline_rounded,
          onPressed: hint,
        ),
    ];
  }

  final int? seed;
  FreeCell? game;
  FreeCell get g => game!;
  final List<Map<String, Object?>> history = [];
  late final ValueNotifier<HudState> _hud;
  late final List<GameAction> _actions;
  final ValueNotifier<int> revision = ValueNotifier(0);
  final ValueNotifier<(Set<int>, FcRef)?> hintMove = ValueNotifier(null);
  Set<int> lastMoved = {};
  Timer? _auto;
  bool _finished = false;

  FreeCell _deal() => FreeCell.deal(
    seed: seed ?? math.Random().nextInt(1 << 31),
    acesUp: launch.difficulty == Difficulty.easy,
  );

  HudState _hudState() => HudState(
    title: '${g.moves} moves',
    detail: '${g.foundations.fold<int>(0, (a, f) => a + f.length)} / 52 home',
  );

  void _haptic(Future<void> Function() f) {
    launch.feel(f);
  }

  bool get _locked => isPaused || _finished || (_auto?.isActive ?? false);

  void _refresh() {
    _hud.value = _hudState();
    _actions.first.enabled.value = history.isNotEmpty && !_finished;
    revision.value++;
  }

  bool tryMove(FcMove m) {
    if (_locked || !g.isLegal(m)) return false;
    final src = g.cardsAt(m.from);
    final ids = {for (final c in src.sublist(src.length - m.count)) c.id};
    history.add(g.toJson());
    if (history.length > 300) history.removeAt(0);
    g.move(m);
    _haptic(
      m.to.kind == FcKind.foundation
          ? HapticFeedback.mediumImpact
          : HapticFeedback.selectionClick,
    );
    _after(ids);
    return true;
  }

  /// Tap on a card: send it (and the run above it) somewhere useful.
  bool tapCard(FcRef from, int count) {
    if (_locked) return false;
    final m = g.autoMove(from, count);
    if (m == null) {
      _haptic(HapticFeedback.lightImpact);
      return false;
    }
    return tryMove(m);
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
    _runAuto();
  }

  /// Sends safe cards home one by one, so the player sees them fly.
  void _runAuto() {
    if (g.safeFoundationMove() == null) return;
    _auto?.cancel();
    _auto = Timer.periodic(const Duration(milliseconds: 130), (t) {
      if (isPaused) return;
      final m = g.safeFoundationMove();
      if (m == null) {
        t.cancel();
        _refresh();
        emit(SaveRequested(_save()));
        return;
      }
      final id = g.cardsAt(m.from).last.id;
      g.move(m);
      _haptic(HapticFeedback.selectionClick);
      lastMoved = {id};
      _refresh();
      if (g.isWon) {
        t.cancel();
        Timer(const Duration(milliseconds: 380), _win);
      }
    });
  }

  /// Runs the automatic moves straight away (tests and restore).
  @visibleForTesting
  void settle() {
    _auto?.cancel();
    while (true) {
      final m = g.safeFoundationMove();
      if (m == null) break;
      g.move(m);
    }
    if (g.isWon) {
      _win();
    } else {
      _refresh();
    }
  }

  void _win() {
    if (_finished) return;
    _finished = true;
    _auto?.cancel();
    _refresh();
    _haptic(HapticFeedback.heavyImpact);
    emit(ScoreUpdated(g.moves));
    emit(SaveRequested(_save()));
    emit(
      GameCompleted(
        won: true,
        score: g.moves,
        title: 'Solved!',
        message: '${g.moves} moves',
      ),
    );
  }

  void undo() {
    if (_locked || history.isEmpty) return;
    game = FreeCell.fromJson(history.removeLast());
    lastMoved = {};
    hintMove.value = null;
    _haptic(HapticFeedback.selectionClick);
    _refresh();
    emit(SaveRequested(_save()));
  }

  void hint() {
    if (_locked) return;
    final m = g.hint();
    if (m == null) {
      emit(const GameNotice('No obvious move. Try a free cell, or Undo.'));
      return;
    }
    final src = g.cardsAt(m.from);
    hintMove.value = (
      {for (final c in src.sublist(src.length - m.count)) c.id},
      m.to,
    );
  }

  @override
  void restart() {
    _auto?.cancel();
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
        // Keep the save small: the last 60 positions are enough to undo.
        'history': history.length > 60
            ? history.sublist(history.length - 60)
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
    _auto?.cancel();
    _hud.dispose();
    revision.dispose();
    hintMove.dispose();
    super.dispose();
  }
}

class _Layout {
  _Layout(Size size, FreeCell g) {
    final w = size.width, h = size.height;
    gap = (w * 0.014).clamp(3.0, 10.0);
    final byW = (w - gap * 9) / 8;
    final byH = (h - gap * 3) / (1.4 * 4.2);
    cardW = math.min(byW, byH).clamp(22.0, 110.0);
    cardH = cardW * 1.4;
    left = (w - (cardW * 8 + gap * 7)) / 2;
    top = gap;
    tabTop = top + cardH + gap * 2;
    maxBottom = h - gap;
    for (var c = 0; c < 8; c++) {
      final n = g.columns[c].length;
      var step = cardH * 0.3;
      final avail = maxBottom - tabTop - cardH;
      if (n > 1 && step * (n - 1) > avail) step = math.max(avail / (n - 1), 6);
      steps[c] = step;
    }
  }

  late final double gap, cardW, cardH, left, top, tabTop, maxBottom;
  final steps = List.filled(8, 0.0);

  double colX(int c) => left + c * (cardW + gap);
  Rect slot(int c, double y) => Rect.fromLTWH(colX(c), y, cardW, cardH);

  /// Free cells sit over the left columns, foundations over the right.
  Rect cell(int i, int count) => slot(i, top);
  Rect foundation(int i) => slot(4 + i, top);
  Rect column(int c) =>
      Rect.fromLTRB(colX(c), tabTop, colX(c) + cardW, maxBottom);
}

class _Drag {
  _Drag(this.from, this.count, this.ids);
  final FcRef from;
  final int count;
  final List<int> ids;
  Offset delta = Offset.zero;
}

class _View extends StatefulWidget {
  const _View({required this.session});
  final FreeCellSession session;
  @override
  State<_View> createState() => _ViewState();
}

class _ViewState extends State<_View> {
  FreeCellSession get s => widget.session;
  _Drag? _drag;

  ({Map<int, Rect> rects, List<int> order, Map<int, (FcRef, int)> where})
  _place(_Layout l) {
    final g = s.g;
    final rects = <int, Rect>{};
    final order = <int>[];
    final where = <int, (FcRef, int)>{};
    void put(PlayingCard c, Rect r, FcRef p, int i) {
      rects[c.id] = r;
      order.add(c.id);
      where[c.id] = (p, i);
    }

    for (var i = 0; i < g.cells.length; i++) {
      final c = g.cells[i];
      if (c != null) {
        put(c, l.cell(i, g.cells.length), FcRef(FcKind.cell, i), 0);
      }
    }
    for (var f = 0; f < 4; f++) {
      for (var i = 0; i < g.foundations[f].length; i++) {
        put(
          g.foundations[f][i],
          l.foundation(f),
          FcRef(FcKind.foundation, f),
          i,
        );
      }
    }
    for (var c = 0; c < 8; c++) {
      for (var i = 0; i < g.columns[c].length; i++) {
        put(
          g.columns[c][i],
          l.slot(c, l.tabTop + i * l.steps[c]),
          FcRef(FcKind.column, c),
          i,
        );
      }
    }
    final moved = s.lastMoved;
    raiseMoved(order, moved);
    return (rects: rects, order: order, where: where);
  }

  (FcRef, int)? _pick(
    Offset p,
    Map<int, Rect> rects,
    List<int> order,
    Map<int, (FcRef, int)> where,
  ) {
    for (final id in order.reversed) {
      if (!rects[id]!.contains(p)) continue;
      final (pile, index) = where[id]!;
      final count = s.g.cardsAt(pile).length - index;
      return s.g.canPick(pile, count) ? (pile, count) : null;
    }
    return null;
  }

  FcRef? _dropTarget(_Layout l, Rect dragged) {
    FcRef? best;
    var bestArea = 0.0;
    void consider(FcRef ref, Rect r) {
      final i = r.intersect(dragged);
      if (i.width <= 0 || i.height <= 0) return;
      if (i.width * i.height > bestArea) {
        bestArea = i.width * i.height;
        best = ref;
      }
    }

    for (var i = 0; i < s.g.cells.length; i++) {
      consider(FcRef(FcKind.cell, i), l.cell(i, s.g.cells.length));
    }
    for (var f = 0; f < 4; f++) {
      consider(FcRef(FcKind.foundation, f), l.foundation(f));
    }
    for (var c = 0; c < 8; c++) {
      consider(FcRef(FcKind.column, c), l.column(c));
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        return AnimatedBuilder(
          animation: Listenable.merge([s.revision, s.hintMove]),
          builder: (context, _) {
            final g = s.g;
            final l = _Layout(c.biggest, g);
            final p = _place(l);
            final drag = _drag;
            final hint = s.hintMove.value;
            final children = <Widget>[
              for (var i = 0; i < g.cells.length; i++)
                _Slot(
                  rect: l.cell(i, g.cells.length),
                  icon: Icons.inbox_outlined,
                  glow: hint?.$2 == FcRef(FcKind.cell, i),
                  label: 'Free cell ${i + 1}',
                ),
              for (var f = 0; f < 4; f++)
                _Slot(
                  rect: l.foundation(f),
                  text: PlayingCard.suits[f],
                  glow: hint?.$2 == FcRef(FcKind.foundation, f),
                  label: 'Foundation ${PlayingCard.suits[f]}',
                ),
              for (var col = 0; col < 8; col++)
                if (g.columns[col].isEmpty)
                  _Slot(
                    rect: l.slot(col, l.tabTop),
                    glow: hint?.$2 == FcRef(FcKind.column, col),
                    label: 'Empty column ${col + 1}',
                  ),
            ];
            final dragging = drag?.ids.toSet() ?? const <int>{};
            final ordered = [
              ...p.order.where((id) => !dragging.contains(id)),
              ...?drag?.ids,
            ];
            for (final id in ordered) {
              var r = p.rects[id]!;
              final isDragged = dragging.contains(id);
              if (isDragged) r = r.shift(drag!.delta);
              final target = hint?.$2;
              final targetGlow =
                  target != null &&
                  target.kind == FcKind.column &&
                  g.columns[target.index].isNotEmpty &&
                  g.columns[target.index].last.id == id;
              children.add(
                AnimatedPositioned(
                  key: ValueKey(id),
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
                      final (pile, index) = p.where[id]!;
                      final n = s.g.cardsAt(pile).length - index;
                      if (s.g.canPick(pile, n)) s.tapCard(pile, n);
                    },
                    child: PlayingCardView(
                      card: PlayingCard(id ~/ 13, id % 13 + 1),
                      faceUp: true,
                      highlight: (hint?.$1.contains(id) ?? false) || targetGlow,
                      lifted: isDragged,
                    ),
                  ),
                ),
              );
            }
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              // Cards carry their own semantics and tap actions.
              excludeFromSemantics: true,
              onTapUp: (d) {
                final hit = _pick(d.localPosition, p.rects, p.order, p.where);
                if (hit != null) s.tapCard(hit.$1, hit.$2);
              },
              onPanStart: (d) {
                final hit = _pick(d.localPosition, p.rects, p.order, p.where);
                if (hit == null || s.isPaused) return;
                final src = s.g.cardsAt(hit.$1);
                final ids = [
                  for (final c in src.sublist(src.length - hit.$2)) c.id,
                ];
                setState(() => _drag = _Drag(hit.$1, hit.$2, ids));
              },
              onPanUpdate: (d) {
                if (_drag == null) return;
                setState(() => _drag!.delta += d.delta);
              },
              onPanEnd: (_) {
                final dr = _drag;
                if (dr == null) return;
                final first = p.rects[dr.ids.first]!.shift(dr.delta);
                final target = _dropTarget(l, first);
                setState(() => _drag = null);
                if (target == null ||
                    target == dr.from ||
                    !s.tryMove(FcMove(dr.from, dr.count, target))) {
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
    this.icon,
    this.glow = false,
  });
  final Rect rect;
  final String label;
  final String? text;
  final IconData? icon;
  final bool glow;

  @override
  Widget build(BuildContext context) => Positioned.fromRect(
    rect: rect,
    child: Semantics(
      label: label,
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
            child: icon != null
                ? Icon(
                    icon,
                    color: AppColors.textMuted.withValues(alpha: 0.5),
                    size: rect.width * 0.4,
                  )
                : Text(
                    text ?? '',
                    style: TextStyle(
                      color: AppColors.textMuted.withValues(alpha: 0.5),
                      fontSize: rect.width * 0.4,
                    ),
                  ),
          ),
        ),
      ),
    ),
  );
}
