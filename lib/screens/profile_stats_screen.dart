import 'package:material_ui/material_ui.dart';

import '../games/charades_game.dart';
import '../games/chess_game.dart';
import '../games/dominoes_game.dart';
import '../games/never_have_i_ever_game.dart';
import '../games/trivia_game.dart';
import '../models/player_profile.dart';
import '../services/ad_manager.dart';
import '../services/deck_manager_service.dart';
import '../services/profile_storage_service.dart';
import '../theme/vibe_theme.dart';
import '../widgets/cartoon_widgets.dart';
import 'party_bounties_and_forfeits_sheet.dart';
import 'vibe_puzzles_screen.dart';
import 'welcome_screen.dart';

/// Local Player Profile, Lifetime Trophy Stats, Custom Prompts Vault, and
/// Rewarded Ad unlock hook (zero login required).
class ProfileStatsScreen extends StatefulWidget {
  const ProfileStatsScreen({
    super.key,
    required this.profileService,
    required this.deckManager,
  });

  final ProfileStorageService profileService;
  final DeckManagerService deckManager;

  @override
  State<ProfileStatsScreen> createState() => _ProfileStatsScreenState();
}

class _ProfileStatsScreenState extends State<ProfileStatsScreen> {
  late final TextEditingController _nameController;
  final TextEditingController _promptController = TextEditingController();
  final TextEditingController _promptSecondaryController =
      TextEditingController();

