import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/vibe_theme.dart';
import '../widgets/cartoon_widgets.dart';

/// A rotating tabletop bounty / mini-challenge for game night.
class PartyBounty {
  const PartyBounty({
    required this.id,
    required this.emoji,
    required this.title,
    required this.description,
    required this.tag,
    required this.color,
  });

  final String id;
  final String emoji;
  final String title;
  final String description;
  final String tag;
  final Color color;
}

/// Safe, hilarious round-loser forfeit card for party nights.
class PartyForfeit {
  const PartyForfeit({
    required this.id,
    required this.emoji,
    required this.title,
    required this.instruction,
    required this.category,
    required this.color,
    this.isCustom = false,
  });

  final String id;
  final String emoji;
  final String title;
  final String instruction;
  final String category;
  final Color color;
  final bool isCustom;
}

/// Lightweight local summary read by [ProfileStatsScreen].
class PartyBountiesSummary {
  const PartyBountiesSummary({
    this.activeClaimed = 0,
    this.activeTotal = 4,
    this.lifetimeClaimed = 0,
    this.customForfeitsCount = 0,
  });

  final int activeClaimed;
  final int activeTotal;
  final int lifetimeClaimed;
  final int customForfeitsCount;
}

/// Modal bottom sheet hosting **Neon Session Bounties** and the
/// **Loser's Neon Forfeit Deck** (strictly offline local persistence).
class PartyBountiesSheet extends StatefulWidget {
  const PartyBountiesSheet({super.key, this.initialTab = 0, this.preferences});

  /// Local `SharedPreferences` key for active bounties, claims & custom forfeits.
  static const String storageKey = 'vibedeck_party_bounties_v1';

  static const int activeBountyCount = 4;

  final int initialTab;
  final SharedPreferences? preferences;

  /// Pool of 12 rotating tabletop Dominoes & party night bounties.
  static const List<PartyBounty> bountyPool = [
    PartyBounty(
      id: 'b_all_fives_ten',
      emoji: '🔥',
      title: 'All-Fives Tenner',
      description: 'Score +10 or more in a single All-Fives slam.',
      tag: 'SCORING',
      color: VibeColors.warmGold,
    ),
    PartyBounty(
      id: 'b_capicua_close',
      emoji: '🎯',
      title: 'Capicúa Closer',
      description: 'Win a round with a final tile matching BOTH open ends.',
      tag: 'SKILL',
      color: VibeColors.electricCyan,
    ),
    PartyBounty(
      id: 'b_double_six_open',
      emoji: '👑',
      title: 'Double-Six Opener',
      description: 'Open a round or slam the [6|6] onto the table.',
      tag: 'TABLETOP',
      color: VibeColors.acidLime,
    ),
    PartyBounty(
      id: 'b_lockout_architect',
      emoji: '🔒',
      title: 'Lock-Out Architect',
      description: 'Block the board and win with the lowest pip count.',
      tag: 'TACTICAL',
      color: VibeColors.comingSoonViolet,
    ),
    PartyBounty(
      id: 'b_zero_draw',
      emoji: '🥷',
      title: 'Zero-Draw Ninja',
      description: 'Finish an entire round without drawing from the boneyard.',
      tag: 'CLUTCH',
      color: VibeColors.hotMagenta,
    ),
    PartyBounty(
      id: 'b_blitz_winner',
      emoji: '⚡',
      title: 'Blitz Survivor',
      description: 'Win a round with the 15s Blitz turn clock enabled.',
      tag: 'SPEED',
      color: VibeColors.electricCyan,
    ),
    PartyBounty(
      id: 'b_team_synergy',
      emoji: '🤝',
      title: '2v2 Team Synergy',
      description: 'Claim a 2v2 Partners round with Team Cyan or Team Magenta.',
      tag: 'TEAMPLAY',
      color: VibeColors.acidLime,
    ),
    PartyBounty(
      id: 'b_double_slam_streak',
      emoji: '💥',
      title: 'Double Dropper',
      description: 'Slam 2 doubles in the same game without getting stuck.',
      tag: 'COMBO',
      color: VibeColors.warmGold,
    ),
    PartyBounty(
      id: 'b_comeback_kid',
      emoji: '🚀',
      title: 'Comeback Kid',
      description: 'Win a round after trailing by 20+ points.',
      tag: 'HYPE',
      color: VibeColors.hotMagenta,
    ),
    PartyBounty(
      id: 'b_blank_hero',
      emoji: '🧊',
      title: 'Blank-Tile Hero',
      description: 'Finish a round by dropping the [0|0] double blank.',
      tag: 'STYLE',
      color: VibeColors.comingSoonViolet,
    ),
    PartyBounty(
      id: 'b_vibe_wheel_host',
      emoji: '🎡',
      title: 'Wheel of Chaos',
      description: 'Spin Vibe Spin before dealing and honor the rule!',
      tag: 'PARTY',
      color: VibeColors.hotMagenta,
    ),
    PartyBounty(
      id: 'b_clean_sweep',
      emoji: '🏆',
      title: 'Table Sweeper',
      description: 'Win 2 rounds in a row during the same game night.',
      tag: 'STREAK',
      color: VibeColors.warmGold,
    ),
  ];

