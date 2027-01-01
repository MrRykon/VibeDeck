<p align="center">
  <img src="assets/images/vibedeck_logo.png" alt="VibeDeck Logo" width="140" />
</p>

<h1 align="center">VibeDeck</h1>

<p align="center">
  <strong>Dark-mode neon party game hub for Android &amp; iOS — bold 2D cartoon borders, tactile bouncy physics, haptics, and instant party nights.</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.50-00F5FF?style=for-the-badge&logo=flutter&logoColor=0D0F1A" alt="Flutter 3.50" />
  <img src="https://img.shields.io/badge/Dart-3.14-00F5FF?style=for-the-badge&logo=dart&logoColor=0D0F1A" alt="Dart 3.14" />
  <img src="https://img.shields.io/badge/Android%20%26%20iOS-Ready-39FF14?style=for-the-badge" alt="Android and iOS" />
  <img src="https://img.shields.io/badge/Firebase-Spark%20RTDB-FFD166?style=for-the-badge&logo=firebase&logoColor=0D0F1A" alt="Firebase Spark RTDB" />
  <img src="https://img.shields.io/badge/AdMob-Test%20Ads%20Live-FF2E93?style=for-the-badge" alt="Google AdMob Test Ads" />
</p>

---

## 📲 Download & Test (Pre-Release)

Test **VibeDeck** on your phone before publishing to Google Play or the App Store:

