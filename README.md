<p align="center">
  <img src="store/google_play/icon_512.png" width="120" alt="Playvault icon">
</p>

<h1 align="center">Playvault: Offline Games</h1>

<p align="center">
  27 classic games in one app – Ludo, Chess, Sudoku, Solitaire and more.<br>
  No ads, no login, no internet.
</p>

<p align="center">
  <a href="https://github.com/Sameer348/Playvault/releases/latest"><b>⬇ Download APK</b></a>
</p>

<p align="center">
  <img src="store/google_play/feature_graphic_1024x500.png" width="720" alt="Playvault feature graphic">
</p>

## About

Playvault is a calm, private collection of 27 classic games that work completely offline. No ads, no accounts, no internet needed – just open it and play.

| | |
|---|---|
| Package | `com.playvault.offlinegames` |
| Version | 1.0.0 (build 1) |
| Platforms | Android, iOS |
| Built with | Flutter + Flame |
| Store category | Games → Puzzle (secondary: Board) |
| Tags | Puzzle, Board, Card, Word, Casual, Offline |
| Content rating | Everyone / PEGI 3 |
| Ads / In-app purchases | None / None |
| Data collected | None |

## Games by category

**Board games**
- Ludo for 2 to 4 players, against the computer or with friends
- Chess with every rule and three computer levels
- Checkers, Reversi, Connect Four, Mancala, Snakes & Ladders
- Tic-Tac-Toe and Dots and Boxes – pass the phone to a friend

**Card games**
- Spider Solitaire, Klondike Solitaire and FreeCell
- Memory Match

**Puzzles and brain games**
- Sudoku, Minesweeper, Picture Logic, Sliding Tiles and 2048
- Water Sort and Prism Pour colour puzzles
- Arrow Escape and Slither Out logic puzzles

**Word games**
- Word Search and Balloon Words

**Arcade**
- Snake Arena, Fluffy Merge and Echo Pads

## Features

- Clean dark design, with a light theme too
- Soft sound effects, an optional calm music loop and gentle haptics
- Continue any saved game right where you stopped
- Best scores and fastest times for every game
- Portrait and landscape, phones and tablets

## Privacy

- Works 100% offline – the Android app does not even request the `INTERNET` permission
- No ads, no analytics, no tracking, no accounts
- Progress stays on the device only

Full texts: [Privacy Policy](store/google_play/privacy_policy.html) · [Terms of Service](store/google_play/terms_of_service.html)

## Screenshots

<p>
  <img src="store/google_play/screenshots/01_home.png" width="200">
  <img src="store/google_play/screenshots/02_ludo.png" width="200">
  <img src="store/google_play/screenshots/03_chess.png" width="200">
  <img src="store/google_play/screenshots/04_water.png" width="200">
</p>
<p>
  <img src="store/google_play/screenshots/05_library.png" width="200">
  <img src="store/google_play/screenshots/06_spider.png" width="200">
  <img src="store/google_play/screenshots/07_details.png" width="200">
  <img src="store/google_play/screenshots/08_settings.png" width="200">
</p>

## Download

The signed release APK (for installing directly on a phone) and the AAB (for Google Play) are attached to the [latest release](https://github.com/Sameer348/Playvault/releases/latest).

## Project layout

```
lib/
  app/        app shell, splash, theme
  core/       game registry, module contract, audio, local storage
  features/   home, library, favorites, details, settings, legal pages
  games/      every game, grouped by category (arcade, board, brain, cards, …)
  shared/     shared widgets
store/google_play/   Play listing text, icon, feature graphic, screenshots, legal pages
tool/                scripts for store art, icons, audio and legal PDFs
```

## Build

```bash
flutter pub get
flutter build apk --release        # APK
flutter build appbundle --release  # AAB for Google Play
```

Release signing reads `android/key.properties` and the upload keystore. Both are kept out of this repository on purpose.

Store listing details (descriptions, data safety answers, content rating) are in [store/google_play/PLAY_STORE_LISTING.md](store/google_play/PLAY_STORE_LISTING.md).
