import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../games/dominoes_game.dart';
import '../models/player_profile.dart';
import '../services/profile_storage_service.dart';
import '../theme/vibe_theme.dart';
import '../widgets/cartoon_widgets.dart';

/// Welcome & device-linked onboarding experience.
///
/// Handles all 3 launch cases:
/// 1. [OnboardingMode.firstTime]: First launch ever on this device — asks to
///    create a non-transferable device-linked profile.
/// 2. [OnboardingMode.reinstallRecognized]: App was deleted & reinstalled, and
///    the hardware device vault detected the old profile — lets the player
///    choose between restoring the old profile or replacing it with a new one.
/// 3. [OnboardingMode.returningActive]: Normal return launch on an active
///    install — shows a sleek "Welcome Back" lounge card with quick play hooks.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    super.key,
    required this.onboardingStatus,
    required this.profileService,
    required this.onContinueToHub,
    this.onQuickSoloBots,
  });

  final OnboardingStatus onboardingStatus;
  final ProfileStorageService profileService;
  final VoidCallback onContinueToHub;
  final VoidCallback? onQuickSoloBots;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final TextEditingController _nameController = TextEditingController();
  final math.Random _rng = math.Random();

  static const _randomPrefixes = [
    'Neon',
    'Turbo',
    'Cyber',
    'Volt',
    'Disco',
    'Astro',
    'Mega',
    'Pixel',
  ];
  static const _randomSuffixes = [
    'Fox',
    'Slammer',
    'Nova',
    'King',
    'Ace',
    'Ghost',
    'Spark',
    'Wizard',
  ];

  late String _selectedAvatarId;
  late String _selectedTitle;
  bool _showCreateForm = false;
  bool _isSaving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _selectedAvatarId = PresetAvatars.all.first.id;
    _selectedTitle = VibeTitles.all.first;
    _showCreateForm = widget.onboardingStatus.mode == OnboardingMode.firstTime;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _pickRandomName() {
    HapticFeedback.selectionClick();
    final prefix = _randomPrefixes[_rng.nextInt(_randomPrefixes.length)];
    final suffix = _randomSuffixes[_rng.nextInt(_randomSuffixes.length)];
    setState(() {
      _nameController.text = '$prefix$suffix';
      _errorText = null;
    });
  }

  Future<void> _handleCreateProfile() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = 'Pick a display name first (or tap Random)!');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });
    await widget.profileService.createNewDeviceProfile(
      displayName: name,
      avatarId: _selectedAvatarId,
      vibeTitle: _selectedTitle,
      deviceTag: widget.onboardingStatus.deviceTag,
    );
    HapticFeedback.mediumImpact();
    if (!mounted) return;
    widget.onContinueToHub();
  }

  Future<void> _handleRestoreOldProfile() async {
    final oldProfile = widget.onboardingStatus.recognizedProfile;
    if (oldProfile == null) return;
    setState(() => _isSaving = true);
    await widget.profileService.restoreRecognizedProfile(oldProfile);
    HapticFeedback.mediumImpact();
    if (!mounted) return;
    widget.onContinueToHub();
  }

  @override
  Widget build(BuildContext context) {
    final mode = widget.onboardingStatus.mode;

    return VibeScaffoldBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
                child: Column(
                  children: [
                    _buildBrandHeader(),
                    const SizedBox(height: 16),
                    if (_showCreateForm)
                      _buildCreateProfileCard(
                        replacingProfile:
                            mode == OnboardingMode.reinstallRecognized
                            ? widget.onboardingStatus.recognizedProfile
                            : null,
                      )
                    else if (mode == OnboardingMode.reinstallRecognized &&
                        widget.onboardingStatus.recognizedProfile != null)
                      _buildReinstallRecognizedCard(
                        widget.onboardingStatus.recognizedProfile!,
                      )
                    else
                      _buildReturningWelcomeCard(
                        widget.onboardingStatus.recognizedProfile ??
                            widget.profileService.profile,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBrandHeader() {
    return Column(
      children: [
        const Text(
          'VibeDeck',
          style: TextStyle(
            fontSize: 36,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.8,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            NeonBadge(
              label: widget.onboardingStatus.deviceTag,
              color: VibeColors.electricCyan,
              icon: Icons.smartphone_rounded,
            ),
            const NeonBadge(
              label: 'LOCKED TO THIS DEVICE',
              color: VibeColors.acidLime,
              icon: Icons.lock_rounded,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildReinstallRecognizedCard(PlayerProfile oldProfile) {
    final dominoStats = oldProfile.statsFor(DominoesGame.gameId);
    return CartoonCard(
      borderColor: VibeColors.warmGold,
      glow: true,
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const NeonBadge(
            label: 'DEVICE RECOGNIZED!',
            color: VibeColors.warmGold,
            icon: Icons.verified_user_rounded,
            filled: true,
          ),
          const SizedBox(height: 12),
          const Text(
            'We found your old VibeDeck profile on this device!',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          const Text(
            'Profiles stay bound to this hardware even after deleting and '
            'reinstalling the app. Want to keep playing with your old profile '
            'or replace it with a brand-new one?',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: VibeColors.textMuted,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: VibeColors.bgDeep,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: oldProfile.avatar.accentColor,
                width: 2.5,
              ),
            ),
            child: Row(
              children: [
                NeonAvatarBadge(avatar: oldProfile.avatar, size: 58),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        oldProfile.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        '${oldProfile.vibeTitle} • ${oldProfile.vibeRank}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: VibeColors.electricCyan,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${oldProfile.globalLifetimePoints} pts • '
                        '${dominoStats.wins}W / ${dominoStats.gamesPlayed}G • '
                        'Skin: ${oldProfile.tileSkin.name}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: VibeColors.warmGold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          BouncyCartoonButton(
            backgroundColor: VibeColors.acidLime,
            enabled: !_isSaving,
            onPressed: _handleRestoreOldProfile,
            child: Text(
              'USE OLD PROFILE (${oldProfile.displayName.toUpperCase()})',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: VibeColors.bgDeep,
                fontWeight: FontWeight.w900,
                fontSize: 13.5,
                letterSpacing: 0.4,
              ),
            ),
          ),
          const SizedBox(height: 10),
          BouncyCartoonButton(
            backgroundColor: VibeColors.hotMagenta,
            enabled: !_isSaving,
            onPressed: () {
              setState(() {
                _showCreateForm = true;
                _errorText = null;
              });
            },
            child: const Text(
              'CREATE NEW PROFILE (REPLACES OLD)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: VibeColors.textPrimary,
                fontWeight: FontWeight.w900,
                fontSize: 13,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCreateProfileCard({PlayerProfile? replacingProfile}) {
    final selectedAvatar = PresetAvatars.byId(_selectedAvatarId);
    return CartoonCard(
      borderColor: VibeColors.electricCyan,
      glow: true,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: NeonBadge(
              label: replacingProfile != null
                  ? 'REPLACE DEVICE PROFILE'
                  : 'FIRST TIME SETUP',
              color: replacingProfile != null
                  ? VibeColors.hotMagenta
                  : VibeColors.electricCyan,
              icon: replacingProfile != null
                  ? Icons.swap_horiz_rounded
                  : Icons.auto_awesome_rounded,
              filled: true,
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              replacingProfile != null
                  ? 'Create a New Profile'
                  : 'Welcome to the Party!',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Your profile is permanently linked to this device (cannot transfer '
            'to another phone). No email or login required!',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: VibeColors.textMuted,
            ),
          ),
          if (replacingProfile != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: VibeColors.danger.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: VibeColors.danger, width: 2),
              ),
              child: Text(
                'Saving a new profile permanently replaces '
                '"${replacingProfile.displayName}" (${replacingProfile.globalLifetimePoints} pts) '
                'on this device.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: VibeColors.warmGold,
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Center(
            child: NeonAvatarBadge(
              avatar: selectedAvatar,
              size: 68,
              borderColorOverride: selectedAvatar.accentColor,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _nameController,
                  maxLength: 20,
                  decoration: const InputDecoration(
                    counterText: '',
                    labelText: 'Your Display Name',
                    hintText: 'e.g. NeonKing',
                    prefixIcon: Icon(
                      Icons.badge_rounded,
                      color: VibeColors.electricCyan,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 66,
                height: 50,
                child: BouncyCartoonButton(
                  padding: EdgeInsets.zero,
                  backgroundColor: VibeColors.warmGold,
                  onPressed: _pickRandomName,
                  child: const Text('🎲', style: TextStyle(fontSize: 22)),
                ),
              ),
            ],
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 8),
            Text(
              _errorText!,
              style: const TextStyle(
                color: VibeColors.danger,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
          const SizedBox(height: 14),
          const Text(
            'Pick Your Avatar',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w900,
              color: VibeColors.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 0.80,
            ),
            itemCount: PresetAvatars.all.length,
            itemBuilder: (context, index) {
              final avatar = PresetAvatars.all[index];
              final selected = avatar.id == _selectedAvatarId;
              return GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _selectedAvatarId = avatar.id);
                },
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: selected
                        ? avatar.accentColor.withValues(alpha: 0.18)
                        : VibeColors.bgDeep,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected
                          ? avatar.accentColor
                          : VibeColors.surfaceLight,
                      width: selected ? 3 : 2,
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          avatar.emoji,
                          style: const TextStyle(fontSize: 24),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          avatar.label.split(' ').last,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: selected
                                ? avatar.accentColor
                                : VibeColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          const Text(
            'Starter Vibe Title',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w900,
              color: VibeColors.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: VibeTitles.all.map((title) {
              final selected = title == _selectedTitle;
              return ChoiceChip(
                selected: selected,
                selectedColor: VibeColors.electricCyan,
                backgroundColor: VibeColors.bgDeep,
                side: BorderSide(
                  color: selected
                      ? VibeColors.electricCyan
                      : VibeColors.surfaceLight,
                  width: 2,
                ),
                label: Text(
                  title,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: selected
                        ? VibeColors.bgDeep
                        : VibeColors.textPrimary,
                  ),
                ),
                onSelected: (_) {
                  HapticFeedback.selectionClick();
                  setState(() => _selectedTitle = title);
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
          BouncyCartoonButton(
            backgroundColor: replacingProfile != null
                ? VibeColors.hotMagenta
                : VibeColors.acidLime,
            enabled: !_isSaving,
            onPressed: _handleCreateProfile,
            child: Text(
              replacingProfile != null
                  ? 'REPLACE WITH NEW PROFILE'
                  : 'CREATE DEVICE PROFILE',
              style: TextStyle(
                color: replacingProfile != null
                    ? VibeColors.textPrimary
                    : VibeColors.bgDeep,
                fontWeight: FontWeight.w900,
                fontSize: 14.5,
                letterSpacing: 0.5,
              ),
            ),
          ),
          if (replacingProfile != null) ...[
            const SizedBox(height: 10),
            BouncyCartoonButton(
              height: 42,
              padding: EdgeInsets.zero,
              backgroundColor: VibeColors.surfaceLight,
              borderColor: VibeColors.warmGold,
              onPressed: () {
                setState(() => _showCreateForm = false);
              },
              child: const Text(
                'BACK TO OLD PROFILE',
                style: TextStyle(
                  color: VibeColors.warmGold,
                  fontWeight: FontWeight.w900,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReturningWelcomeCard(PlayerProfile profile) {
    final dominoStats = profile.statsFor(DominoesGame.gameId);
    return CartoonCard(
      borderColor: profile.avatar.accentColor,
      glow: true,
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
          NeonBadge(
            label: profile.vibeRank.toUpperCase(),
            color: VibeColors.warmGold,
            icon: Icons.military_tech_rounded,
            filled: true,
          ),
          const SizedBox(height: 14),
          NeonAvatarBadge(
            avatar: profile.avatar,
            size: 80,
            borderColorOverride: profile.avatar.accentColor,
          ),
          const SizedBox(height: 12),
          Text(
            'Welcome back, ${profile.displayName}!',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text(
            profile.vibeTitle,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: profile.avatar.accentColor,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _MiniWelcomeStat(
                label: 'Trophies',
                value: '${profile.globalLifetimePoints}',
                color: VibeColors.warmGold,
              ),
              const SizedBox(width: 8),
              _MiniWelcomeStat(
                label: 'Wins',
                value: '${dominoStats.wins}',
                color: VibeColors.acidLime,
              ),
              const SizedBox(width: 8),
              _MiniWelcomeStat(
                label: 'Streak',
                value: '${dominoStats.bestStreak}',
                color: VibeColors.hotMagenta,
              ),
            ],
          ),
          const SizedBox(height: 20),
          BouncyCartoonButton(
            backgroundColor: VibeColors.electricCyan,
            onPressed: widget.onContinueToHub,
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'ENTER PARTY HUB',
                  style: TextStyle(
                    color: VibeColors.bgDeep,
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    letterSpacing: 0.6,
                  ),
                ),
                SizedBox(width: 6),
                Icon(
                  Icons.play_arrow_rounded,
                  color: VibeColors.bgDeep,
                  size: 22,
                ),
              ],
            ),
          ),
          if (widget.onQuickSoloBots != null) ...[
            const SizedBox(height: 10),
            BouncyCartoonButton(
              height: 46,
              padding: EdgeInsets.zero,
              backgroundColor: VibeColors.acidLime,
              onPressed: widget.onQuickSoloBots,
              child: const Text(
                'QUICK SOLO vs BOTS 🤖',
                style: TextStyle(
                  color: VibeColors.bgDeep,
                  fontWeight: FontWeight.w900,
                  fontSize: 13.5,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniWelcomeStat extends StatelessWidget {
  const _MiniWelcomeStat({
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
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: VibeColors.bgDeep,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.75), width: 2.5),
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
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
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
