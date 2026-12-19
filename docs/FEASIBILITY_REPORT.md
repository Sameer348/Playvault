# Offline Games Platform: Feasibility Report & Implementation Plan

Date: 2026-12-18 · Status: Phase 1 (inspection) and Phase 2 (architecture decision) done. Nothing built yet.

---

## 1. Environment inspection (Phase 1)

| Tool | Found | Notes |
|---|---|---|
| Flutter | 3.47.0 stable | OK |
| Dart | 3.13.0 | OK |
| **Godot** | **Not installed** | No `Godot.app`, no `godot` on PATH, no Homebrew cask. Export templates are missing too. |
| Unity | 6000.3.30f1 (Unity 6.3) via Hub | Installed. Not needed for v1. |
| Xcode | 27.0 (27A266a) | OK |
| Swift | 6.4 | OK |
| Java (system) | 1.8.0_511 (Oracle applet plugin) | Too old for Gradle, but Flutter uses Android Studio's bundled JBR (OpenJDK 25.0.2), so this is fine. |
| Android SDK | platforms 34–37, build-tools 36.0.0, NDK 27.2 / 28.2 | OK. `ANDROID_HOME` is unset, but Flutter finds the SDK anyway. |
| Devices | iPhone (wireless, iOS 26.7.3) | No Android device or emulator connected. |
| **Disk** | **4.0 GB free** of 228 GB | **Blocker risk.** One iOS release build plus an Android AAB needs about 3–6 GB of DerivedData and Gradle cache. Godot's editor and export templates add about 1.5 GB more. |

