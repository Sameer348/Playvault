import 'game_module.dart';
import '../games/arrow/arrow_escape/arrow_escape_module.dart';
import '../games/arrow/slither_out/slither_out_module.dart';
import '../games/arcade/fluffy_merge/fluffy_merge_module.dart';
import '../games/arcade/snake_arena/snake_arena_module.dart';
import '../games/board/checkers/checkers_module.dart';
import '../games/board/chess/chess_module.dart';
import '../games/board/connect_four/connect_four_module.dart';
import '../games/board/dots_boxes/dots_boxes_module.dart';
import '../games/board/ludo/ludo_module.dart';
import '../games/brain/echo_pads/echo_pads_module.dart';
import '../games/brain/memory_match/memory_match_module.dart';
import '../games/board/mancala/mancala_module.dart';
import '../games/board/reversi/reversi_module.dart';
import '../games/board/snakes_ladders/snakes_ladders_module.dart';
import '../games/board/tic_tac_toe/tic_tac_toe_module.dart';
import '../games/cards/freecell/freecell_module.dart';
import '../games/cards/klondike/klondike_module.dart';
import '../games/cards/spider/spider_module.dart';
import '../games/puzzle/game_2048/game_2048_module.dart';
import '../games/puzzle/minesweeper/minesweeper_module.dart';
import '../games/puzzle/nonogram/nonogram_module.dart';
import '../games/puzzle/sliding_tiles/sliding_tiles_module.dart';
import '../games/puzzle/sudoku/sudoku_module.dart';
import '../games/sorting/prism_pour/prism_pour_module.dart';
import '../games/sorting/water_sort/water_sort_module.dart';
import '../games/word/hangman/hangman_module.dart';
import '../games/word/word_search/word_search_module.dart';

/// Central list of every playable game. Only real, finished games are
/// registered here — the library never shows a game that cannot be played.
/// Sessions are created on demand, so unregistered/unused games cost nothing.
class GameRegistry {
  GameRegistry(List<GameModule> modules)
    : _byId = {for (final m in modules) m.meta.id: m},
      modules = List.unmodifiable(modules);

  factory GameRegistry.standard() => GameRegistry(const [
    // Board
    LudoModule(),
    SnakesLaddersModule(),
    TicTacToeModule(),
    ConnectFourModule(),
    ReversiModule(),
    CheckersModule(),
    ChessModule(),
    DotsBoxesModule(),
    MancalaModule(),
    // Color & sort
    WaterSortModule(),
    PrismPourModule(),
    // Arrow & logic
    ArrowEscapeModule(),
    SlitherOutModule(),
    // Number & puzzle
    Game2048Module(),
    MinesweeperModule(),
    SudokuModule(),
    SlidingTilesModule(),
    NonogramModule(),
    // Cards
    KlondikeModule(),
    FreeCellModule(),
    SpiderModule(),
    // Arcade
    SnakeArenaModule(),
    FluffyMergeModule(),
    // Brain & memory
    MemoryMatchModule(),
    EchoPadsModule(),
    // Word
    WordSearchModule(),
    HangmanModule(),
  ]);

  final List<GameModule> modules;
  final Map<String, GameModule> _byId;

  GameModule? byId(String id) => _byId[id];

  List<GameModule> inCategory(GameCategory c) =>
      modules.where((m) => m.meta.category == c).toList();

  List<GameModule> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return modules;
    return modules
        .where(
          (m) =>
              m.meta.name.toLowerCase().contains(q) ||
              m.meta.category.label.toLowerCase().contains(q) ||
              m.meta.tagline.toLowerCase().contains(q),
        )
        .toList();
  }
}
