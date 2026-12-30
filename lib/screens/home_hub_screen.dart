import 'package:material_ui/material_ui.dart';

import '../games/charades_game.dart';
import '../games/chess_game.dart';
import '../games/dominoes_game.dart';
import '../games/game_definition.dart';
import '../games/never_have_i_ever_game.dart';
import '../games/trivia_game.dart';
import '../services/deck_manager_service.dart';
import '../services/firebase_party_service.dart';
import '../services/profile_storage_service.dart';
import '../theme/vibe_theme.dart';
import '../widgets/ad_banner_slot.dart';
import '../widgets/cartoon_widgets.dart';
import 'party_bounties_and_forfeits_sheet.dart';
import 'party_room_screen.dart';
import 'party_toolkit_sheets.dart';
import 'profile_stats_screen.dart';
import 'vibe_puzzles_screen.dart';
import 'vibe_spin_sheet.dart';

/// Main VibeDeck Home Hub displaying the player profile top bar, distinct
/// color-coded game cards (Dominoes & Chess active + 3 locked + "+ Coming Soon"),
/// Host/Join Party Room quick actions, and the pinned bottom Banner Ad slot.
class HomeHubScreen extends StatelessWidget {
  const HomeHubScreen({
    super.key,
    required this.profileService,
    required this.deckManager,
    required this.partyService,
  });

  final ProfileStorageService profileService;
  final DeckManagerService deckManager;
  final FirebasePartyService partyService;

  void _openProfile(BuildContext context) {
    Navigator.of(context).push(
      VibePageRoute(
        builder: (_) => ProfileStatsScreen(
          profileService: profileService,
          deckManager: deckManager,
        ),
      ),
    );
  }

  void _openPartyRoom(BuildContext context, PartyRoomEntryMode entryMode) {
    Navigator.of(context).push(
      VibePageRoute(
        builder: (_) => PartyRoomScreen(
          entryMode: entryMode,
          profileService: profileService,
          partyService: partyService,
        ),
      ),
    );
  }

  void _openDominoes(BuildContext context) {
    DominoesGame.openModeSelector(
      context,
      profileService: profileService,
      onSelectPartyRoom: () => _openPartyRoom(context, PartyRoomEntryMode.host),
    );
  }

  void _openChess(BuildContext context) {
    ChessGame.openModeSelector(context, profileService: profileService);
  }