  String _selectedPromptGameId = CharadesGame.gameId;
  int _solvedPuzzles = 0;
  int _earnedPuzzleStars = 0;
  int _chessLevelsCleared = 0;
  int _chessStars = 0;
  int _chessSolvedPuzzles = 0;
  PartyBountiesSummary _bountiesSummary = const PartyBountiesSummary();

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.profileService.profile.displayName,
    );
    _loadLocalExtrasProgress();
  }

  Future<void> _loadLocalExtrasProgress() async {
    final starsMap = await VibePuzzlesScreen.loadSavedStars();
    final bountySummary = await PartyBountiesSheet.loadSummary();
    final chessData = await ChessLevelProgress.load();
    if (!mounted) return;
    setState(() {
      _solvedPuzzles = starsMap.values.where((s) => s > 0).length;
      _earnedPuzzleStars = VibePuzzlesScreen.totalStars(starsMap);
      _bountiesSummary = bountySummary;
      _chessLevelsCleared = chessData.levelStars.values
          .where((s) => s > 0)
          .length;
      _chessStars = chessData.levelStars.values.fold<int>(0, (s, v) => s + v);
      _chessSolvedPuzzles = chessData.solvedPuzzles.length;
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _promptController.dispose();
    _promptSecondaryController.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    final text = _nameController.text.trim();
    if (text.isEmpty) return;
    await widget.profileService.updateDisplayName(text);
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Display name saved as "$text"!')));
  }

  Future<void> _addCustomPrompt() async {
    final text = _promptController.text.trim();
    if (text.isEmpty) return;
    await widget.deckManager.addCustomPrompt(
      gameId: _selectedPromptGameId,
      text: text,
      secondaryText: _selectedPromptGameId == TriviaGame.gameId
          ? _promptSecondaryController.text
          : null,
    );
    _promptController.clear();
    _promptSecondaryController.clear();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Custom prompt saved locally!')),
    );
  }

  Future<void> _triggerRewardedHook() async {
    final shown = await AdManager.instance.showRewardedAd(
      onRewardEarned: (amount, type) {
        widget.profileService.grantRewardedCosmetic('neon_gold_tile_skin');
      },
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          shown ? 'Reward unlocked!' : 'Test rewarded ad hook ready (loads on Android/iOS with network).',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return VibeScaffoldBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Profile & Stats')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListenableBuilder(
                listenable: Listenable.merge([
                  widget.profileService,
                  widget.deckManager,
                ]),
                builder: (context, _) {
                  final profile = widget.profileService.profile;
                  final dominoStats = profile.statsFor(DominoesGame.gameId);

                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
                    children: [
                      _buildHeroCard(profile),
                      const SizedBox(height: 16),
                      _buildDeviceLinkCard(profile),
                      const SizedBox(height: 16),
                      _buildIdentityEditor(profile),
                      const SizedBox(height: 16),
                      _buildTileSkinPicker(profile),
                      const SizedBox(height: 16),
                      _buildTableThemePicker(profile),
                      const SizedBox(height: 16),
                      _buildDominoStatsCard(dominoStats),
                      const SizedBox(height: 16),
                      _buildSlamAndBountyCard(),
                      const SizedBox(height: 16),
                      _buildChessMasteryCard(),
                      const SizedBox(height: 16),
                      _buildAchievementsCard(profile),
                      const SizedBox(height: 16),
                      _buildCustomPromptsVault(),
                      const SizedBox(height: 16),
                      _buildRewardedHookCard(profile),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroCard(PlayerProfile profile) {
    return CartoonCard(
      borderColor: VibeColors.warmGold,
      glow: true,
      child: Row(
        children: [
          NeonAvatarBadge(
            avatar: profile.avatar,
            size: 64,
            borderColorOverride: VibeColors.warmGold,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.displayName,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(
                      Icons.emoji_events_rounded,
                      color: VibeColors.warmGold,
                      size: 18,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        '${profile.globalLifetimePoints} Lifetime Pts',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: VibeColors.warmGold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Points & stats save only in online Party Rooms.',
                  style: TextStyle(
                    fontSize: 11.5,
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

  Widget _buildIdentityEditor(PlayerProfile profile) {
    return CartoonCard(
      borderColor: VibeColors.electricCyan,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Player Identity (Local Device)',
            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _nameController,
                  maxLength: 20,
                  decoration: const InputDecoration(
                    counterText: '',
                    labelText: 'Display Name',
                    prefixIcon: Icon(
                      Icons.badge_rounded,
                      color: VibeColors.electricCyan,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 96,
                height: 50,
                child: BouncyCartoonButton(
                  padding: EdgeInsets.zero,
                  backgroundColor: VibeColors.electricCyan,
                  onPressed: _saveName,
                  child: const Text(
                    'SAVE',
                    style: TextStyle(
                      color: VibeColors.bgDeep,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Neon-Cartoon Avatar',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: VibeColors.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.72,
            ),
            itemCount: PresetAvatars.all.length,
            itemBuilder: (context, index) {
              final avatar = PresetAvatars.all[index];
              final selected = avatar.id == profile.avatarId;
              return GestureDetector(
                onTap: () => widget.profileService.updateAvatar(avatar.id),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: selected
                        ? avatar.accentColor.withValues(alpha: 0.16)
                        : VibeColors.bgDeep,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: selected
                          ? avatar.accentColor
                          : VibeColors.surfaceLight,
                      width: selected ? 3 : 2,
                    ),
                    boxShadow: selected
                        ? [
                            BoxShadow(
                              color: avatar.accentColor.withValues(alpha: 0.45),
                              blurRadius: 12,
                            ),
                          ]
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            avatar.emoji,
                            style: const TextStyle(fontSize: 26),
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        avatar.label.split(' ').last,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          color: selected
                              ? avatar.accentColor
                              : VibeColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDominoStatsCard(GameStats stats) {
    return CartoonCard(
      borderColor: DominoesGame.accentColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.grid_view_rounded, color: DominoesGame.accentColor),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Dominoes Stats',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900),
                ),
              ),
              NeonBadge(label: 'PARTY ROOMS', color: DominoesGame.accentColor),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _StatTile(
                label: 'Wins',
                value: '${stats.wins}',
                color: VibeColors.acidLime,
              ),
              const SizedBox(width: 8),
              _StatTile(
                label: 'Played',
                value: '${stats.gamesPlayed}',
                color: VibeColors.electricCyan,
              ),
              const SizedBox(width: 8),
              _StatTile(
                label: 'Points',
                value: '${stats.totalPoints}',
                color: VibeColors.warmGold,
              ),
              const SizedBox(width: 8),
              _StatTile(
                label: 'Best Streak',
                value: '${stats.bestStreak}',
                color: VibeColors.hotMagenta,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSlamAndBountyCard() {
    final totalPuzzles = VibePuzzlesScreen.catalog.length;
    final maxStars = totalPuzzles * 3;
    return CartoonCard(
      borderColor: VibeColors.acidLime,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.psychology_rounded, color: VibeColors.acidLime),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Slam Puzzle & Bounty Progress',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
              ),
              NeonBadge(label: 'OFFLINE LOCAL', color: VibeColors.acidLime),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Tracked locally on this device — separate from online Party Room trophy points.',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: VibeColors.textMuted,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _StatTile(
                label: 'Puzzles',
                value: '$_solvedPuzzles/$totalPuzzles',
                color: VibeColors.electricCyan,
              ),
              const SizedBox(width: 8),
              _StatTile(
                label: 'Stars',
                value: '$_earnedPuzzleStars/$maxStars',
                color: VibeColors.warmGold,
              ),
              const SizedBox(width: 8),
              _StatTile(
                label: 'Bounties',
                value: '${_bountiesSummary.lifetimeClaimed}',
                color: VibeColors.comingSoonViolet,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: BouncyCartoonButton(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    backgroundColor: VibeColors.surfaceLight,
                    borderColor: VibeColors.acidLime,
                    borderRadius: 12,
                    borderWidth: 2,
                    onPressed: () async {
                      await Navigator.of(context).push(
                        VibePageRoute(
                          builder: (_) => const VibePuzzlesScreen(),
                        ),
                      );
                      await _loadLocalExtrasProgress();
                    },
                    child: const Text(
                      '🧠 SLAM PUZZLES',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: VibeColors.acidLime,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: BouncyCartoonButton(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    backgroundColor: VibeColors.surfaceLight,
                    borderColor: VibeColors.comingSoonViolet,
                    borderRadius: 12,
                    borderWidth: 2,
                    onPressed: () async {
                      await PartyBountiesSheet.show(context);
                      await _loadLocalExtrasProgress();
                    },
                    child: const Text(
                      '🎯 BOUNTIES & DARES',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: VibeColors.comingSoonViolet,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChessMasteryCard() {
    final totalLevels = ChessLevels.all.length;
    final maxStars = totalLevels * 3;
    final totalPuzzles = ChessTacticsPuzzles.all.length;
    return CartoonCard(
      borderColor: ChessGame.accentColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.castle_rounded, color: ChessGame.accentColor),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Chess Mastery',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
              ),
              NeonBadge(label: 'OFFLINE LOCAL', color: ChessGame.accentColor),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            '7 Neon AI levels, variants, optional clocks & tactics — tracked locally without affecting online Party Room trophy points.',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: VibeColors.textMuted,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _StatTile(
                label: 'Levels',
                value: '$_chessLevelsCleared/$totalLevels',
                color: ChessGame.accentColor,
              ),
              const SizedBox(width: 8),
              _StatTile(
                label: 'Stars',
                value: '$_chessStars/$maxStars',
                color: VibeColors.warmGold,
              ),
              const SizedBox(width: 8),
              _StatTile(
                label: 'Tactics',
                value: '$_chessSolvedPuzzles/$totalPuzzles',
                color: VibeColors.electricCyan,
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 38,
            child: BouncyCartoonButton(
              key: const Key('profile_play_chess_button'),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              backgroundColor: VibeColors.surfaceLight,
              borderColor: ChessGame.accentColor,
              borderRadius: 12,
              borderWidth: 2,
              onPressed: () async {
                await ChessGame.openModeSelector(
                  context,
                  profileService: widget.profileService,
                );
                await _loadLocalExtrasProgress();
              },
              child: const Text(
                '♟️ PLAY CHESS',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: ChessGame.accentColor,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomPromptsVault() {
    final gameChoices = [
      (
        id: CharadesGame.gameId,
        label: 'Charades',
        color: CharadesGame.accentColor,
      ),
      (
        id: NeverHaveIEverGame.gameId,
        label: 'Never Have I',
        color: NeverHaveIEverGame.accentColor,
      ),
      (id: TriviaGame.gameId, label: 'Trivia', color: TriviaGame.accentColor),
    ];

    final builtInDecks = widget.deckManager.getBuiltInDecks(
      _selectedPromptGameId,
    );
    final customPrompts = widget.deckManager.getCustomPrompts(
      _selectedPromptGameId,
    );

    return CartoonCard(
      borderColor: VibeColors.comingSoonViolet,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.style_rounded, color: VibeColors.comingSoonViolet),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Decks & Custom Prompts Vault',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900),
                ),
              ),
              NeonBadge(
                label: 'FUTURE READY',
                color: VibeColors.comingSoonViolet,
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Built-in themed decks (Family, Party, Spicy, Movies) are already '
            'wired. Save your own custom prompts locally for when these games unlock!',
            style: TextStyle(
              fontSize: 12.5,
              color: VibeColors.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: gameChoices.map((g) {
              final selected = g.id == _selectedPromptGameId;
              return ChoiceChip(
                selected: selected,
                selectedColor: g.color,
                backgroundColor: VibeColors.bgDeep,
                side: BorderSide(color: g.color, width: 2),
                label: Text(
                  g.label,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 12,
                    color: selected ? VibeColors.bgDeep : g.color,
                  ),
                ),
                onSelected: (_) {
                  setState(() => _selectedPromptGameId = g.id);
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: builtInDecks.map((deck) {
              return NeonBadge(
                label: '${deck.title.toUpperCase()} (${deck.prompts.length})',
                color: deck.category.color,
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _promptController,
            decoration: InputDecoration(
              hintText: _selectedPromptGameId == TriviaGame.gameId
                  ? 'Add a custom trivia question...'
                  : 'Add a custom prompt...',
            ),
          ),
          if (_selectedPromptGameId == TriviaGame.gameId) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _promptSecondaryController,
              decoration: const InputDecoration(hintText: 'Optional answer...'),
            ),
          ],
          const SizedBox(height: 10),
          BouncyCartoonButton(
            height: 42,
            padding: EdgeInsets.zero,
            backgroundColor: VibeColors.comingSoonViolet,
            onPressed: _addCustomPrompt,
            child: const Text(
              'ADD CUSTOM PROMPT',
              style: TextStyle(
                color: VibeColors.bgDeep,
                fontWeight: FontWeight.w900,
                fontSize: 13,
              ),
            ),
          ),
          if (customPrompts.isNotEmpty) ...[
            const SizedBox(height: 12),
            ...customPrompts.map((prompt) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: VibeColors.bgDeep,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: VibeColors.surfaceLight,
                      width: 2,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              prompt.text,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (prompt.secondaryText != null)
                              Text(
                                'Answer: ${prompt.secondaryText}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: VibeColors.warmGold,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () =>
                            widget.deckManager.removeCustomPrompt(prompt.id),
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: VibeColors.danger,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildRewardedHookCard(PlayerProfile profile) {
    final unlocked = profile.unlockedCosmetics.contains('neon_gold_tile_skin');
    return CartoonCard(
      borderColor: VibeColors.acidLime,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.card_giftcard_rounded, color: VibeColors.acidLime),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Bonus Neon Flair',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900),
                ),
              ),
              NeonBadge(label: 'TEST ADS ACTIVE', color: VibeColors.acidLime),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            unlocked ? 'Neon Gold Tile Skin unlocked!' : 'Optional Rewarded Ad hook ready for extra avatars and tile skins.',
            style: const TextStyle(
              fontSize: 12.5,
              color: VibeColors.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          BouncyCartoonButton(
            height: 42,
            padding: EdgeInsets.zero,
            backgroundColor: VibeColors.acidLime,
            onPressed: _triggerRewardedHook,
            child: const Text(
              'TEST REWARDED AD',
              style: TextStyle(
                color: VibeColors.bgDeep,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceLinkCard(PlayerProfile profile) {
    return CartoonCard(
      borderColor: VibeColors.acidLime,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.smartphone_rounded, color: VibeColors.acidLime),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Hardware Device Link',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
              ),
              NeonBadge(
                label: profile.vibeRank.toUpperCase(),
                color: VibeColors.warmGold,
              ),
            ],
          ),
          const SizedBox(height: 8),
          NeonBadge(
            label: profile.deviceTag ?? 'VD-LOCAL-0001',
            color: VibeColors.electricCyan,
            icon: Icons.lock_rounded,
          ),
          const SizedBox(height: 8),
          const Text(
            'Strictly bound to this device • Non-transferable. Deleting and '
            'reinstalling VibeDeck on this phone recognizes your old profile '
            'so you can keep it or replace it with a brand-new one.',
            style: TextStyle(
              fontSize: 12.5,
              color: VibeColors.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          BouncyCartoonButton(
            height: 40,
            padding: EdgeInsets.zero,
            backgroundColor: VibeColors.surfaceLight,
            borderColor: VibeColors.warmGold,
            onPressed: () async {
              final status = await widget.profileService
                  .simulateReinstallReset();
              if (!mounted) return;
              Navigator.of(context).pushAndRemoveUntil(
                VibePageRoute(
                  builder: (welcomeContext) => WelcomeScreen(
                    onboardingStatus: status,
                    profileService: widget.profileService,
                    onContinueToHub: () =>
                        Navigator.of(welcomeContext).popUntil((r) => r.isFirst),
                  ),
                ),
                (route) => route.isFirst,
              );
            },
            child: const Text(
              'SIMULATE APP REINSTALL',
              style: TextStyle(
                color: VibeColors.warmGold,
                fontWeight: FontWeight.w900,
                fontSize: 12,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTileSkinPicker(PlayerProfile profile) {
    return CartoonCard(
      borderColor: VibeColors.electricCyan,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.palette_rounded, color: VibeColors.electricCyan),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Domino Tile Skins',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900),
                ),
              ),
              NeonBadge(label: 'CUSTOM', color: VibeColors.electricCyan),
            ],
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 2.0,
            ),
            itemCount: DominoTileSkins.all.length,
            itemBuilder: (context, index) {
              final skin = DominoTileSkins.all[index];
              final unlocked = DominoTileSkins.isUnlocked(skin, profile);
              final selected = profile.selectedTileSkinId == skin.id;
              return GestureDetector(
                onTap: unlocked
                    ? () => widget.profileService.updateTileSkin(skin.id)
                    : () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Unlock ${skin.name}: ${skin.unlockHint}',
                            ),
                          ),
                        );
                      },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? skin.accentColor.withValues(alpha: 0.16)
                        : VibeColors.bgDeep,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected
                          ? skin.accentColor
                          : VibeColors.surfaceLight,
                      width: selected ? 3 : 2,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 24,
                        height: 40,
                        decoration: BoxDecoration(
                          color: skin.faceColor,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: skin.borderColor, width: 2),
                        ),
                        child: Center(
                          child: Container(
                            width: 14,
                            height: 2,
                            color: skin.dividerColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              skin.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              selected
                                  ? 'EQUIPPED'
                                  : (unlocked
                                        ? 'TAP TO EQUIP'
                                        : skin.unlockHint),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: selected
                                    ? skin.accentColor
                                    : VibeColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTableThemePicker(PlayerProfile profile) {
    return CartoonCard(
      borderColor: VibeColors.comingSoonViolet,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.table_bar_rounded, color: VibeColors.comingSoonViolet),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Dominoes Tabletop Felt',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900),
                ),
              ),
              NeonBadge(label: 'ARENA', color: VibeColors.comingSoonViolet),
            ],
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 2.1,
            ),
            itemCount: DominoTableThemes.all.length,
            itemBuilder: (context, index) {
              final theme = DominoTableThemes.all[index];
              final selected = profile.selectedTableThemeId == theme.id;
              return GestureDetector(
                onTap: () => widget.profileService.updateTableTheme(theme.id),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [theme.feltStart, theme.feltEnd],
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected
                          ? theme.rimColor
                          : VibeColors.surfaceLight,
                      width: selected ? 3 : 2,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        theme.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: VibeColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        selected ? 'EQUIPPED' : 'TAP TO APPLY',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: selected
                              ? theme.rimColor
                              : VibeColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAchievementsCard(PlayerProfile profile) {
    final badges = const [
      (id: 'device_linked', label: 'Device Bound', icon: '🔒'),
      (id: 'first_party_win', label: 'First Win', icon: '🏆'),
      (id: 'streak_3', label: '3-Win Streak', icon: '🔥'),
      (id: 'century_club', label: '100+ Club', icon: '💎'),
      (id: 'comeback_legend', label: 'Comeback', icon: '📱'),
    ];
    return CartoonCard(
      borderColor: VibeColors.warmGold,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.workspace_premium_rounded,
                color: VibeColors.warmGold,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Vibe Achievements',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900),
                ),
              ),
              NeonBadge(label: profile.vibeTitle, color: VibeColors.warmGold),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: badges.map((b) {
              final earned = profile.achievements.contains(b.id);
              return NeonBadge(
                label: '${b.icon} ${b.label}',
                color: earned ? VibeColors.warmGold : VibeColors.textMuted,
                filled: earned,
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        decoration: BoxDecoration(
          color: VibeColors.bgDeep,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.7), width: 2.5),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: VibeColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
