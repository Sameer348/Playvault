# Playvault – Google Play listing

## Basics
| Field | Value |
|---|---|
| App name (30 max) | `Playvault: Offline Games` |
| Package | `com.playvault.offlinegames` |
| Version | 1.0.0 (build 1) |
| Category | Games → Puzzle (or Board) |
| Tags | Puzzle, Board, Card, Word, Casual, Offline |
| Contains ads | **No** |
| In-app purchases | **No** |
| Contact email | officiallsatyammishra@gmail.com |
| Privacy policy URL | Host `privacy_policy.html` (e.g. GitHub Pages) and paste its URL |

## Short description (80 max)
```
27 offline games in one app: Ludo, Chess, Sudoku, Solitaire. No ads, no login.
```

## Full description (4000 max)
```
Playvault is a calm, private collection of 27 classic games that work completely offline. No ads, no accounts, no internet needed – just open it and play.

BOARD GAMES
• Ludo for 2 to 4 players, against the computer or with friends
• Chess with every rule and three computer levels
• Checkers, Reversi, Connect Four, Mancala, Snakes & Ladders
• Tic-Tac-Toe and Dots and Boxes – pass the phone to a friend

CARD GAMES
• Spider Solitaire, Klondike Solitaire and FreeCell
• Memory Match

PUZZLES AND BRAIN GAMES
• Sudoku, Minesweeper, Picture Logic, Sliding Tiles and 2048
• Water Sort and Prism Pour colour puzzles
• Arrow Escape and Slither Out logic puzzles

WORD GAMES
• Word Search and Balloon Words

ARCADE
• Snake Arena, Fluffy Merge and Echo Pads

MADE TO FEEL GOOD
• A clean dark design, with a light theme too
• Soft sound effects, an optional calm music loop and gentle haptics
• Continue any saved game right where you stopped
• Best scores and fastest times for every game
• Works in portrait and landscape, on phones and tablets

PRIVATE BY DESIGN
• Works 100% offline – the app does not even request internet access
• No ads, no analytics, no tracking, no accounts
• Your progress stays on your device only

Download Playvault and keep a whole games cabinet in your pocket – even on a plane.
```

## Graphics (in this folder)
| Asset | File | Size |
|---|---|---|
| App icon | `icon_512.png` | 512×512 PNG |
| Feature graphic | `feature_graphic_1024x500.png` | 1024×500 PNG |
| Phone screenshots | `screenshots/01…08_*.png` | 1080×1920 PNG (8) |

## Data safety form
- Does your app collect or share any of the required user data types? → **No**
- Is all user data encrypted in transit? → Not applicable (no data leaves the device)
- Account deletion → Not applicable (no accounts)
- Result shown on Play: **"No data collected" / "No data shared"**

Audit behind these answers: no network code in `lib/`, the release manifest has no `INTERNET` permission, the only runtime packages are flame, flame_forge2d, shared_preferences and audioplayers (none of which collect data), and Android backup is turned off.

## Content rating (IARC questionnaire)
- Category: Game
- Violence, fear, sexuality, language, drugs: **None**
- Gambling / simulated gambling: **No** (dice games use no betting or currency)
- User interaction / chat / sharing location: **No**
- Purchases: **No**
- Expected rating: **Everyone / PEGI 3**

## Target audience
- Recommended: 13+ (or "All ages" only if you are ready to meet Families policy). The app has no ads and collects nothing, so it is low risk either way.

## Release steps
1. Play Console → Create app → name "Playvault: Offline Games", Game, Free.
2. Fill App content: privacy policy URL, ads = No, data safety (above), content rating, target audience.
3. Store listing: paste texts, upload icon, feature graphic and screenshots.
4. Production (or Internal testing) → upload `app-release.aab`.
5. Countries: choose all you want (exclude any you do not target).