  /// Built-in hilarious, safe, non-drinking loser forfeit deck.
  static const List<PartyForfeit> builtInForfeits = [
    PartyForfeit(
      id: 'f_movie_trailer',
      emoji: '🎬',
      title: 'Movie-Trailer Voice',
      instruction: 'Narrate your next 2 turns in a booming epic movie-trailer voice ("In a world of blanks...").',
      category: 'VOICE',
      color: VibeColors.electricCyan,
    ),
    PartyForfeit(
      id: 'f_upside_down',
      emoji: '🙃',
      title: 'Upside-Down Pick',
      instruction: 'Keep your chin tilted sideways (or sit with hands above your head until your turn) for 1 round.',
      category: 'TABLETOP',
      color: VibeColors.hotMagenta,
    ),
    PartyForfeit(
      id: 'f_dj_duty',
      emoji: '🎧',
      title: 'DJ Duty',
      instruction: 'You control the room vibe! Pick the next song or hum a dramatic 5-second walkout tune for the winner.',
      category: 'HYPE',
      color: VibeColors.warmGold,
    ),
    PartyForfeit(
      id: 'f_slow_mo',
      emoji: '🐢',
      title: 'Slow-Mo Celebration',
      instruction: 'Give the round winner a dramatic 5-second slow-motion high-five and golf-clap ovation.',
      category: 'HYPE',
      color: VibeColors.acidLime,
    ),
    PartyForfeit(
      id: 'f_pinky_draw',
      emoji: '🤏',
      title: 'Pinky-Only Tactician',
      instruction: 'Make your very next domino tap or draw using only your pinky finger!',
      category: 'TABLETOP',
      color: VibeColors.comingSoonViolet,
    ),
    PartyForfeit(
      id: 'f_sports_caster',
      emoji: '🎙️',
      title: 'Hype Commentator',
      instruction: 'Play-by-play announce the very next player’s move like the championship buzzer-beater.',
      category: 'VOICE',
      color: VibeColors.electricCyan,
    ),
    PartyForfeit(
      id: 'f_royal_bow',
      emoji: '👑',
      title: 'Crown the Champ',
      instruction: 'Address the round winner as "Your Domino Highness" until someone else wins a round.',
      category: 'HYPE',
      color: VibeColors.warmGold,
    ),
    PartyForfeit(
      id: 'f_whisper_dealer',
      emoji: '🤫',
      title: 'Secret Agent Whisper',
      instruction: 'Whisper every word you say like a dramatic spy briefing for the next 3 minutes.',
      category: 'VOICE',
      color: VibeColors.hotMagenta,
    ),
    PartyForfeit(
      id: 'f_snack_runner',
      emoji: '🍿',
      title: 'Snack & Water Concierge',
      instruction: 'Offer to grab napkins, water, or snacks for whoever wants a refill before the next deal.',
      category: 'TABLETOP',
      color: VibeColors.acidLime,
    ),
    PartyForfeit(
      id: 'f_neon_compliment',
      emoji: '✨',
      title: 'Hype Speech',
      instruction: 'Deliver a glowing 10-second victory toast praising the winning move — zero sarcasm allowed!',
      category: 'HYPE',
      color: VibeColors.electricCyan,
    ),
    PartyForfeit(
      id: 'f_robot_turn',
      emoji: '🤖',
      title: 'VibeBot Mode',
      instruction: 'Make "beep-boop" robot noises while choosing and placing your first tile next round.',
      category: 'VOICE',
      color: VibeColors.comingSoonViolet,
    ),
    PartyForfeit(
      id: 'f_seat_shuffle',
      emoji: '💺',
      title: 'Left-Hand Legend',
      instruction: 'Play your next round tapping exclusively with your non-dominant hand.',
      category: 'TABLETOP',
      color: VibeColors.warmGold,
    ),
    PartyForfeit(
      id: 'f_victory_pose',
      emoji: '🕺',
      title: 'Freeze Frame Pose',
      instruction: 'Strike your best superhero or victory pose and hold it while the table counts down from 5.',
      category: 'HYPE',
      color: VibeColors.hotMagenta,
    ),
    PartyForfeit(
      id: 'f_weather_anchor',
      emoji: '🌦️',
      title: 'Domino Weather Report',
      instruction: 'Give a 10-second TV weather forecast describing the current mood at the table.',
      category: 'VOICE',
      color: VibeColors.acidLime,
    ),
  ];