- 🤖 **Android:** [Download VibeDeck for Android (.apk)](https://mrrykon.github.io/VibeDeck/VibeDeck-android.apk)
- 🍎 **iOS:** [Open & Install VibeDeck for iOS](https://mrrykon.github.io/VibeDeck/ios/)

> - **Android (7.0+):** Tap the Android link to download `VibeDeck-android.apk`, then open it to install (allow *Install unknown apps* if prompted; if Chrome's toast says *"Can't open file"*, open **Files / My Files → Downloads** and tap `VibeDeck-android.apk`).
> - **iOS (iPhone & iPad):** Tap the iOS link in **Safari** to play immediately, or tap **Share → Add to Home Screen** to install VibeDeck onto your Home Screen with its custom icon. *(Native App Store / TestFlight `.ipa` builds compile from `ios/` via `flutter build ipa` on macOS with Xcode.)*

---

## 📸 App Screenshots

| Home Hub | Dominoes Mode Selector | Live Dominoes Board | Profile & Stats |
| :---: | :---: | :---: | :---: |
| <img src="assets/screenshots/home_hub.png" alt="VibeDeck Home Hub" width="210" /> | <img src="assets/screenshots/dominoes_modes.png" alt="Dominoes Mode Selector" width="210" /> | <img src="assets/screenshots/dominoes_board.png" alt="Dominoes Board Gameplay" width="210" /> | <img src="assets/screenshots/profile_stats.png" alt="Profile and Stats Screen" width="210" /> |
| Color-coded lineup, lifetime trophy bar, quick actions & Home Banner Ad | Offline Pass & Play (1 phone) vs Online Party Room | Colored pips, glowing legal plays, drop targets & zero board ads | Name editor, 8 neon-cartoon avatars, Dominoes stats & Prompts Vault |

---

## ✨ Visual Style & Core Features

### Creative Loading Screen & Device-Linked Welcome
- **Animated Neon Loading Screen (`VibeLoadingScreen`):** Cascading toppling neon dominoes (`[6|6]`, `[5|3]`, `[4|2]`), bouncing party equalizer bars, and a gradient charge bar while checking your hardware device link.
- **Hardware Device-Linked Profile (Non-Transferable):** Profiles are strictly locked to the phone they are created on and **cannot transfer** across devices.
  - **Android:** Persists inside Google Play Services **Blockstore** (`shouldBackupToCloud = false`) paired with a Widevine DRM SHA-256 device tag (`VD-XXXX-XXXX`). Auto Backup is disabled (`allowBackup="false"`).
  - **iOS:** Persists inside the native Keychain with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`.
  - **Web / PWA:** Falls back to a dedicated persistent vault key for browser/Home-Screen testing.
- **Uninstall & Reinstall Recognition:** If you delete and reinstall VibeDeck on the same phone, the **Welcome Screen** detects your old profile and lets you either **Use Old Profile** (restoring stats & trophies + unlocking the *Comeback* badge) or **Create New Profile (Replaces Old)** (overwriting the vault so future reinstalls recognize the new profile instead).
- **Try It Anytime:** Tap **Simulate App Reinstall** inside **Profile & Stats** to preview the reinstall detection & recovery flow right away.

### Standout Party Features
- **Chess — 7 AI Levels, Cyber-Arena Table & Variants (`lib/games/chess_game.dart`):** Full 8×8 rules (castling, King-onto-Rook castling, en passant, promotions, draw detection), **zero-miss unified tap/drag + premove engine** (with thumb-wobble forgiveness), **7 progressive Neon AI levels** (`VoltPawn ~500 Elo` → **`Apex Overlord ~2450 Elo`** with iterative deepening, quiescence search, expanded opening book & endgame mop-up), **3 play variants** (`Classic`, `King of the Hill`, `Freestyle`), optional chess clocks (`∞ Untimed`, `1m Bullet`, `3+2 Blitz`, `5m Blitz`, `10+5 Rapid` with pause & increment), 3D Cyber-Arena table bezel, 5 board themes (incl. `Crimson Apex`), Live Opening/Phase Detector, Tactical Threat Radar, Momentum Combos, last-move vector beam, 8-shard capture bursts, Live SAN Move Ticker, 6 Mate-in-1 Tactics Puzzles, and offline local mastery (`vibedeck_chess_levels_v1`, never mutating online Party Room points).
- **Expanded Grand Arena Dominoes Table:** Larger neon felt tabletop painted with diamond weave, inlaid stitched border, glowing corner rivets, center domino medallion watermark, slim side seat rails, and a collapsible taunt bar (`💬`).
- **Turn-Only Pop-Up / Auto-Hide Hands:** Inactive players' and bots' domino racks stay tucked away so the table breathes bigger — hands automatically **pop up** only on that player's/bot's active turn (with a manual `🔽`/`🔼` tray toggle for human players).
- **Shrunk Placed Tiles, Shrink-Settle & Zoom Modes:** Placed dominoes smoothly taper and shrink down onto the felt (`1.24× → 1.0×` settle bounce) for extra flow and space — switch live between `🔍 AUTO`, `🔍 MINI`, and `🔍 COZY` table zoom.
- **3-Stage Neon Boss Gauntlet (`DominoBossGauntlet`):** Battle **VoltBot** → **DiscoAI** (*All-Fives*) → **KingNova** (*All-Fives + Capicúa*), each on its signature tabletop felt, earning local Gauntlet Crowns (offline, never mutates online Party Room stats).
- **Smart Hand Sorter, Live `Σ` Sum Pill, Knock-on-Pass & Hot Streaks:** Sort hands by `ORDER`, `PLAYABLE`, or `PIPS`; watch the open-end `Σ` pill glow gold on multiples of 5; trigger dual knock rings when passing; earn `🔥 HOT STREAK x3+` callouts; and pull a **`🔥 DRAW LOSER'S FORFEIT`** card right from the Round-End modal.
- **Neon Slam Puzzles (`VibePuzzlesScreen`):** 8 handcrafted Double-Six tactical brainteasers (All-Fives, Twin-Double Muggins, Lockout Block, Capicúa) with 1–3 star local mastery.
- **Session Bounties & Loser's Neon Forfeit Deck (`PartyBountiesSheet`):** Rotating game-night bounties + 14 safe 3D-flip party forfeit cards + custom local forfeits.
- **Live Rivalry Scorekeeper (`WhoGoesFirstSheet`):** In-person score tracker (`+1`/`+5`/`-1`, `Free`/`50`/`100`/`150` targets, leader crown glow) alongside Starter Picker & 2v2 Team Splitter.
- **2D Snaking Chain & Spinner Crown Aura:** Toggle live between `🐍 SNAKE` serpentine tabletop rows and `↔️ LINEAR` view, with a golden/cyan crown halo on the first placed double (*The Spinner*).
- **Capicúa (+10 Both-Ends Finish), Fan-Deal, Arcade Callouts & Move Log:** Optional Capicúa house rule, round-start fan-deal entrance, velocity-tilt flight & dual shockwave double slams, floating arcade callouts, `"1 LEFT!"` seat badges, and live `Move History` in the Suit Tracker & Round-End modal.
- **4-Sided Dominoes Tabletop (`1 Player Per Side`):** 4-player games seat **Bottom, Left, Top, and Right** around a live neon tabletop felt arena with face-down mini domino racks and glowing `TURN` halos.
- **Realistic Tile Flight & Draw Animations:** Every player and AI bot visibly **lifts, aims, curves, rotates, and slams** their domino onto the matching glowing chain end with an expanding neon slam ripple, damped shake, haptics, and upright crosswise doubles — plus animated boneyard draws, online opponent flights, and a `Normal` / `Fast` speed toggle.
- **2v2 Team Partners Mode:** Toggle **Team Cyan** (*Bottom + Top*) vs **Team Magenta** (*Left + Right*) in 4-player matches — round wins score only opposing team pips!
- **Multi-Round Race-to-Target Tournaments:** Play **1 Round**, or race to **50 / 100 / 150 Pts** with live progress and a **Match Champion** finale modal.
- **4 Live Tabletop Felt Themes:** Switch between **Midnight Grid**, **Domino Club Felt**, **Sunset Arcade**, and **Cyber Matrix** from Profile, Mode Selector, or the live board.
- **Smart Move Hints & 0–6 Suit Counter:** Tap **💡 HINT** for tactical suggestions (All-Fives, doubles, high pips) and inspect the **0–6 Suit & Pip Tracker** sheet (`x / 7` played progress bars).
- **Party Host Toolkit (`⚡ WHO GOES 1ST?`):** Bounded neon highlight sweep to randomly crown the starting player, plus a **Split 2v2 / Teams** roster generator right on the Home Hub.
- **Interactive Sample Card Flipper:** Preview real built-in and custom prompts (with **Reveal Answer** toggles for Trivia) right inside the locked game preview dialogs.
- **Solo vs Neon Bots:** Play offline against 1–3 AI opponents (`VoltBot`, `DiscoAI`, `AlienX`) on **Chill AI** or **Tactical Pro** difficulty (prefers All-Fives scoring moves).
- **Vibe Spin Wheel:** Tap **🎡 VIBE SPIN** on the Home Hub for an 8-slice neon party wheel (*Host Goes 1st*, *All-Fives Round*, *Swap Seats*, *Blitz 15s*, *Youngest Deals*, *No Mercy*, *High Double*, *Wild Pick*).
- **Optional House Rules:** Toggle **All-Fives Bonus ("Muggins")** (open ends summing to a multiple of 5 score instantly) and a **15s Blitz Turn Timer**.
- **4 Domino Tile Skins:** Equip **Classic Pearl**, **Cyber Obsidian**, **Acid Arcade**, or unlock **Royal Gold** (100+ pts or Rewarded Ad hook) with automatic high-contrast neon pips on dark faces.
- **Tabletop Vibe Taunts:** Tap quick reactions (`🔥 SLAM!`, `🧱 BLOCKED!`, `👀 SWEATING?`, `👑 TOO EASY`, `🎲 LUCKY!`) to pop animated floating cartoon speech bubbles over the board.
- **Vibe Ranks & Achievements:** Progress from *Rookie Roller* → *Neon Hustler* → *Chain Architect* → *Domino Boss* → *Vibe Legend* and collect badges (*Device Bound*, *First Win*, *3-Win Streak*, *100+ Club*, *Comeback*).

### Neon Party × 2D Cartoon Aesthetic
Thick **3px rounded cartoon borders**, crisp hard offset shadows, tactile bouncy press animations, glowing active borders, smooth page transitions (`VibePageRoute`), haptic feedback, and bounded confetti bursts on wins.

| Token | Hex | Usage |
| :--- | :--- | :--- |
| Deep Midnight Slate | `#0D0F1A` → `#15192B` | Full-screen dark gradient backdrop |
| Electric Cyan | `#00F5FF` | **Dominoes** accent, active turns, primary CTAs |
| Hot Magenta | `#FF2E93` | **Never Have I Ever**, Join by Code, offline badges |
| Acid Lime | `#39FF14` | **Charades**, playable highlights, saved-stats badges |
| Warm Gold | `#FFD166` | **Trivia**, trophy points, boneyard counter, round winners |
| Neon Orange | `#FF7A00` | **Chess** accent, AI levels & Chess Mastery |
| Coming Soon Violet | `#8B7CFF` | `+ Coming Soon` expansion slot & Custom Prompts Vault |

### Game Lineup (1 File Per Game)
Every game is self-contained inside its own file under `lib/games/`:
1. **Dominoes** (`lib/games/dominoes_game.dart`) — **Active / Playable** (Classic Double-Six, 28 tiles, 2–4 players, Pass & Play, Solo vs Neon Bots & Party Rooms)
2. **Chess** (`lib/games/chess_game.dart`) — **Active / Playable** (Cyber-Arena Chess, 7 Neon AI levels up to Apex Overlord, 3 variants, optional timers & 6 Tactics Puzzles)
3. **Charades** (`lib/games/charades_game.dart`) — **Locked** (built-in decks: *Family Fun*, *Party Chaos*, *Movie Magic*, *Speed Actions*)
4. **Never Have I Ever** (`lib/games/never_have_i_ever_game.dart`) — **Locked** (built-in decks: *Family Night*, *Party Mix*, *Spicy Hot*, *Travel Tales*)
5. **Trivia** (`lib/games/trivia_game.dart`) — **Locked** (built-in decks: *Pop Culture*, *Movies & TV*, *Science & Tech*, *Music Clash* with answers)
6. **`+ Coming Soon`** — Expansion slot ready to plug in future games cleanly

### Double-Six Dominoes Rules & Polish
- Classic 28-tile Double-Six set (sum = 168 pips): **7 tiles each for 2 players** (14 in boneyard), **5 tiles each for 3–4 players** (13 or 8 in boneyard).
- Draw from the boneyard when stuck; pass only when the boneyard is empty and no tile matches either end.
- Win by emptying your hand first (**DOMINO!**) or holding the lowest pip total on a **Blocked Board**.
- Drag-to-place **or** tap-to-snap controls onto glowing Left/Right chain targets, damped screen shake + haptic bump on placement, glowing `TURN` halo around the active player's avatar, optional pass-phone privacy curtain, and celebratory confetti round-end modal.

### Local Player Profile & Scoring Rule
- Stored locally on device via `shared_preferences` + native hardware device vault (zero login screens required).
- Editable display name, **4 selectable vibe titles**, and **8 selectable preset neon-cartoon avatars** (Cyber Fox, Disco Skull, Acid Alien, Party King, Vibe Bot, Astro Cat, Volt Ghost, DJ Nova).
- Tracks **Global Lifetime Trophy Points**, **Vibe Rank**, **Achievements**, and **Per-Game Stats** (Wins, Games Played, Total Points, Best Streak).
- **Strict Scoring Rule:** Points and stats **ONLY** save during online **Party Room** matches. Offline **Pass & Play** and **Solo vs Bots** matches never modify your profile.

### Future-Proof Decks & Custom Prompts Vault
- Built-in themed decks (*Family, Party, Spicy, Movies, Pop Culture*) are registered directly from each game file into `DeckManagerService`.
- Players can already create and delete **local custom prompts** (including optional Trivia answers) inside **Profile & Stats**, ready to shuffle in when locked games unlock.

---

## 💰 Google AdMob Status & Pre-Publish Checklist

**Is AdMob connected and working?** **Yes — wired & active with Google's official Test Ads.**
- `MobileAds.instance.initialize()` runs at launch in `lib/main.dart` using `google_mobile_ads`.
- Official Google **test** App IDs and Ad Unit IDs are configured so you can safely tap and verify real AdMob ad slots on your phone right now without violating AdMob invalid-traffic policies:
  - **Banner Ad:** Pinned strictly at the bottom of the **Home Hub** (`58dp` container providing `52dp` unclipped space for `320×50` ads — never overlaps the Dominoes board).
  - **Interstitial Ad:** Fires only at natural match-end breaks with a **3-minute cooldown & minimum 2-match spacing**.
  - **Rewarded Ad:** Ready-to-use hook inside **Profile & Stats** (*Bonus Neon Flair — `TEST ADS ACTIVE`*).

**Before publishing to Google Play / App Store**, replace the `TODO(AdMob)` test IDs with your real AdMob IDs in these 3 files:
1. `android/app/src/main/AndroidManifest.xml` (`com.google.android.gms.ads.APPLICATION_ID`)
2. `ios/Runner/Info.plist` (`GADApplicationIdentifier`)
3. `lib/services/ad_manager.dart` (Android & iOS Banner, Interstitial, and Rewarded Ad Unit IDs)

---

## 🔥 Firebase Spark-Tier Multiplayer & Auto-Cleanup

Online **Party Rooms** use **silent Anonymous Authentication** (`signInAnonymously()` at launch — zero login screens) and **Firebase Realtime Database** under `rooms/{roomCode}` (4-character uppercase alphanumeric codes `A-Z0-9`):

```json
{
  "rooms": {
    "AB12": {
      "game": "dominoes",
      "hostId": "uid_host",
      "status": "waiting | playing | finished",
      "currentTurn": "uid_host",
      "lastUpdated": 1735260000000,
      "boardEnds": { "left": 5, "right": 1 },
      "boardChain": [],
      "boneyardCount": 14,
      "players": {
        "uid_host": { "name": "NeonKing", "avatar": "party_king", "score": 0, "handCount": 7 }
      }
    }
  }
}
```

### Near-Zero Storage Auto-Cleanup
- Host registers `onDisconnect().removeValue()` on the entire `rooms/{roomCode}` node so unexpected closes wipe the room.
- Joining guests register `onDisconnect().removeValue()` on their own `players/{uid}` and `playerHands/{uid}` nodes.
- Tapping **Close Room** (or when the last player leaves) explicitly deletes the room node.
- Rooms whose `lastUpdated` timestamp is **older than 2 hours** are automatically ignored/overwritten so room codes recycle cleanly.

### Enable Live Firebase Party Rooms
1. Create a Firebase project (free Spark tier) and enable **Anonymous Authentication** & **Realtime Database**.
2. Replace these placeholder files with your real project configs (or run `flutterfire configure`):
   - `android/app/google-services.json`
   - `ios/Runner/GoogleService-Info.plist`
   - `lib/config/firebase_options.dart`
3. Uncomment the two `com.google.gms.google-services` lines in:
   - `android/settings.gradle.kts`
   - `android/app/build.gradle.kts`
4. Deploy the Spark-tier security rules and indexes (`lastUpdated`, `status`):
   ```bash
   firebase deploy --only database
   ```

---

## 🗂️ Project Architecture

```text
lib/
├── config/
│   └── firebase_options.dart        # Firebase config placeholders + isConfigured guard
├── games/
│   ├── game_definition.dart         # Shared VibeGameDefinition contract
│   ├── dominoes_game.dart           # Active: 4-sided tabletop, flight animations, 2v2, Target, Hints & Bots
│   ├── chess_game.dart              # Active: Cyber-Arena Chess, 7 AI levels, variants, radar & timers
│   ├── charades_game.dart           # Locked: Acid Lime themed prompt decks
│   ├── never_have_i_ever_game.dart  # Locked: Hot Magenta themed prompt decks
│   └── trivia_game.dart             # Locked: Warm Gold trivia decks with answers
├── models/
│   ├── party_room.dart              # Firebase RTDB room/player/chain models
│   ├── player_profile.dart          # Profile, 8 avatars, 4 titles, 4 tile skins, 4 felt themes & ranks
│   └── prompt_deck.dart             # Built-in decks & custom prompts models
├── screens/
│   ├── vibe_loading_screen.dart     # Creative cascading-dominoes & equalizer loading screen
│   ├── welcome_screen.dart          # First-time setup & reinstall profile recovery/replacement
│   ├── vibe_spin_sheet.dart         # 8-slice neon party rule spinner wheel
│   ├── party_toolkit_sheets.dart    # Who Goes 1st sweep, 2v2/Team splitter & Rivalry Scorekeeper
│   ├── party_bounties_and_forfeits_sheet.dart # Rotating session bounties & 3D-flip forfeit deck
│   ├── vibe_puzzles_screen.dart     # 8 handcrafted Neon Slam tactical domino puzzles
│   ├── home_hub_screen.dart         # Profile bar, toolkit row, sample-card previews & Banner Ad
│   ├── party_room_screen.dart       # Host/Join 4-char code lobby & Firebase setup card
│   └── profile_stats_screen.dart    # Device Link, Chess Mastery, skins, felt themes, badges & Vault
├── services/
│   ├── ad_manager.dart              # Google AdMob helper (test IDs, cooldown, reward hook)
│   ├── deck_manager_service.dart    # Built-in decks + persisted local custom prompts
│   ├── device_vault_service.dart    # Android Blockstore / iOS Keychain / Web vault bridge
│   ├── firebase_party_service.dart  # Anonymous auth, auto-cleanup, 2-hr recycling, sync
│   └── profile_storage_service.dart # Two-tier storage + Party-Room-only stats enforcement
├── theme/
│   └── vibe_theme.dart              # Midnight slate + neon tokens & VibePageRoute
├── widgets/
│   ├── ad_banner_slot.dart          # Pinned 58dp Home Hub Banner Ad container
│   ├── cartoon_widgets.dart         # CartoonCard, BouncyCartoonButton, NeonBadge, NeonAvatarBadge
│   └── neon_confetti_overlay.dart   # Bounded win-celebration confetti burst
└── main.dart                        # Boot gate coordinating Loading, Device Vault & Welcome
assets/
├── images/vibedeck_logo.png         # Custom app icon & README hero logo
└── screenshots/                     # Real app screenshots rendered from Flutter code
firebase/
└── database.rules.json              # Spark-tier RTDB rules & indexes
test/
├── chess_game_test.dart             # Chess rules, 7 AI levels, variants, pointer/drag & viewport tests
├── dominoes_engine_test.dart        # Double-Six, seats, orientation, 2v2 teams, Target, Hints & Bots
├── home_and_dominoes_widget_test.dart # 4-sided 360x780, flying tile, Welcome, Spin & Toolkit tests
├── profile_and_decks_test.dart      # Scoring rule, DeviceVault, felt themes, ranks & RTDB tests
└── swarm_mechanics_and_features_test.dart # Conservation, multi-viewport, puzzles, bounties & Capicúa tests
```

## 🛠️ Development & Verification

```bash
flutter pub get
dart format .
flutter analyze
flutter test
flutter build apk --release --no-shrink
```