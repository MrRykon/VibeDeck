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

## 📲 Download & Test Pre-Release Build (Before Store Publishing)

Try **VibeDeck v1.0.1-beta.2** directly on your Android phone before publishing to Google Play or the App Store:

> **What's fixed in `v1.0.1-beta.2`:** Disabled R8 JNI obfuscation so `shared_preferences_android` & Firebase plugin lookups work properly on launch, hardened startup so the UI opens immediately even offline, and served APKs via GitHub Pages with the proper `application/vnd.android.package-archive` header so Android Chrome launches the installer directly.

<p align="center">
  <a href="https://mrrykon.github.io/VibeDeck/VibeDeck-v1.0.1-beta.2-arm64-v8a.apk">
    <img src="https://img.shields.io/badge/%E2%AC%87%EF%B8%8F%20Download%20Test%20APK%20(arm64)-v1.0.1--beta.2%20(27.6%20MB)-00F5FF?style=for-the-badge" alt="Download VibeDeck Test APK (arm64-v8a)" />
  </a>
</p>

- **Installer Portal (Recommended on Mobile):** https://mrrykon.github.io/VibeDeck/
- **Direct APK — Android Phones (`arm64-v8a`, 27.6 MB):** https://mrrykon.github.io/VibeDeck/VibeDeck-v1.0.1-beta.2-arm64-v8a.apk
- **Direct APK — Universal (all ABIs + emulators, 60.7 MB):** https://mrrykon.github.io/VibeDeck/VibeDeck-v1.0.1-beta.2.apk
- **Release Notes Page:** https://github.com/MrRykon/VibeDeck/releases/tag/v1.0.1-beta.2
- *Raw GitHub Fallbacks:* [arm64-v8a](https://github.com/MrRykon/VibeDeck/raw/apk-releases/VibeDeck-v1.0.1-beta.2-arm64-v8a.apk) • [Universal](https://github.com/MrRykon/VibeDeck/raw/apk-releases/VibeDeck-v1.0.1-beta.2.apk)

| Build | File Size | SHA-256 |
| :--- | :--- | :--- |
| **`arm64-v8a` (recommended phone build)** | `27.6 MB` (`27,560,449` bytes) | `577f6f034f6616a1b98850394a7ff31fa81f447eaba83caa54981533d564307a` |
| **Universal APK (all Android devices)** | `60.7 MB` (`60,729,575` bytes) | `c7651cf7b9ea02cb7ea62472dc72ab9341377181a150e0f4a32eccf59a2b1563` |

| Field | Details |
| :--- | :--- |
| **Version** | `v1.0.1-beta.2` (`versionCode 7000` arm64 / `5000` universal) |
| **Platform** | Android 7.0+ (API 24+) |
| **Signing** | Debug-signed pre-publish test build (upgrades cleanly over `beta.1`) |

### Quick Install on Android
1. Open the **Installer Portal** or tap the **Download Test APK** button above on your Android phone.
2. Tap the downloaded `VibeDeck-v1.0.1-beta.2-arm64-v8a.apk` (if Chrome's popup ever says *"Can't open file"*, open your phone's **Files / My Files → Downloads** folder and tap the APK from there).
3. If prompted, enable **Install unknown apps** for your browser or Files app.
4. Launch **VibeDeck** from your home screen!

> **What works out of the box in this test APK:**
> - ✅ **Offline Pass & Play Double-Six Dominoes** (2–4 players, drag-to-place & tap-to-snap, screen shake, haptics, pass-phone privacy curtain, confetti round-end modal)
> - ✅ **Local Player Profile** (no login required, editable display name, 8 preset neon-cartoon avatars, global trophy points & per-game stats)
> - ✅ **Decks & Custom Prompts Vault** (built-in themed decks + add/delete your own saved local prompts)
> - ✅ **Live Google AdMob Test Ads** (pinned bottom `320×50` Banner Ad on Home Hub, cooldown-gated match-break Interstitial Ads, and Rewarded Ad test hook inside Profile & Stats)
> - ⏳ **Online Party Rooms:** UI & Firebase Spark-tier architecture are fully wired; plug in your `google-services.json` and `GoogleService-Info.plist` (steps below) to activate live multiplayer!
> - 🍎 **iOS Builds:** Compile with `flutter build ipa` on macOS with Xcode for TestFlight / App Store distribution.

---

## 📸 App Screenshots

| Home Hub | Dominoes Mode Selector | Live Dominoes Board | Profile & Stats |
| :---: | :---: | :---: | :---: |
| <img src="assets/screenshots/home_hub.png" alt="VibeDeck Home Hub" width="210" /> | <img src="assets/screenshots/dominoes_modes.png" alt="Dominoes Mode Selector" width="210" /> | <img src="assets/screenshots/dominoes_board.png" alt="Dominoes Board Gameplay" width="210" /> | <img src="assets/screenshots/profile_stats.png" alt="Profile and Stats Screen" width="210" /> |
| Color-coded lineup, lifetime trophy bar, quick actions & Home Banner Ad | Offline Pass & Play (1 phone) vs Online Party Room | Colored pips, glowing legal plays, drop targets & zero board ads | Name editor, 8 neon-cartoon avatars, Dominoes stats & Prompts Vault |

---

## ✨ Visual Style & Core Features

### Neon Party × 2D Cartoon Aesthetic
Thick **3px rounded cartoon borders**, crisp hard offset shadows, tactile bouncy press animations, glowing active borders, smooth page transitions (`VibePageRoute`), haptic feedback, and bounded confetti bursts on wins.

| Token | Hex | Usage |
| :--- | :--- | :--- |
| Deep Midnight Slate | `#0D0F1A` → `#15192B` | Full-screen dark gradient backdrop |
| Electric Cyan | `#00F5FF` | **Dominoes** accent, active turns, primary CTAs |
| Hot Magenta | `#FF2E93` | **Never Have I Ever**, Join by Code, offline badges |
| Acid Lime | `#39FF14` | **Charades**, playable highlights, saved-stats badges |
| Warm Gold | `#FFD166` | **Trivia**, trophy points, boneyard counter, round winners |
| Coming Soon Violet | `#8B7CFF` | `+ Coming Soon` expansion slot & Custom Prompts Vault |

### Game Lineup (1 File Per Game)
Every game is self-contained inside its own file under `lib/games/`:
1. **Dominoes** (`lib/games/dominoes_game.dart`) — **Active / Playable** (Classic Double-Six, 28 tiles, 2–4 players)
2. **Charades** (`lib/games/charades_game.dart`) — **Locked** (built-in decks: *Family Fun*, *Party Chaos*, *Movie Magic*, *Speed Actions*)
3. **Never Have I Ever** (`lib/games/never_have_i_ever_game.dart`) — **Locked** (built-in decks: *Family Night*, *Party Mix*, *Spicy Hot*, *Travel Tales*)
4. **Trivia** (`lib/games/trivia_game.dart`) — **Locked** (built-in decks: *Pop Culture*, *Movies & TV*, *Science & Tech*, *Music Clash* with answers)
5. **`+ Coming Soon`** — Expansion slot ready to plug in future games cleanly

### Double-Six Dominoes Rules & Polish
- Classic 28-tile Double-Six set (sum = 168 pips): **7 tiles each for 2 players** (14 in boneyard), **5 tiles each for 3–4 players** (13 or 8 in boneyard).
- Draw from the boneyard when stuck; pass only when the boneyard is empty and no tile matches either end.
- Win by emptying your hand first (**DOMINO!**) or holding the lowest pip total on a **Blocked Board**.
- Drag-to-place **or** tap-to-snap controls onto glowing Left/Right chain targets, damped screen shake + haptic bump on placement, glowing `TURN` halo around the active player's avatar, optional pass-phone privacy curtain, and celebratory confetti round-end modal.

### Local Player Profile & Scoring Rule
- Stored locally on device via `shared_preferences` (zero login screens required).
- Editable display name + **8 selectable preset neon-cartoon avatars** (Cyber Fox, Disco Skull, Acid Alien, Party King, Vibe Bot, Astro Cat, Volt Ghost, DJ Nova).
- Tracks **Global Lifetime Trophy Points** and **Per-Game Stats** (Wins, Games Played, Total Points, Best Streak).
- **Strict Scoring Rule:** Points and stats **ONLY** save during online **Party Room** matches. Offline **Pass & Play** matches never modify your profile.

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
│   ├── dominoes_game.dart           # Active: Double-Six engine, mode selector & interactive board
│   ├── charades_game.dart           # Locked: Acid Lime themed prompt decks
│   ├── never_have_i_ever_game.dart  # Locked: Hot Magenta themed prompt decks
│   └── trivia_game.dart             # Locked: Warm Gold trivia decks with answers
├── models/
│   ├── party_room.dart              # Firebase RTDB room/player/chain models
│   ├── player_profile.dart          # Local profile, 8 preset avatars & stats models
│   └── prompt_deck.dart             # Built-in decks & custom prompts models
├── screens/
│   ├── home_hub_screen.dart         # Profile bar, game cards, Host/Join & bottom Banner Ad
│   ├── party_room_screen.dart       # Host/Join 4-char code lobby & Firebase setup card
│   └── profile_stats_screen.dart    # Name/avatar editor, stats, Prompts Vault & Rewarded Ad
├── services/
│   ├── ad_manager.dart              # Google AdMob helper (test IDs, cooldown, reward hook)
│   ├── deck_manager_service.dart    # Built-in decks + persisted local custom prompts
│   ├── firebase_party_service.dart  # Anonymous auth, auto-cleanup, 2-hr recycling, sync
│   └── profile_storage_service.dart # SharedPreferences storage (Party-Room-only stats)
├── theme/
│   └── vibe_theme.dart              # Midnight slate + neon tokens & VibePageRoute
├── widgets/
│   ├── ad_banner_slot.dart          # Pinned 58dp Home Hub Banner Ad container
│   ├── cartoon_widgets.dart         # CartoonCard, BouncyCartoonButton, NeonBadge, NeonAvatarBadge
│   └── neon_confetti_overlay.dart   # Bounded win-celebration confetti burst
└── main.dart
assets/
├── images/vibedeck_logo.png         # Custom app icon & README hero logo
└── screenshots/                     # Real app screenshots rendered from Flutter code
firebase/
└── database.rules.json              # Spark-tier RTDB rules & indexes
test/
├── dominoes_engine_test.dart        # 28-tile set, deals, orientation, draw/pass & win tests
├── home_and_dominoes_widget_test.dart # Home Hub, Profile edit & zero-ad board widget tests
└── profile_and_decks_test.dart      # Scoring rule, decks, AdMob cooldown & RTDB helper tests
```

## 🛠️ Development & Verification

```bash
flutter pub get
dart format .
flutter analyze
flutter test
flutter build apk --release
```