  static Future<void> show(
    BuildContext context, {
    int initialTab = 0,
    SharedPreferences? preferences,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          PartyBountiesSheet(initialTab: initialTab, preferences: preferences),
    );
  }

  /// Reads summary counts strictly from local `SharedPreferences`.
  static Future<PartyBountiesSummary> loadSummary([
    SharedPreferences? preferences,
  ]) async {
    try {
      final prefs = preferences ?? await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return const PartyBountiesSummary();
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const PartyBountiesSummary();
      final activeIds =
          (decoded['activeIds'] as List?)?.whereType<String>().toList() ??
          const [];
      final claimedIds =
          (decoded['claimedIds'] as List?)?.whereType<String>().toList() ??
          const [];
      final customForfeits =
          (decoded['customForfeits'] as List?)?.whereType<String>().toList() ??
          const [];
      final lifetimeClaimed =
          (decoded['lifetimeClaimed'] as num?)?.toInt() ?? 0;

      return PartyBountiesSummary(
        activeClaimed: claimedIds.where((id) => activeIds.contains(id)).length,
        activeTotal: activeIds.isEmpty ? activeBountyCount : activeIds.length,
        lifetimeClaimed: lifetimeClaimed,
        customForfeitsCount: customForfeits.length,
      );
    } catch (_) {
      return const PartyBountiesSummary();
    }
  }

  @override
  State<PartyBountiesSheet> createState() => _PartyBountiesSheetState();
}