  void _showLockedGameDialog(BuildContext context, VibeGameDefinition game) {
    final deckNames = game.builtInDecks.map((d) => d.title).join(' • ');
    final prompts = deckManager.getCombinedPrompts(game.id);
    var sampleIndex = 0;
    var showAnswer = false;
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final currentPrompt = prompts.isNotEmpty
                ? prompts[sampleIndex % prompts.length]
                : null;
            return Dialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: BorderSide(color: game.accentColor, width: 3),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    NeonBadge(
                      label: 'LOCKED PREVIEW',
                      color: game.accentColor,
                      icon: Icons.lock_rounded,
                      filled: true,
                    ),
                    const SizedBox(height: 12),
                    Icon(game.icon, color: game.accentColor, size: 42),
                    const SizedBox(height: 8),
                    Text(
                      game.title,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      game.rulesSummary,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: VibeColors.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (deckNames.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Ready Decks: $deckNames',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: game.accentColor,
                        ),
                      ),
                    ],
                    if (currentPrompt != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: VibeColors.bgDeep,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: game.accentColor.withValues(alpha: 0.8),
                            width: 2.5,
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(
                              currentPrompt.isCustom
                                  ? 'CUSTOM PROMPT PREVIEW'
                                  : 'SAMPLE CARD #${(sampleIndex % prompts.length) + 1}/${prompts.length}',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.7,
                                color: game.accentColor,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              currentPrompt.text,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w900,
                                color: VibeColors.textPrimary,
                              ),
                            ),
                            if (currentPrompt.secondaryText != null &&
                                currentPrompt.secondaryText!.trim().isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: showAnswer
                                    ? Text(
                                        'Answer: ${currentPrompt.secondaryText!}',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w900,
                                          color: VibeColors.acidLime,
                                        ),
                                      )
                                    : GestureDetector(
                                        onTap: () => setDialogState(
                                          () => showAnswer = true,
                                        ),
                                        child: Text(
                                          '👁️ REVEAL ANSWER',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w900,
                                            color: game.accentColor,
                                          ),
                                        ),
                                      ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      BouncyCartoonButton(
                        height: 40,
                        padding: EdgeInsets.zero,
                        backgroundColor: VibeColors.surfaceLight,
                        borderColor: game.accentColor,
                        onPressed: () {
                          setDialogState(() {
                            sampleIndex = (sampleIndex + 1) % prompts.length;
                            showAnswer = false;
                          });
                        },
                        child: Text(
                          '🃏 DRAW SAMPLE CARD',
                          style: TextStyle(
                            color: game.accentColor,
                            fontWeight: FontWeight.w900,
                            fontSize: 12.5,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    BouncyCartoonButton(
                      backgroundColor: game.accentColor,
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text(
                        'GOT IT',
                        style: TextStyle(
                          color: VibeColors.bgDeep,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showComingSoonDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: const BorderSide(
              color: VibeColors.comingSoonViolet,
              width: 3,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const NeonBadge(
                  label: 'FUTURE SLOT',
                  color: VibeColors.comingSoonViolet,
                  icon: Icons.auto_awesome_rounded,
                  filled: true,
                ),
                const SizedBox(height: 12),
                const Text(
                  '+ Coming Soon',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Drop a new self-contained game file inside lib/games/ and '
                  'wire it here whenever you expand VibeDeck!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: VibeColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 18),
                BouncyCartoonButton(
                  backgroundColor: VibeColors.comingSoonViolet,
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text(
                    'AWESOME',
                    style: TextStyle(
                      color: VibeColors.bgDeep,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final games = [
      DominoesGame.definition(onOpen: () => _openDominoes(context)),
      ChessGame.definition(onOpen: () => _openChess(context)),
      CharadesGame.definition(),
      NeverHaveIEverGame.definition(),
      TriviaGame.definition(),
    ];

    return VibeScaffoldBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: CustomScrollView(
                      slivers: [
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                            child: _buildTopProfileBar(context),
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
                            child: const Wrap(
                              spacing: 10,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  'VibeDeck',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 30,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.6,
                                  ),
                                ),
                                NeonBadge(
                                  label: 'PARTY HUB',
                                  color: VibeColors.electricCyan,
                                ),
                              ],
                            ),
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: SizedBox(
                                        height: 38,
                                        child: BouncyCartoonButton(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                          ),
                                          backgroundColor:
                                              VibeColors.hotMagenta,
                                          borderRadius: 12,
                                          borderWidth: 2.5,
                                          onPressed: () =>
                                              VibeSpinSheet.show(context),
                                          child: const Text(
                                            '🎡 VIBE SPIN',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w900,
                                              color: VibeColors.textPrimary,
                                              letterSpacing: 0.4,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: SizedBox(
                                        height: 38,
                                        child: BouncyCartoonButton(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                          ),
                                          backgroundColor:
                                              VibeColors.surfaceLight,
                                          borderColor: VibeColors.warmGold,
                                          borderRadius: 12,
                                          borderWidth: 2.5,
                                          onPressed: () =>
                                              WhoGoesFirstSheet.show(
                                                context,
                                                hostName: profileService
                                                    .profile
                                                    .displayName,
                                              ),
                                          child: const Text(
                                            '⚡ WHO GOES 1ST?',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w900,
                                              color: VibeColors.warmGold,
                                              letterSpacing: 0.3,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: SizedBox(
                                        height: 38,
                                        child: BouncyCartoonButton(
                                          key: const Key(
                                            'home_slam_puzzles_button',
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                          backgroundColor:
                                              VibeColors.surfaceLight,
                                          borderColor: VibeColors.acidLime,
                                          borderRadius: 12,
                                          borderWidth: 2.5,
                                          onPressed: () {
                                            Navigator.of(context).push(
                                              VibePageRoute(
                                                builder: (_) =>
                                                    const VibePuzzlesScreen(),
                                              ),
                                            );
                                          },
                                          child: const Text(
                                            '🧠 SLAM PUZZLES',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w900,
                                              color: VibeColors.acidLime,
                                              letterSpacing: 0.3,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: SizedBox(
                                        height: 38,
                                        child: BouncyCartoonButton(
                                          key: const Key(
                                            'home_bounties_dares_button',
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                          backgroundColor:
                                              VibeColors.surfaceLight,
                                          borderColor:
                                              VibeColors.comingSoonViolet,
                                          borderRadius: 12,
                                          borderWidth: 2.5,
                                          onPressed: () =>
                                              PartyBountiesSheet.show(context),
                                          child: const Text(
                                            '🎯 BOUNTIES & DARES',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w900,
                                              color:
                                                  VibeColors.comingSoonViolet,
                                              letterSpacing: 0.2,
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
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          sliver: SliverToBoxAdapter(
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final columns = constraints.maxWidth >= 560
                                    ? 2
                                    : 1;
                                const spacing = 14.0;
                                final cardWidth = columns == 2
                                    ? (constraints.maxWidth - spacing) / 2
                                    : constraints.maxWidth;

                                return Wrap(
                                  spacing: spacing,
                                  runSpacing: spacing,
                                  children: [
                                    ...games.map(
                                      (game) => SizedBox(
                                        width: cardWidth,
                                        child: _GameCard(
                                          game: game,
                                          onTap: game.isLocked
                                              ? () => _showLockedGameDialog(
                                                  context,
                                                  game,
                                                )
                                              : game.onOpen,
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      width: cardWidth,
                                      child: _ComingSoonCard(
                                        onTap: () =>
                                            _showComingSoonDialog(context),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 18)),
                      ],
                    ),
                  ),
                ),
              ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: BouncyCartoonButton(
                            height: 52,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            backgroundColor: VibeColors.electricCyan,
                            onPressed: () => _openPartyRoom(
                              context,
                              PartyRoomEntryMode.host,
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.add_circle_outline_rounded,
                                  color: VibeColors.bgDeep,
                                  size: 20,
                                ),
                                SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'HOST PARTY ROOM',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: VibeColors.bgDeep,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 12.5,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: BouncyCartoonButton(
                            height: 52,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            backgroundColor: VibeColors.hotMagenta,
                            onPressed: () => _openPartyRoom(
                              context,
                              PartyRoomEntryMode.join,
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.dialpad_rounded,
                                  color: VibeColors.textPrimary,
                                  size: 20,
                                ),
                                SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'JOIN BY CODE',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: VibeColors.textPrimary,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 12.5,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const AdBannerSlot(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopProfileBar(BuildContext context) {
    return ListenableBuilder(
      listenable: profileService,
      builder: (context, _) {
        final profile = profileService.profile;
        return CartoonCard(
          borderColor: profile.avatar.accentColor,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          glow: true,
          onTap: () => _openProfile(context),
          child: Row(
            children: [
              NeonAvatarBadge(avatar: profile.avatar, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const Text(
                      'Tap for Profile & Stats',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: VibeColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: VibeColors.bgDeep,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: VibeColors.warmGold, width: 2.5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.emoji_events_rounded,
                      color: VibeColors.warmGold,
                      size: 16,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '${profile.globalLifetimePoints}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: VibeColors.warmGold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GameCard extends StatelessWidget {
  const _GameCard({required this.game, required this.onTap});

  final VibeGameDefinition game;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isLocked = game.isLocked;
    return CartoonCard(
      borderColor: game.accentColor,
      backgroundColor: isLocked
          ? VibeColors.surfaceCard.withValues(alpha: 0.78)
          : VibeColors.surfaceCard,
      glow: !isLocked,
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: game.accentColor.withValues(alpha: isLocked ? 0.14 : 0.22),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: game.accentColor, width: 3),
            ),
            child: Icon(
              isLocked ? Icons.lock_rounded : game.icon,
              color: game.accentColor,
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        game.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    NeonBadge(
                      label: isLocked ? 'Locked' : 'PLAYABLE',
                      color: game.accentColor,
                      icon: isLocked
                          ? Icons.lock_rounded
                          : Icons.play_arrow_rounded,
                      filled: !isLocked,
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  game.tagline,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: VibeColors.textMuted,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  game.playerCountLabel,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: game.accentColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ComingSoonCard extends StatelessWidget {
  const _ComingSoonCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CartoonCard(
      borderColor: VibeColors.comingSoonViolet,
      backgroundColor: VibeColors.bgElevated,
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: VibeColors.comingSoonViolet.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: VibeColors.comingSoonViolet, width: 3),
            ),
            child: const Icon(
              Icons.add_rounded,
              color: VibeColors.comingSoonViolet,
              size: 32,
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '+ Coming Soon',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: VibeColors.comingSoonViolet,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Expansion slot ready for future party games.',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: VibeColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
