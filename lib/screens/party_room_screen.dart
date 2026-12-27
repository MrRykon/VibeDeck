import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../games/dominoes_game.dart';
import '../models/party_room.dart';
import '../models/player_profile.dart';
import '../services/firebase_party_service.dart';
import '../services/profile_storage_service.dart';
import '../theme/vibe_theme.dart';
import '../widgets/cartoon_widgets.dart';

/// Entry intent when opening [PartyRoomScreen].
enum PartyRoomEntryMode { host, join }

/// Handles hosting or joining a 4-character Party Room via Firebase Realtime
/// Database, displaying the live lobby, and transitioning straight into the
/// synced Dominoes board once the host taps Start.
class PartyRoomScreen extends StatefulWidget {
  const PartyRoomScreen({
    super.key,
    required this.entryMode,
    required this.profileService,
    required this.partyService,
  });

  final PartyRoomEntryMode entryMode;
  final ProfileStorageService profileService;
  final FirebasePartyService partyService;

  @override
  State<PartyRoomScreen> createState() => _PartyRoomScreenState();
}

class _PartyRoomScreenState extends State<PartyRoomScreen> {
  final TextEditingController _codeController = TextEditingController();
  StreamSubscription<PartyRoomState?>? _roomSub;

  PartyRoomState? _activeRoom;
  String? _errorText;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    if (widget.entryMode == PartyRoomEntryMode.host &&
        widget.partyService.isReady) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _hostRoom());
    }
  }

  @override
  void dispose() {
    _roomSub?.cancel();
    final room = _activeRoom;
    if (room != null) {
      widget.partyService.closeOrLeaveRoom(room.roomCode);
    }
    _codeController.dispose();
    super.dispose();
  }

  void _subscribe(String roomCode) {
    _roomSub?.cancel();
    _roomSub = widget.partyService.watchRoom(roomCode).listen((room) {
      if (!mounted) return;
      if (room == null) {
        setState(() {
          _activeRoom = null;
          _errorText = 'The room was closed by the host.';
        });
        return;
      }
      setState(() => _activeRoom = room);
    });
  }

  Future<void> _hostRoom() async {
    setState(() {
      _isBusy = true;
      _errorText = null;
    });
    try {
      final created = await widget.partyService.hostRoom(
        hostProfile: widget.profileService.profile,
      );
      if (!mounted) return;
      setState(() {
        _activeRoom = created;
        _isBusy = false;
      });
      _subscribe(created.roomCode);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorText = '$error';
        _isBusy = false;
      });
    }
  }

  Future<void> _joinRoom() async {
    final code = _codeController.text.trim().toUpperCase();
    if (!FirebasePartyService.isValidRoomCode(code)) {
      setState(() {
        _errorText =
            'Enter a valid 4-character code (letters A-Z, numbers 0-9).';
      });
      return;
    }

    setState(() {
      _isBusy = true;
      _errorText = null;
    });
    try {
      final joined = await widget.partyService.joinRoom(
        rawCode: code,
        playerProfile: widget.profileService.profile,
      );
      if (!mounted) return;
      setState(() {
        _activeRoom = joined;
        _isBusy = false;
      });
      _subscribe(joined.roomCode);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorText = '$error';
        _isBusy = false;
      });
    }
  }

  Future<void> _closeOrLeave() async {
    final room = _activeRoom;
    _activeRoom = null;
    await _roomSub?.cancel();
    if (room != null) {
      await widget.partyService.closeOrLeaveRoom(room.roomCode);
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _startMatch() async {
    final room = _activeRoom;
    if (room == null) return;
    setState(() {
      _isBusy = true;
      _errorText = null;
    });
    try {
      await widget.partyService.startDominoesRound(room.roomCode);
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorText = '$error');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = _activeRoom;
    if (room != null &&
        (room.status == PartyRoomStatus.playing ||
            room.status == PartyRoomStatus.finished)) {
      return DominoesBoardScreen.partyRoom(
        roomCode: room.roomCode,
        partyRoom: room,
        localUid: widget.partyService.currentUid,
        partyService: widget.partyService,
        profileService: widget.profileService,
      );
    }

    return VibeScaffoldBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(
            widget.entryMode == PartyRoomEntryMode.host
                ? 'Host Party Room'
                : 'Join Party Room',
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: ListenableBuilder(
                listenable: widget.partyService,
                builder: (context, _) {
                  if (!widget.partyService.isReady) {
                    return _buildSetupPlaceholder();
                  }
                  if (room != null) {
                    return _buildLobby(room);
                  }
                  if (widget.entryMode == PartyRoomEntryMode.join) {
                    return _buildJoinForm();
                  }
                  return _buildHostStarter();
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSetupPlaceholder() {
    final message =
        widget.partyService.statusMessage ??
        'Drop in your Firebase config files to activate online Party Rooms.';
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        CartoonCard(
          borderColor: VibeColors.warmGold,
          glow: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.cloud_off_rounded,
                    color: VibeColors.warmGold,
                    size: 28,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Firebase Setup Required',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  NeonBadge(label: 'SPARK TIER', color: VibeColors.warmGold),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                message,
                style: const TextStyle(
                  color: VibeColors.textMuted,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              const _ChecklistStep(
                number: '1',
                text: 'Enable Anonymous Authentication & Realtime Database in your Firebase Console.',
              ),
              const _ChecklistStep(
                number: '2',
                text: 'Replace android/app/google-services.json, ios/Runner/GoogleService-Info.plist, and lib/config/firebase_options.dart.',
              ),
              const _ChecklistStep(
                number: '3',
                text: 'Deploy firebase/database.rules.json to lock rooms to auth.uid & index lastUpdated.',
              ),
              const SizedBox(height: 12),
              const Text(
                'Auto-cleanup is already wired: rooms delete on host exit, '
                'disconnect, or automatically recycle after 2 hours!',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: VibeColors.acidLime,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (widget.entryMode == PartyRoomEntryMode.join)
          _buildJoinCardContent(isPreviewOnly: true),
        const SizedBox(height: 16),
        BouncyCartoonButton(
          backgroundColor: VibeColors.electricCyan,
          onPressed: () {
            widget.partyService.initializeAndSignInAnonymously();
          },
          child: const Text(
            'RETRY CONNECTION',
            style: TextStyle(
              color: VibeColors.bgDeep,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.6,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHostStarter() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: CartoonCard(
        borderColor: VibeColors.electricCyan,
        glow: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Create a live 4-character Party Room',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 10),
            if (_errorText != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  _errorText!,
                  style: const TextStyle(
                    color: VibeColors.danger,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            BouncyCartoonButton(
              backgroundColor: VibeColors.electricCyan,
              enabled: !_isBusy,
              onPressed: _hostRoom,
              child: Text(
                _isBusy ? 'CREATING ROOM...' : 'GENERATE ROOM CODE',
                style: const TextStyle(
                  color: VibeColors.bgDeep,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildJoinForm() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [_buildJoinCardContent(isPreviewOnly: false)],
    );
  }

  Widget _buildJoinCardContent({required bool isPreviewOnly}) {
    return CartoonCard(
      borderColor: VibeColors.hotMagenta,
      glow: !isPreviewOnly,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.pin_rounded,
                color: VibeColors.hotMagenta,
                size: 26,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Enter 4-Character Code',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                ),
              ),
              if (isPreviewOnly)
                const NeonBadge(label: 'PREVIEW', color: VibeColors.textMuted),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _codeController,
            textCapitalization: TextCapitalization.characters,
            maxLength: 4,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9]')),
              TextInputFormatter.withFunction(
                (oldVal, newVal) =>
                    newVal.copyWith(text: newVal.text.toUpperCase()),
              ),
            ],
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w900,
              letterSpacing: 10,
              color: VibeColors.electricCyan,
            ),
            decoration: const InputDecoration(
              counterText: '',
              hintText: 'ABCD',
              hintStyle: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                letterSpacing: 10,
                color: VibeColors.surfaceLight,
              ),
            ),
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 10),
            Text(
              _errorText!,
              style: const TextStyle(
                color: VibeColors.danger,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 14),
          BouncyCartoonButton(
            backgroundColor: VibeColors.hotMagenta,
            enabled: !_isBusy && !isPreviewOnly,
            onPressed: isPreviewOnly ? null : _joinRoom,
            child: Text(
              _isBusy ? 'JOINING...' : 'JOIN PARTY ROOM',
              style: const TextStyle(
                color: VibeColors.textPrimary,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLobby(PartyRoomState room) {
    final isHost = room.hostId == widget.partyService.currentUid;
    final players = room.orderedPlayers;
    final canStart = isHost && players.length >= 2 && !_isBusy;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      children: [
        CartoonCard(
          borderColor: VibeColors.electricCyan,
          glow: true,
          child: Column(
            children: [
              const Text(
                'ROOM CODE',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2.0,
                  color: VibeColors.textMuted,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    room.roomCode,
                    style: const TextStyle(
                      fontSize: 42,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 10,
                      color: VibeColors.electricCyan,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy room code',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: room.roomCode));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Copied room code ${room.roomCode}!'),
                        ),
                      );
                    },
                    icon: const Icon(
                      Icons.copy_rounded,
                      color: VibeColors.warmGold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Dominoes • ${players.length}/4 Players Joined',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: VibeColors.acidLime,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ...players.map((p) {
          final isRoomHost = p.uid == room.hostId;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: CartoonCard(
              borderColor: isRoomHost
                  ? VibeColors.warmGold
                  : VibeColors.surfaceLight,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  NeonAvatarBadge(
                    avatar: PresetAvatars.byId(p.avatar),
                    size: 46,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      p.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  if (isRoomHost)
                    const NeonBadge(
                      label: 'HOST',
                      color: VibeColors.warmGold,
                      filled: true,
                    ),
                ],
              ),
            ),
          );
        }),
        if (_errorText != null) ...[
          const SizedBox(height: 8),
          Text(
            _errorText!,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: VibeColors.danger,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (isHost)
          BouncyCartoonButton(
            backgroundColor: VibeColors.acidLime,
            enabled: canStart,
            onPressed: canStart ? _startMatch : null,
            child: Text(
              players.length < 2
                  ? 'WAITING FOR 2ND PLAYER...'
                  : 'START DOMINOES MATCH',
              style: const TextStyle(
                color: VibeColors.bgDeep,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.6,
              ),
            ),
          )
        else
          const CartoonCard(
            borderColor: VibeColors.surfaceLight,
            child: Text(
              'Waiting for the host to start Dominoes...',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: VibeColors.textMuted,
              ),
            ),
          ),
        const SizedBox(height: 12),
        BouncyCartoonButton(
          backgroundColor: VibeColors.danger,
          onPressed: _closeOrLeave,
          child: Text(
            isHost ? 'CLOSE ROOM (DELETE)' : 'LEAVE ROOM',
            style: const TextStyle(
              color: VibeColors.textPrimary,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.6,
            ),
          ),
        ),
      ],
    );
  }
}

class _ChecklistStep extends StatelessWidget {
  const _ChecklistStep({required this.number, required this.text});

  final String number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: VibeColors.warmGold,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: VibeColors.borderDark, width: 2),
            ),
            child: Text(
              number,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: VibeColors.bgDeep,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: VibeColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