Existing workspace: 20+ Flutter game projects (`arrow_escape_puzzle`, `prism_pour` water sort, `slither_out`, `fluffy_merge` on Flame 1.38, and others). They already use `shared_preferences` and Flame, so a pure-Flutter stack builds on proven code and know-how. **No existing files will be touched.** The new project goes in `offline_games_platform/`. (Note: `arrow_flow/` currently shows as deleted in git's working tree. I left it untouched.)

---

## 2. Flutter + Godot integration research (Phase 2)

### Android: official, with real limitations
- The Godot Android library (`org.godotengine:godot` AAR on Maven Central, used through `GodotFragment`, `GodotActivity` or `GodotHost`) is officially documented (docs 4.4 → 4.8).
- Godot docs: **"Only a single instance of the Godot Engine is supported per Android process."**
- Godot docs: **"Automatic resizing / orientation configuration events are not supported and may cause a crash."** The suggested workaround is to lock orientation. That directly conflicts with your requirement to rotate mid-game without losing progress.
- The docs don't say whether you can restart the engine after exiting it. In a games hub, users open and close games all the time, so the engine would have to stay alive in a separate process or a separate Activity.

### iOS: no official embedding
- Official Godot docs have no way to embed Godot inside an existing iOS app view.
- **LibGodot** (Migeran, third-party, not merged upstream as far as the sources show) embeds on Apple platforms through a SwiftUI sample. Limits: **the iOS Simulator isn't supported**, there are no releases, there are open issues, and only one instance per process is allowed.
- SwiftGodotKit is also third-party, Apple-only and experimental.

### Flutter wrappers
- `libgodot` on pub.dev: v0.0.1, macOS only.
- `flutter_godot` on pub.dev: v0.0.3, maturity unverified.
- Neither is production-ready for an App Store or Play release.

### Verdict on Flutter + Godot
Possible, but **high risk** for a store release:
1. On iOS it depends on an unofficial fork, and you can't test it on the Simulator.
2. Orientation changes are documented as crash-prone on Android, and your spec needs them.
3. One engine instance per process makes "open game, exit, open another game" fragile.
4. You'd maintain three bridges (Dart ⇄ Kotlin ⇄ Godot and Dart ⇄ Swift ⇄ Godot), and every game would need testing on both.
5. App size grows by about 30–60 MB for the Godot runtime and its templates.
6. Godot isn't even installed yet, and there are only 4 GB free.

Your brief itself says: *"If a proposed integration is unstable, recommend a more reliable architecture rather than generating broken code."* That applies here.

### Unity
Unity 6.3 is installed, but it isn't justified for v1. It would add 50–100 MB+ and its own embedding problems (flutter_unity_widget is community-maintained). It stays reserved for possible future 3D games behind the same `GameModule` interface described below.

---

## 3. Recommended architecture

**Flutter app shell + Flame engine (pure Dart) for the games, with one codebase for iOS and Android.**

Why this fits all 54 games: every game in the list is 2D: board, cards, grid puzzles and simple arcade. Flutter's `CustomPainter` handles turn-based games (chess, solitaire, sudoku) cleanly. Flame (already used in `fluffy_merge`) handles real-time games (snake, pong, brick breaker, runner, bubble shooter) with a game loop, collisions and sprites at 60 FPS.

| Requirement | Flutter + Flame | Flutter + embedded Godot |
|---|---|---|
| iOS + Android stability | High (one runtime) | Low on iOS (unofficial) |
| Rotate without losing state | Built in (state lives in Dart) | Crash risk on Android (documented) |
| Open/close many games | Just widgets; disposed on exit | One engine per process |
| App size | ~25–35 MB | +30–60 MB |
| Shared code | ~98% | Lower (native bridges per OS) |
| Simulator testing | Yes | Not on iOS |
| Offline / no tracking | Easy to audit (few deps) | Godot plus plugins to audit |

Swift and Kotlin native code stays minimal and isolated: orientation, haptics, lifecycle and safe areas through platform channels only where Flutter falls short.

### Keeping the "engine-agnostic" door open
Every game implements one Dart interface, so a Godot- or Unity-backed game can be added later without touching the shell:

```dart
abstract class GameModule {
  GameMeta get meta;                    // id, name, category, orientations, difficulties, multiplayer
  Widget build(GameSession session);    // the engine behind it is hidden
}
abstract class GameSession {            // bridge events from your spec
  void pause(); void resume(); void restart(); void exit();
  Stream<GameEvent> get events;         // score_updated, game_completed, save_game ...
  Map<String, dynamic> saveState(); void loadState(Map<String, dynamic> s);
}
```

### Project structure
```
offline_games_platform/
  lib/
    app/            router, theme tokens (emerald/gold), splash
    core/           game_registry, save_manager, audio, haptics, orientation, settings
    shared/         pause/victory/game-over overlays, score/timer HUD, buttons, dice, card widgets
    features/       home, library, details, favorites, settings
    games/
      board/        ludo/ snakes_ladders/ chess/ checkers/ ...
      sorting/      water_sort/ ball_sort/ ...
      arrow/        arrow_escape/ ...
      cards/        engine/ (deck, piles, drag) klondike/ spider/ freecell/ ...
      puzzle/       sudoku/ g2048/ minesweeper/ ...
      arcade/       snake/ pong/ brick_breaker/ ...   (Flame)
      brain/        memory_match/ math_challenge/ ...
  test/             pure-Dart rule engines (chess moves, ludo rules, solitaire, water pour)
  docs/
```
Each game has separate `logic/` (pure Dart, unit-tested, no UI) and `ui/` folders. Games load lazily through the registry (deferred imports/factories), and a game is fully disposed when you exit it.

### Data ownership (one owner, no sync conflicts)
- `shared_preferences`: settings and favorites.
- `sqflite`: scores, recently played, per-game progress and saved state (JSON blob per game id).
- The Flutter shell is the **single owner** of all saved data. Games never write storage themselves. They emit `save_game` and the shell persists it.

### Privacy
Allowed dependencies: `flame`, `shared_preferences`, `sqflite`, `path_provider`, `audioplayers` (local assets only), `go_router`, `intl`. No firebase, ads, analytics or ATT. Android `INTERNET` permission is removed from the release manifest. I'll do an airplane-mode test and a `PrivacyInfo.xcprivacy` audit before making any "no data collected" claim.

---

## 4. Phased plan

| Phase | Deliverable | Test gate |
|---|---|---|
| 3. Prototype | Shell (splash, home, library grid 2/3–5 cols), registry, GameSession bridge, **1 game (Water Sort)**, pause/resume/score/exit, rotation keeping state | `flutter analyze` clean; runs on the iPhone; Android emulator |
| 4. UI | All screens in the emerald/gold design system, portrait + landscape | Screenshots of both orientations |
| 5. First five | Ludo (2–4 players, AI), Snakes & Ladders, Water Sort, Arrow Escape, Klondike | Unit tests on each rules engine + device play |
| 6. Remaining 49 | Category by category: cards → puzzle → board → arcade → brain → sorting → arrow | Tests per category |
| 7. Polish | Audio, haptics, a11y, localization (EN + UR) | |
| 8. Testing | Unit, integration, orientation, airplane mode, privacy audit, performance | |
| 9. Release | iOS archive/TestFlight (China excluded), signed AAB, store assets, privacy policy | |

## 5. Risks / needs from you
1. **Disk space:** about 10 GB should be free before Phase 3 builds (currently 4 GB).
2. **Android device or emulator** for the Android tests (none connected right now).
3. **Architecture decision** (Flame recommended vs. a Godot prototype).
4. App name, bundle ID and App Store Connect team (later, in Phase 9).