class _PartyBountiesSheetState extends State<PartyBountiesSheet>
    with SingleTickerProviderStateMixin {
  final math.Random _rng = math.Random();
  final TextEditingController _customForfeitController =
      TextEditingController();
  late final AnimationController _flipController;

  SharedPreferences? _prefs;
  late int _tabIndex;
  List<String> _activeBountyIds = const [];
  Set<String> _claimedBountyIds = {};
  int _lifetimeClaimed = 0;

  List<String> _customForfeits = [];
  String _selectedCategory = 'ALL';
  int _currentForfeitIndex = 0;
  bool _isCardFlipped = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTab.clamp(0, 1);
    _activeBountyIds = PartyBountiesSheet.bountyPool
        .take(PartyBountiesSheet.activeBountyCount)
        .map((b) => b.id)
        .toList();
    _flipController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _loadState();
  }

  @override
  void dispose() {
    _customForfeitController.dispose();
    _flipController.dispose();
    super.dispose();
  }

  Future<void> _loadState() async {
    try {
      final prefs = widget.preferences ?? await SharedPreferences.getInstance();
      final raw = prefs.getString(PartyBountiesSheet.storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final active = (decoded['activeIds'] as List?)
              ?.whereType<String>()
              .where(
                (id) => PartyBountiesSheet.bountyPool.any((b) => b.id == id),
              )
              .toList();
          final claimed =
              (decoded['claimedIds'] as List?)?.whereType<String>().toSet() ??
              <String>{};
          final custom =
              (decoded['customForfeits'] as List?)
                  ?.whereType<String>()
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty)
                  .toList() ??
              <String>[];
          final lifetime = (decoded['lifetimeClaimed'] as num?)?.toInt() ?? 0;

          if (!mounted) return;
          setState(() {
            _prefs = prefs;
            if (active != null && active.isNotEmpty) {
              _activeBountyIds = active;
            }
            _claimedBountyIds = claimed;
            _customForfeits = custom;
            _lifetimeClaimed = lifetime;
            _loaded = true;
          });
          return;
        }
      }
      if (!mounted) return;
      setState(() {
        _prefs = prefs;
        _loaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loaded = true);
    }
  }

  Future<void> _persistState() async {
    final payload = jsonEncode({
      'activeIds': _activeBountyIds,
      'claimedIds': _claimedBountyIds.toList(),
      'customForfeits': _customForfeits,
      'lifetimeClaimed': _lifetimeClaimed,
    });
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      _prefs = prefs;
      await prefs.setString(PartyBountiesSheet.storageKey, payload);
    } catch (_) {
      // Safe fallback when storage is unavailable.
    }
  }

  void _toggleBountyClaim(String id) {
    HapticFeedback.lightImpact();
    setState(() {
      if (_claimedBountyIds.contains(id)) {
        _claimedBountyIds.remove(id);
        if (_lifetimeClaimed > 0) _lifetimeClaimed -= 1;
      } else {
        _claimedBountyIds.add(id);
        _lifetimeClaimed += 1;
      }
    });
    _persistState();
  }

  void _rerollBounties() {
    HapticFeedback.mediumImpact();
    final poolIds = PartyBountiesSheet.bountyPool.map((b) => b.id).toList();
    final currentSet = _activeBountyIds.toSet();
    final others = poolIds.where((id) => !currentSet.contains(id)).toList()
      ..shuffle(_rng);
    final nextIds = <String>[];
    for (final id in others) {
      if (nextIds.length >= PartyBountiesSheet.activeBountyCount) break;
      nextIds.add(id);
    }
    if (nextIds.length < PartyBountiesSheet.activeBountyCount) {
      final fallback = List<String>.from(poolIds)..shuffle(_rng);
      for (final id in fallback) {
        if (!nextIds.contains(id)) nextIds.add(id);
        if (nextIds.length >= PartyBountiesSheet.activeBountyCount) break;
      }
    }
    setState(() {
      _activeBountyIds = nextIds;
      _claimedBountyIds.clear();
    });
    _persistState();
  }

  List<PartyForfeit> get _allForfeits {
    final custom = List.generate(_customForfeits.length, (i) {
      return PartyForfeit(
        id: 'custom_$i',
        emoji: '⭐',
        title: 'Custom House Dare',
        instruction: _customForfeits[i],
        category: 'CUSTOM',
        color: VibeColors.acidLime,
        isCustom: true,
      );
    });
    return [...custom, ...PartyBountiesSheet.builtInForfeits];
  }

  List<PartyForfeit> get _filteredForfeits {
    if (_selectedCategory == 'ALL') return _allForfeits;
    return _allForfeits.where((f) => f.category == _selectedCategory).toList();
  }

  Future<void> _flipCurrentCard() async {
    HapticFeedback.mediumImpact();
    if (_isCardFlipped) {
      try {
        await _flipController.reverse().orCancel;
      } on TickerCanceled {
        return;
      }
      if (!mounted) return;
      setState(() => _isCardFlipped = false);
      return;
    }

    setState(() => _isCardFlipped = true);
    try {
      await _flipController.forward(from: 0).orCancel;
    } on TickerCanceled {
      return;
    }
  }

  Future<void> _drawAnotherForfeit() async {
    final pool = _filteredForfeits;
    if (pool.isEmpty) return;
    HapticFeedback.mediumImpact();
    final nextIdx = pool.length == 1
        ? 0
        : (_currentForfeitIndex + 1 + _rng.nextInt(pool.length - 1)) %
              pool.length;
    setState(() {
      _currentForfeitIndex = nextIdx;
      _isCardFlipped = true;
    });
    try {
      await _flipController.forward(from: 0).orCancel;
    } on TickerCanceled {
      return;
    }
  }

  void _addCustomForfeit() {
    final text = _customForfeitController.text.trim();
    if (text.isEmpty) return;
    HapticFeedback.lightImpact();
    final clamped = text.length > 140 ? text.substring(0, 140) : text;
    setState(() {
      _customForfeits.insert(0, clamped);
      _selectedCategory = 'ALL';
      _currentForfeitIndex = 0;
      _isCardFlipped = true;
    });
    _customForfeitController.clear();
    _flipController.value = 1.0;
    _persistState();
  }

  void _removeCustomForfeit(int index) {
    HapticFeedback.selectionClick();
    setState(() {
      _customForfeits.removeAt(index);
      _currentForfeitIndex = 0;
    });
    _persistState();
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.88;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        14,
        14,
        14,
        MediaQuery.of(context).viewInsets.bottom + 18,
      ),
      child: Center(
        heightFactor: 1.0,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 520, maxHeight: maxHeight),
          child: CartoonCard(
            borderColor: _tabIndex == 0
                ? VibeColors.comingSoonViolet
                : VibeColors.hotMagenta,
            backgroundColor: VibeColors.bgElevated,
            glow: true,
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      _tabIndex == 0 ? '🎯' : '🔥',
                      style: const TextStyle(fontSize: 22),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _tabIndex == 0
                            ? 'Neon Session Bounties'
                            : "Loser's Neon Forfeit Deck",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: VibeColors.textMuted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _buildTabSwitcher(),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: _tabIndex == 0
                        ? _buildBountiesTab()
                        : _buildForfeitsTab(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTabSwitcher() {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 38,
            child: BouncyCartoonButton(
              key: const Key('bounties_tab_button'),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              borderRadius: 12,
              borderWidth: 2.5,
              backgroundColor: _tabIndex == 0
                  ? VibeColors.comingSoonViolet
                  : VibeColors.surfaceLight,
              borderColor: VibeColors.comingSoonViolet,
              onPressed: () => setState(() => _tabIndex = 0),
              child: Text(
                '🎯 BOUNTIES',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: _tabIndex == 0
                      ? VibeColors.bgDeep
                      : VibeColors.comingSoonViolet,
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
              key: const Key('forfeits_tab_button'),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              borderRadius: 12,
              borderWidth: 2.5,
              backgroundColor: _tabIndex == 1
                  ? VibeColors.hotMagenta
                  : VibeColors.surfaceLight,
              borderColor: VibeColors.hotMagenta,
              onPressed: () => setState(() => _tabIndex = 1),
              child: Text(
                '🔥 FORFEITS',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: _tabIndex == 1
                      ? VibeColors.textPrimary
                      : VibeColors.hotMagenta,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBountiesTab() {
    final activeBounties = _activeBountyIds
        .map(
          (id) => PartyBountiesSheet.bountyPool.firstWhere(
            (b) => b.id == id,
            orElse: () => PartyBountiesSheet.bountyPool.first,
          ),
        )
        .toList();
    final claimedHere = activeBounties
        .where((b) => _claimedBountyIds.contains(b.id))
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            NeonBadge(
              label: '$claimedHere/${activeBounties.length} CLAIMED',
              color: VibeColors.acidLime,
              filled: claimedHere == activeBounties.length,
            ),
            NeonBadge(
              label: 'TOTAL: $_lifetimeClaimed',
              color: VibeColors.warmGold,
            ),
            if (!_loaded)
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Tap any tabletop challenge to claim it during game night (offline local tracker).',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: VibeColors.textMuted,
          ),
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < activeBounties.length; i++) ...[
          _BountyTile(
            key: Key('bounty_card_${activeBounties[i].id}'),
            bounty: activeBounties[i],
            claimed: _claimedBountyIds.contains(activeBounties[i].id),
            onTap: () => _toggleBountyClaim(activeBounties[i].id),
          ),
          if (i < activeBounties.length - 1) const SizedBox(height: 8),
        ],
        const SizedBox(height: 12),
        BouncyCartoonButton(
          key: const Key('reroll_bounties_button'),
          height: 44,
          backgroundColor: VibeColors.surfaceLight,
          borderColor: VibeColors.comingSoonViolet,
          onPressed: _rerollBounties,
          child: const Text(
            '🔄 REROLL BOUNTIES',
            style: TextStyle(
              color: VibeColors.comingSoonViolet,
              fontWeight: FontWeight.w900,
              fontSize: 13,
              letterSpacing: 0.4,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildForfeitsTab() {
    final categories = const ['ALL', 'VOICE', 'TABLETOP', 'HYPE', 'CUSTOM'];
    final pool = _filteredForfeits;
    final current = pool.isEmpty
        ? null
        : pool[_currentForfeitIndex % pool.length];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: categories.map((cat) {
              final selected = _selectedCategory == cat;
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  selected: selected,
                  selectedColor: VibeColors.hotMagenta,
                  backgroundColor: VibeColors.bgDeep,
                  side: BorderSide(
                    color: selected
                        ? VibeColors.hotMagenta
                        : VibeColors.surfaceLight,
                    width: 2,
                  ),
                  label: Text(
                    cat,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: selected
                          ? VibeColors.textPrimary
                          : VibeColors.textMuted,
                    ),
                  ),
                  onSelected: (_) {
                    setState(() {
                      _selectedCategory = cat;
                      _currentForfeitIndex = 0;
                      _isCardFlipped = false;
                      _flipController.value = 0;
                    });
                  },
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 10),
        if (current == null)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: VibeColors.bgDeep,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: VibeColors.surfaceLight, width: 2.5),
            ),
            child: const Text(
              'No custom forfeits yet! Add your own safe house dare below.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: VibeColors.textMuted,
              ),
            ),
          )
        else
          GestureDetector(
            key: const Key('forfeit_flip_card'),
            onTap: _flipCurrentCard,
            child: AnimatedBuilder(
              animation: _flipController,
              builder: (context, _) {
                final value = _flipController.value;
                final angle = value * math.pi;
                final showBack = value >= 0.5;
                final transform = Matrix4.identity()
                  ..setEntry(3, 2, 0.0014)
                  ..rotateY(showBack ? angle - math.pi : angle);

                return Transform(
                  alignment: Alignment.center,
                  transform: transform,
                  child: showBack
                      ? _ForfeitBackFace(forfeit: current)
                      : _ForfeitFrontFace(
                          category: _selectedCategory,
                          poolSize: pool.length,
                        ),
                );
              },
            ),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: BouncyCartoonButton(
                key: const Key('flip_forfeit_button'),
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                backgroundColor: VibeColors.hotMagenta,
                enabled: current != null,
                onPressed: _flipCurrentCard,
                child: Text(
                  _isCardFlipped ? 'HIDE CARD' : 'FLIP CARD',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: VibeColors.textPrimary,
                    fontWeight: FontWeight.w900,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: BouncyCartoonButton(
                key: const Key('draw_forfeit_button'),
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                backgroundColor: VibeColors.warmGold,
                enabled: pool.isNotEmpty,
                onPressed: _drawAnotherForfeit,
                child: const Text(
                  '🎲 DRAW ANOTHER',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: VibeColors.bgDeep,
                    fontWeight: FontWeight.w900,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'Add Custom Local Forfeit (safe & party-friendly!):',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w900,
            color: VibeColors.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('custom_forfeit_input'),
                controller: _customForfeitController,
                maxLength: 140,
                decoration: const InputDecoration(
                  counterText: '',
                  hintText: 'e.g. Talk in rhymes for 1 round...',
                ),
                onSubmitted: (_) => _addCustomForfeit(),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 72,
              height: 48,
              child: BouncyCartoonButton(
                key: const Key('add_custom_forfeit_button'),
                padding: EdgeInsets.zero,
                backgroundColor: VibeColors.acidLime,
                onPressed: _addCustomForfeit,
                child: const Text(
                  'ADD',
                  style: TextStyle(
                    color: VibeColors.bgDeep,
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          ],
        ),
        if (_customForfeits.isNotEmpty) ...[
          const SizedBox(height: 10),
          for (var i = 0; i < _customForfeits.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: VibeColors.bgDeep,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: VibeColors.acidLime.withValues(alpha: 0.6),
                    width: 2,
                  ),
                ),
                child: Row(
                  children: [
                    const Text('⭐', style: TextStyle(fontSize: 15)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _customForfeits[i],
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _removeCustomForfeit(i),
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: VibeColors.danger,
                        size: 19,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _BountyTile extends StatelessWidget {
  const _BountyTile({
    super.key,
    required this.bounty,
    required this.claimed,
    required this.onTap,
  });

  final PartyBounty bounty;
  final bool claimed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = claimed ? VibeColors.acidLime : bounty.color;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: claimed
                ? VibeColors.acidLime.withValues(alpha: 0.14)
                : VibeColors.bgDeep,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor, width: claimed ? 3 : 2.2),
          ),
          child: Row(
            children: [
              Text(bounty.emoji, style: const TextStyle(fontSize: 22)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            bounty.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: claimed
                                  ? VibeColors.acidLime
                                  : VibeColors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        NeonBadge(label: bounty.tag, color: borderColor),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      bounty.description,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: VibeColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                claimed
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: claimed ? VibeColors.acidLime : VibeColors.textMuted,
                size: 24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ForfeitFrontFace extends StatelessWidget {
  const _ForfeitFrontFace({required this.category, required this.poolSize});

  final String category;
  final int poolSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 158),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2B123A), Color(0xFF15192B)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: VibeColors.hotMagenta, width: 3),
        boxShadow: const [
          BoxShadow(
            color: VibeColors.borderDark,
            offset: Offset(0, 5),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('🔥', style: TextStyle(fontSize: 36)),
          const SizedBox(height: 8),
          const Text(
            "LOSER'S FATE CARD",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.7,
              color: VibeColors.hotMagenta,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Tap to reveal from $poolSize $category dares',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: VibeColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _ForfeitBackFace extends StatelessWidget {
  const _ForfeitBackFace({required this.forfeit});

  final PartyForfeit forfeit;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 158),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: forfeit.color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: forfeit.color, width: 3),
        boxShadow: const [
          BoxShadow(
            color: VibeColors.borderDark,
            offset: Offset(0, 5),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          NeonBadge(
            label: forfeit.category,
            color: forfeit.color,
            filled: true,
          ),
          const SizedBox(height: 8),
          Text(forfeit.emoji, style: const TextStyle(fontSize: 28)),
          const SizedBox(height: 4),
          Text(
            forfeit.title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              color: forfeit.color,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            forfeit.instruction,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: VibeColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Always safe & skippable — party vibes only!',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: VibeColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
