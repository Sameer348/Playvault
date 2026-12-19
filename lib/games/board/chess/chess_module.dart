import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import '../shared/two_player_session.dart';
import 'logic/chess_engine.dart';

class ChessModule extends GameModule {
  const ChessModule();

  @override
  GameMeta get meta => const GameMeta(
    id: 'chess',
    name: 'Chess',
    tagline: 'The royal game, full rules',
    description:
        'Classic chess with every rule: castling, en passant, promotion, '
        'check and checkmate, stalemate, the fifty-move rule and threefold '
        'repetition. Play the computer at three strengths or a friend on '
        'the same device.',
    category: GameCategory.board,
    icon: Icons.castle_rounded,
    accent: Color(0xFF8C6B3F),
    minPlayers: 2,
    maxPlayers: 2,
    scoreLabel: 'Wins',
    instructions: [
      'White moves first. Tap a piece, then one of its marked squares.',
      'Castle by moving the king two squares towards a rook.',
      'A pawn reaching the last row becomes the piece you choose.',
      'Checkmate the king to win. Stalemate and repetition are draws.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => ChessSession(launch);
}

class ChessSession extends TwoPlayerSession<Chess> {
  ChessSession(super.launch, {int? seed}) : _rng = math.Random(seed);

  final math.Random _rng;

  /// Square of the selected piece, or -1.
  int selected = -1;

  /// Promotion moves waiting for the player's choice of piece.
  List<ChessMove>? promotion;

  @override
  Chess create() => Chess();

  @override
  Chess? decode(Map<String, Object?> json) => Chess.fromJson(json);

  @override
  Map<String, Object?> encode(Chess position) => position.toJson();

  @override
  int turnOf(Chess position) => position.turn;

  @override
  bool isOver(Chess position) => position.isOver;

  @override
  int? winnerOf(Chess position) => position.winner;

  @override
  String sideName(int side) => side == 0 ? 'White' : 'Black';

  @override
  String? statusLine() {
    final diff = p.material(0) - p.material(1);
    final lead = diff == 0
        ? 'Material even'
        : '${diff > 0 ? 'White' : 'Black'} +${diff.abs()}';
    return p.inCheck() && !p.isOver ? 'Check!  ·  $lead' : lead;
  }

  @override
  String? endMessage(int? winner) => switch (p.result) {
    ChessResult.checkmate => 'Checkmate.',
    ChessResult.stalemate => 'Stalemate: no legal move, but not in check.',
    ChessResult.fiftyMoves => 'Fifty moves without a capture or pawn move.',
    ChessResult.repetition => 'The same position came up three times.',
    ChessResult.material => 'Neither side has enough pieces to mate.',
    ChessResult.none => null,
  };

  @override
  void onPositionReplaced() {
    selected = -1;
    promotion = null;
  }

  @override
  Future<void> computerMove() async {
    final (depth, noise) = switch (launch.difficulty) {
      Difficulty.easy => (1, 0.25),
      Difficulty.medium => (2, 0.0),
      Difficulty.hard => (4, 0.0),
    };
    final m = p.bestMove(depth: depth, noise: noise, rng: _rng);
    _commit(m);
  }

  void _commit(ChessMove m) {
    selected = -1;
    promotion = null;
    final check = (p.copy(history: false)..play(m)).inCheck();
    play(() => p.play(m));
    if (check && !p.isOver) emit(const GameNotice('Check!'));
  }

  Set<int> get targets =>
      selected < 0 ? const {} : {for (final m in p.movesFrom(selected)) m.to};

  void tapSquare(int i) {
    if (!canHumanMove || promotion != null) return;
    final v = p.b[i];
    if (v != 0 && Chess.sideOf(v) == p.turn) {
      selected = selected == i ? -1 : i;
      refresh();
      return;
    }
    if (selected < 0) return;
    final moves = p.movesFrom(selected).where((m) => m.to == i).toList();
    if (moves.isEmpty) {
      selected = -1;
      refresh();
      return;
    }
    if (moves.length > 1) {
      // Four promotion choices.
      promotion = moves;
      refresh();
      return;
    }
    _commit(moves.single);
  }

  void choosePromotion(int piece) {
    final m = promotion?.where((m) => m.promo == piece).firstOrNull;
    if (m != null) _commit(m);
  }

  void cancelPromotion() {
    promotion = null;
    refresh();
  }

  @override
  Widget buildView(BuildContext context) => _Board(session: this);
}

const _glyphs = {
  king: '\u265A',
  queen: '\u265B',
  rook: '\u265C',
  bishop: '\u265D',
  knight: '\u265E',
  pawn: '\u265F',
};
const _names = {
  king: 'king',
  queen: 'queen',
  rook: 'rook',
  bishop: 'bishop',
  knight: 'knight',
  pawn: 'pawn',
};

class _Board extends StatelessWidget {
  const _Board({required this.session});
  final ChessSession session;

  static const _darkSq = Color(0xFF4F7A62);
  static const _lightSq = Color(0xFFE4DAC2);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final side = math.min(c.maxWidth, c.maxHeight) - 24;
        final cell = side / 8;
        return Center(
          child: ValueListenableBuilder<int>(
            valueListenable: session.revision,
            builder: (context, _, _) {
              final g = session.p;
              final targets = session.targets;
              final last = g.lastMove;
              final checked = g.inCheck() ? g.kingSquare(g.turn) : -1;
              return ClipRRect(
                borderRadius: BorderRadius.circular(Radii.sm),
                child: SizedBox.square(
                  dimension: side,
                  child: Stack(
                    children: [
                      for (var i = 0; i < 64; i++)
                        Positioned(
                          left: (i % 8) * cell,
                          top: (i ~/ 8) * cell,
                          width: cell,
                          height: cell,
                          child: Semantics(
                            button: true,
                            label: _label(g, i, targets),
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => session.tapSquare(i),
                              child: ExcludeSemantics(
                                child: _Square(
                                  index: i,
                                  cell: cell,
                                  base: (i ~/ 8 + i % 8).isEven
                                      ? _lightSq
                                      : _darkSq,
                                  lastMove:
                                      last != null &&
                                      (last.from == i || last.to == i),
                                  selected: session.selected == i,
                                  checked: checked == i,
                                  target: targets.contains(i),
                                  occupied: g.b[i] != 0,
                                  piece: g.b[i],
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (session.promotion != null)
                        Positioned.fill(
                          child: _PromotionPicker(
                            white: g.turn == 0,
                            cell: cell,
                            onPick: session.choosePromotion,
                            onCancel: session.cancelPromotion,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  String _label(Chess g, int i, Set<int> targets) {
    final name = ChessMove.sq(i);
    final v = g.b[i];
    final piece = v == 0
        ? 'empty'
        : '${v > 0 ? 'white' : 'black'} ${_names[v.abs()]}';
    return targets.contains(i) ? '$name, $piece, move here' : '$name, $piece';
  }
}

class _Square extends StatelessWidget {
  const _Square({
    required this.index,
    required this.cell,
    required this.base,
    required this.lastMove,
    required this.selected,
    required this.checked,
    required this.target,
    required this.occupied,
    required this.piece,
  });
  final int index;
  final double cell;
  final Color base;
  final bool lastMove;
  final bool selected;
  final bool checked;
  final bool target;
  final bool occupied;
  final int piece;

  @override
  Widget build(BuildContext context) {
    var colour = base;
    if (lastMove) colour = Color.lerp(colour, AppColors.gold, 0.35)!;
    if (selected) colour = Color.lerp(colour, AppColors.emerald, 0.55)!;
    if (checked) colour = Color.lerp(colour, AppColors.error, 0.6)!;
    final file = index % 8, rank = index ~/ 8;
    final coordColour = base.computeLuminance() > 0.4
        ? const Color(0xFF4F7A62)
        : const Color(0xFFE4DAC2);
    return Container(
      color: colour,
      child: Stack(
        children: [
          if (file == 0)
            Positioned(
              left: 2,
              top: 1,
              child: Text(
                '${8 - rank}',
                style: TextStyle(
                  fontSize: cell * 0.18,
                  color: coordColour,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          if (rank == 7)
            Positioned(
              right: 2,
              bottom: 0,
              child: Text(
                String.fromCharCode(97 + file),
                style: TextStyle(
                  fontSize: cell * 0.18,
                  color: coordColour,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          if (piece != 0)
            Center(
              child: _PieceGlyph(piece: piece, size: cell * 0.78),
            ),
          if (target)
            Center(
              child: occupied
                  ? Container(
                      width: cell * 0.92,
                      height: cell * 0.92,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.black.withValues(alpha: 0.3),
                          width: cell * 0.07,
                        ),
                      ),
                    )
                  : Container(
                      width: cell * 0.28,
                      height: cell * 0.28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withValues(alpha: 0.25),
                      ),
                    ),
            ),
        ],
      ),
    );
  }
}

/// Solid chess glyph with an outline, coloured per side. The text
/// variation selector keeps the pawn from turning into an emoji.
class _PieceGlyph extends StatelessWidget {
  const _PieceGlyph({required this.piece, required this.size});
  final int piece;
  final double size;

  @override
  Widget build(BuildContext context) {
    final white = piece > 0;
    if (piece.abs() == pawn) {
      // The pawn glyph is drawn as an emoji on iOS whatever the variation
      // selector says, so the pawn is painted by hand instead.
      return SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _PawnPainter(white)),
      );
    }
    final glyph = '${_glyphs[piece.abs()]}\uFE0E';
    final style = TextStyle(fontSize: size, height: 1);
    return Stack(
      alignment: Alignment.center,
      children: [
        Text(
          glyph,
          style: style.copyWith(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = size * 0.07
              ..strokeJoin = StrokeJoin.round
              ..color = white
                  ? const Color(0xFF26352D)
                  : const Color(0xFFE4DAC2),
          ),
        ),
        Text(
          glyph,
          style: style.copyWith(
            color: white ? const Color(0xFFFFFBF2) : const Color(0xFF1A1F1C),
          ),
        ),
      ],
    );
  }
}

class _PawnPainter extends CustomPainter {
  _PawnPainter(this.white);
  final bool white;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final shape = Path()
      // Head.
      ..addOval(
        Rect.fromCircle(center: Offset(w * 0.5, h * 0.3), radius: w * 0.13),
      )
      // Collar.
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(w * 0.33, h * 0.44, w * 0.67, h * 0.51),
          Radius.circular(w * 0.03),
        ),
      )
      // Body flaring to the base.
      ..moveTo(w * 0.41, h * 0.5)
      ..quadraticBezierTo(w * 0.4, h * 0.68, w * 0.28, h * 0.8)
      ..lineTo(w * 0.72, h * 0.8)
      ..quadraticBezierTo(w * 0.6, h * 0.68, w * 0.59, h * 0.5)
      ..close()
      // Base.
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(w * 0.22, h * 0.79, w * 0.78, h * 0.89),
          Radius.circular(w * 0.04),
        ),
      );
    canvas.drawPath(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.07
        ..strokeJoin = StrokeJoin.round
        ..color = white ? const Color(0xFF26352D) : const Color(0xFFE4DAC2),
    );
    canvas.drawPath(
      shape,
      Paint()
        ..color = white ? const Color(0xFFFFFBF2) : const Color(0xFF1A1F1C),
    );
  }

  @override
  bool shouldRepaint(covariant _PawnPainter old) => old.white != white;
}

class _PromotionPicker extends StatelessWidget {
  const _PromotionPicker({
    required this.white,
    required this.cell,
    required this.onPick,
    required this.onCancel,
  });
  final bool white;
  final double cell;
  final void Function(int) onPick;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final size = math.max(cell * 1.1, 48.0);
    return GestureDetector(
      onTap: onCancel,
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.55),
        child: Center(
          child: Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Promote to',
                  style: TextStyle(color: AppColors.text, fontSize: 16),
                ),
                const SizedBox(height: Space.sm),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final t in const [queen, rook, bishop, knight])
                      Semantics(
                        button: true,
                        label: 'Promote to ${_names[t]}',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(Radii.sm),
                          onTap: () => onPick(t),
                          child: SizedBox.square(
                            dimension: size,
                            child: Center(
                              child: ExcludeSemantics(
                                child: _PieceGlyph(
                                  piece: white ? t : -t,
                                  size: size * 0.75,
                                ),
                              ),
                            ),
                          ),
                        ),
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
