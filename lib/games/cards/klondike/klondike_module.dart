import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import 'logic/klondike_engine.dart';
import 'playing_card_view.dart';

class KlondikeModule extends GameModule {
  const KlondikeModule();

  @override
  GameMeta get meta => const GameMeta(
    id: 'klondike',
    name: 'Klondike Solitaire',
    tagline: 'The classic patience game',
    description:
        'Build four foundations from Ace to King, one per suit. Move cards '
        'between the seven columns in alternating colours, counting down. '
        'Tap a card to send it to the best spot, or drag it where you want.',
    category: GameCategory.cards,
    icon: Icons.style_rounded,
    accent: Color(0xFF2F6E5B),
    difficulties: [Difficulty.medium],
    showTimer: true,
    scoreLabel: 'Best score',
    variants: ['Draw 1', 'Draw 3'],
    variantLabel: 'Draw',
    instructions: [
      'Tap the stock (top left) to turn over cards.',
      'Columns build down in alternating colours: a red 7 on a black 8.',
      'Only a King can go into an empty column.',
      'Foundations build up by suit from Ace to King.',
      'Tap a card to move it automatically, or drag it. Undo is unlimited.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => KlondikeSession(launch);
}

class KlondikeSession extends GameSession {
  KlondikeSession(super.launch) {
    final cur = launch.savedState?['current'];
    if (cur is Map && cur['setup'] == launch.setupKey) {
      engine = KlondikeEngine.fromJson(
        (cur['state'] as Map).cast<String, Object?>(),
      );
      if (engine?.isWon ?? false) engine = null;
    }
    engine ??= _deal();
    _hud = ValueNotifier(_hudState());
    _actions = [
      GameAction(
        id: 'undo',
        label: 'Undo',
        icon: Icons.undo_rounded,
        onPressed: undo,
        enabled: e.canUndo,
      ),
      GameAction(
        id: 'hint',
        label: 'Hint',
        icon: Icons.lightbulb_outline_rounded,
        onPressed: hint,
      ),
    ];
  }

  KlondikeEngine? engine;
  KlondikeEngine get e => engine!;
  late final ValueNotifier<HudState> _hud;
  late final List<GameAction> _actions;
  Timer? _auto;
  bool _finished = false;

  final ValueNotifier<int> revision = ValueNotifier(0);

  /// Card ids to highlight for a hint, and the pile they should go to.
  final ValueNotifier<(Set<int>, PileRef?)?> hintMove = ValueNotifier(null);

  /// Ids moved by the latest action (drawn on top while they animate).
  Set<int> lastMoved = {};

  KlondikeEngine _deal() => KlondikeEngine.deal(
    drawCount: launch.variant == 1 ? 3 : 1,
    seed: math.Random().nextInt(1 << 31),
  );

  @override
  ValueListenable<HudState> get hud => _hud;
  @override
  List<GameAction> get actions => _actions;

  HudState _hudState() => HudState(
    title: 'Score ${e.score}',
    detail: '${e.moves} moves  ·  Draw ${e.drawCount}',
  );

  void _refresh() {
    _hud.value = _hudState();
    _actions[0].enabled.value = e.canUndo;
    revision.value++;
  }

  void _haptic(Future<void> Function() f) {
    launch.feel(f);
  }

  void _after(Set<int> moved) {
    lastMoved = moved;
    hintMove.value = null;
    _refresh();
    if (e.isWon) {
      _win();
      return;
    }
    emit(SaveRequested(_save()));
    if (e.canAutoComplete) _runAuto();
  }

  void _win() {
    if (_finished) return;
    _finished = true;
    _auto?.cancel();
    _haptic(HapticFeedback.heavyImpact);
    emit(ScoreUpdated(e.score));
    emit(SaveRequested(_save(includeCurrent: false)));
    emit(
      GameCompleted(
        won: true,
        score: e.score,
        title: 'Solved!',
        message: 'Score ${e.score}  ·  ${e.moves} moves',
      ),
    );
  }

  void _runAuto() {
    _auto?.cancel();
    _auto = Timer.periodic(const Duration(milliseconds: 110), (t) {
      if (isPaused) return;
      final m = e.nextAutoMove();
      if (m == null) {
        t.cancel();
        return;
      }
      final id = e.pile(m.from).last.card.id;
      e.move(m);
      _haptic(HapticFeedback.selectionClick);
      lastMoved = {id};
      _refresh();
      if (e.isWon) {
        t.cancel();
        // Let the last card land before the victory screen.
        Timer(const Duration(milliseconds: 380), _win);
      }
    });
  }

  bool get _locked => isPaused || _finished || (_auto?.isActive ?? false);

  void tapStock() {
    if (_locked) return;
    final before = e.stock.length;
    if (!e.draw()) return;
    _haptic(HapticFeedback.selectionClick);
    final moved = before == 0
        ? {for (final c in e.stock) c.card.id}
        : {for (final c in e.waste.reversed.take(e.drawCount)) c.card.id};
    _after(moved);
  }

  /// Tap on a face-up card: send it (and the cards above it) somewhere useful.
  bool tapCard(PileRef from, int count) {
    if (_locked) return false;
    final to = e.autoTarget(from, count);
    if (to == null) {
      _haptic(HapticFeedback.lightImpact);
      return false;
    }
    return tryMove(KlondikeMove(from, count, to));
  }

  bool tryMove(KlondikeMove m) {
    if (_locked || !e.isLegal(m)) return false;
    final src = e.pile(m.from);
    final ids = {for (final c in src.sublist(src.length - m.count)) c.card.id};
    e.move(m);
    _haptic(
      m.to.kind == PileKind.foundation
          ? HapticFeedback.mediumImpact
          : HapticFeedback.selectionClick,
    );
    _after(ids);
    return true;
  }

  void undo() {
    if (_locked || !e.undo()) return;
    lastMoved = {};
    hintMove.value = null;
    _refresh();
    emit(SaveRequested(_save()));
  }

  void hint() {
    if (_locked) return;
    final m = e.hint();
    if (m != null) {
      final src = e.pile(m.from);
      hintMove.value = (
        {for (final c in src.sublist(src.length - m.count)) c.card.id},
        m.to,
      );
    } else if (e.stock.isNotEmpty || e.waste.isNotEmpty) {
      hintMove.value = (<int>{}, PileRef.stock);
    } else {
      emit(const GameNotice('No moves left. Try Undo, or start a new deal.'));
    }
  }

  @override
  void restart() {
    _auto?.cancel();
    _finished = false;
    engine = _deal();
    lastMoved = {};
    hintMove.value = null;
    _refresh();
    emit(SaveRequested(_save()));
  }

  Map<String, dynamic> _save({bool includeCurrent = true}) => {
    if (includeCurrent && !e.isWon)
      'current': {
        'difficulty': launch.difficulty.name,
        'setup': launch.setupKey,
        'state': e.toJson(),
      },
  };

  @override
  Map<String, dynamic>? saveState() => _save();

  @override
  Widget buildView(BuildContext context) => _KlondikeView(session: this);

  @override
  void dispose() {
    _auto?.cancel();
    _hud.dispose();
    revision.dispose();
    hintMove.dispose();
    super.dispose();
  }
}

// ---------------------------------------------------------------- view

class _Layout {
  _Layout(Size size, KlondikeEngine e) {
    final w = size.width, h = size.height;
    gap = (w * 0.018).clamp(4.0, 12.0);
    final byW = (w - gap * 8) / 7;
    final byH = (h - gap * 3) / (1.4 * 4.4);
    cardW = math.min(byW, byH).clamp(24.0, 120.0);
    cardH = cardW * 1.4;
    left = (w - (cardW * 7 + gap * 6)) / 2;
    top = gap;
    tabTop = top + cardH + gap * 1.6;
    maxBottom = h - gap;
    for (var c = 0; c < 7; c++) {
      final col = e.tableau[c];
      final down = col.where((x) => !x.faceUp).length;
      final upCount = col.length - down;
      var fd = cardH * 0.16, fu = cardH * 0.3;
      final need = down * fd + math.max(0, upCount - 1) * fu + cardH;
      final avail = maxBottom - tabTop;
      if (need > avail && upCount > 1) {
        fu = math.max(
          cardH * 0.12,
          (avail - cardH - down * fd) / (upCount - 1),
        );
        if (down * fd + (upCount - 1) * fu + cardH > avail) {
          fd = cardH * 0.08;
        }
      }
      faceDownStep[c] = fd;
      faceUpStep[c] = fu;
    }
  }

  late final double gap, cardW, cardH, left, top, tabTop, maxBottom;
  final faceDownStep = List.filled(7, 0.0);
  final faceUpStep = List.filled(7, 0.0);

  double colX(int c) => left + c * (cardW + gap);
  Rect slot(int c, double y) => Rect.fromLTWH(colX(c), y, cardW, cardH);
  Rect get stock => slot(0, top);
  Rect get wasteBase => slot(1, top);
  Rect foundation(int i) => slot(3 + i, top);
  Rect tableauColumn(int c) =>
      Rect.fromLTRB(colX(c), tabTop, colX(c) + cardW, maxBottom);
}

class _KlondikeView extends StatefulWidget {
  const _KlondikeView({required this.session});
  final KlondikeSession session;
  @override
  State<_KlondikeView> createState() => _KlondikeViewState();
}

class _Drag {
  _Drag(this.from, this.count, this.ids, this.anchor);
  final PileRef from;
  final int count;
  final List<int> ids;
  final Offset anchor; // pointer position at drag start
  Offset delta = Offset.zero;
}

class _KlondikeViewState extends State<_KlondikeView> {
  KlondikeSession get s => widget.session;
  _Drag? _drag;

  /// Every card's rect, z-order and pile, computed from the engine state.
  ({
    Map<int, Rect> rects,
    List<int> order,
    Map<int, (PileRef, int)> where,
    Map<int, bool> up,
  })
  _place(_Layout l) {
    final e = s.e;
    final rects = <int, Rect>{};
    final order = <int>[];
    final where = <int, (PileRef, int)>{};
    final up = <int, bool>{};
    void put(PileCard c, Rect r, PileRef p, int index) {
      rects[c.card.id] = r;
      order.add(c.card.id);
      where[c.card.id] = (p, index);
      up[c.card.id] = c.faceUp;
    }

    for (var i = 0; i < e.stock.length; i++) {
      put(e.stock[i], l.stock, PileRef.stock, i);
    }
    final fanFrom = math.max(0, e.waste.length - e.drawCount);
    for (var i = 0; i < e.waste.length; i++) {
      final k = math.max(0, i - fanFrom);
      put(
        e.waste[i],
        l.wasteBase.translate(k * l.cardW * 0.24, 0),
        PileRef.waste,
        i,
      );
    }
    for (var f = 0; f < 4; f++) {
      for (var i = 0; i < e.foundations[f].length; i++) {
        put(
          e.foundations[f][i],
          l.foundation(f),
          PileRef(PileKind.foundation, f),
          i,
        );
      }
    }
    for (var c = 0; c < 7; c++) {
      var y = l.tabTop;
      final col = e.tableau[c];
      for (var i = 0; i < col.length; i++) {
        put(col[i], l.slot(c, y), PileRef(PileKind.tableau, c), i);
        y += col[i].faceUp ? l.faceUpStep[c] : l.faceDownStep[c];
      }
    }
    // Cards that just moved fly on top of everything else.
    final moved = s.lastMoved;
    raiseMoved(order, moved);
    return (rects: rects, order: order, where: where, up: up);
  }

  /// Top-most card under [p] that can be picked up, with its pile and count.
  (PileRef, int)? _pick(
    Offset p,
    Map<int, Rect> rects,
    List<int> order,
    Map<int, (PileRef, int)> where,
    Map<int, bool> up,
  ) {
    for (final id in order.reversed) {
      if (!rects[id]!.contains(p)) continue;
      final (pile, index) = where[id]!;
      if (pile.kind == PileKind.stock) return (pile, 0);
      if (!up[id]!) return null;
      final count = s.e.pile(pile).length - index;
      return s.e.canPick(pile, count) ? (pile, count) : null;
    }
    return null;
  }

  PileRef? _dropTarget(_Layout l, Rect dragged) {
    PileRef? best;
    var bestArea = 0.0;
    void consider(PileRef ref, Rect r) {
      final i = r.intersect(dragged);
      if (i.width <= 0 || i.height <= 0) return;
      final area = i.width * i.height;
      if (area > bestArea) {
        bestArea = area;
        best = ref;
      }
    }

    for (var f = 0; f < 4; f++) {
      consider(PileRef(PileKind.foundation, f), l.foundation(f));
    }
    for (var c = 0; c < 7; c++) {
      consider(PileRef(PileKind.tableau, c), l.tableauColumn(c));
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
            final l = _Layout(c.biggest, s.e);
            final p = _place(l);
            final drag = _drag;
            final hint = s.hintMove.value;
            final children = <Widget>[
              // Empty-pile outlines.
              _Slot(
                rect: l.stock,
                icon: s.e.stock.isEmpty && s.e.waste.isNotEmpty
                    ? Icons.refresh_rounded
                    : null,
                glow: hint?.$2 == PileRef.stock,
              ),
              for (var f = 0; f < 4; f++)
                _Slot(
                  rect: l.foundation(f),
                  label: 'A',
                  glow: hint?.$2 == PileRef(PileKind.foundation, f),
                ),
              for (var col = 0; col < 7; col++)
                _Slot(
                  rect: l.slot(col, l.tabTop),
                  label: 'K',
                  glow:
                      hint?.$2 == PileRef(PileKind.tableau, col) &&
                      s.e.tableau[col].isEmpty,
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
              final targetGlow =
                  hint != null &&
                  hint.$2 != null &&
                  hint.$2!.kind == PileKind.tableau &&
                  s.e.tableau[hint.$2!.index].isNotEmpty &&
                  s.e.tableau[hint.$2!.index].last.card.id == id;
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
                      if (pile.kind == PileKind.stock) {
                        s.tapStock();
                        return;
                      }
                      if (!p.up[id]!) return;
                      final n = s.e.pile(pile).length - index;
                      if (s.e.canPick(pile, n)) s.tapCard(pile, n);
                    },
                    child: PlayingCardView(
                      card: PlayingCard(id ~/ 13, id % 13 + 1),
                      faceUp: p.up[id]!,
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
                final hit = _pick(
                  d.localPosition,
                  p.rects,
                  p.order,
                  p.where,
                  p.up,
                );
                if (l.stock.contains(d.localPosition) &&
                    (hit == null || hit.$1.kind == PileKind.stock)) {
                  s.tapStock();
                  return;
                }
                if (hit != null && hit.$1.kind != PileKind.stock) {
                  s.tapCard(hit.$1, hit.$2);
                }
              },
              onPanStart: (d) {
                final hit = _pick(
                  d.localPosition,
                  p.rects,
                  p.order,
                  p.where,
                  p.up,
                );
                if (hit == null ||
                    hit.$1.kind == PileKind.stock ||
                    s.isPaused) {
                  return;
                }
                final pile = s.e.pile(hit.$1);
                final ids = [
                  for (final c in pile.sublist(pile.length - hit.$2)) c.card.id,
                ];
                setState(
                  () => _drag = _Drag(hit.$1, hit.$2, ids, d.localPosition),
                );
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
                    !s.tryMove(KlondikeMove(dr.from, dr.count, target))) {
                  s.lastMoved = dr.ids
                      .toSet(); // keep them on top while they slide back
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
  const _Slot({required this.rect, this.label, this.icon, this.glow = false});
  final Rect rect;
  final String? label;
  final IconData? icon;
  final bool glow;

  @override
  Widget build(BuildContext context) => Positioned.fromRect(
    rect: rect,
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
        child: icon != null
            ? Icon(icon, color: AppColors.textMuted, size: rect.width * 0.4)
            : Text(
                label ?? '',
                style: TextStyle(
                  color: AppColors.textMuted.withValues(alpha: 0.5),
                  fontSize: rect.width * 0.32,
                  fontWeight: FontWeight.w700,
                ),
              ),
      ),
    ),
  );
}
