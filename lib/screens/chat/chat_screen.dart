import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../core/widgets/avatar_widget.dart';
import '../../core/widgets/circle_icon_button.dart';
import '../../core/widgets/game_court.dart';
import '../../core/widgets/raised.dart';
import '../../core/scene/camera.dart';
import '../../core/scene/moving.dart';
import '../../core/scene/pictures.dart';
import '../../core/theme/tokens.dart';
import '../../core/mock_data.dart';
import '../../core/models/tournament.dart';
import '../../core/services/plan_service.dart';
import '../../core/widgets/emoji_panel.dart';
import '../../core/widgets/plan_limit_sheet.dart';
import '../../core/widgets/safety_menu.dart';
import '../../app/controllers/app_controller.dart';
import '../../core/navigation.dart';

// ─── Screen ───────────────────────────────────────────────────────────────────
// Arguments: Map with keys:
//   'type'    → 'game' | 'friend' | 'tournament'
//   'gameId'  → String (when type == 'game')
//   'userId'  → String (when type == 'friend')
//   'tournamentId' → String (when type == 'tournament')
//   'title'   → String (display name)

/// firestore.rules rejects a longer message.
const _maxLength = 4000;

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final AppController _store;
  late final Map<String, dynamic> _args;
  late final String _type;
  late final String _id;
  late final String _title;
  Worker? _markRead;

  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _inputFocus = FocusNode();

  /// Whether the emojis are open, which take the place of the keyboard.
  bool _emojisOpen = false;

  @override
  void initState() {
    super.initState();
    _store = AppController.to;
    _args  = Get.arguments as Map<String, dynamic>;
    _type  = _args['type'] as String? ?? 'game';
    _id    = (_args['gameId'] ?? _args['userId'] ?? _args['tournamentId'] ?? '') as String;
    _title = _args['title'] as String? ?? '';
    _store.openChat = _id;
    _inputFocus.addListener(() {
      if (_inputFocus.hasFocus) _closeEmojis();
    });
    // Subscribe to Firestore for this thread so messages from other
    // devices arrive live. Idempotent — safe to call repeatedly.
    _store.ensureChatSubscribed(
      gameId: _type == 'game' ? _id : null,
      friendUid: _type == 'friend' ? _id : null,
      tournamentId: _type == 'tournament' ? _id : null,
    );
    _markRead = ever(_store.chatsOf(_type), (_) => _markSeen());
    // Messages already here are read now, and new ones as they arrive.
    // After the frame, because the home badge can't rebuild during a build.
    WidgetsBinding.instance.addPostFrameCallback((_) => _markSeen());
  }

  void _markSeen() => _store.markChatRead(_type, _id);

  @override
  void dispose() {
    if (_store.openChat == _id) _store.openChat = null;
    _markRead?.dispose();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _closeEmojis() {
    if (_emojisOpen) setState(() => _emojisOpen = false);
  }

  void _toggleEmojis() {
    if (_emojisOpen) {
      _inputFocus.requestFocus(); // which closes them
      return;
    }
    _inputFocus.unfocus();
    setState(() => _emojisOpen = true);
    _scrollToEnd();
  }

  void _send() {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty) return;
    if (_type == 'friend' &&
        _store.isNewFriendChat(_id) &&
        !PlanService.instance.allows(LimitedAction.chat, _id)) {
      showPlanLimitSheet(LimitedAction.chat);
      return;
    }
    HapticFeedback.selectionClick();
    switch (_type) {
      case 'friend':
        _store.sendFriendMessage(_id, text);
      case 'tournament':
        _store.sendTournamentMessage(_id, text);
      default:
        _store.sendGameMessage(_id, text);
    }
    _inputCtrl.clear();
    _scrollToEnd();
  }

  void _scrollToEnd() {
    // After the frame, because the list is about to change.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    final input = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _InputBar(
          ctrl: _inputCtrl,
          focus: _inputFocus,
          onSend: _send,
          emojisOpen: _emojisOpen,
          onToggleEmojis: _toggleEmojis,
          bottom: _emojisOpen ? 0 : bottom,
        ),
        if (_emojisOpen)
          EmojiPanel(
            ctrl: _inputCtrl,
            maxLength: _maxLength,
            keyboardHeight: MediaQuery.of(context).viewInsets.bottom,
          ),
      ],
    );
    return PopScope(
      // Android's back button closes the emojis first. An iPhone has only the
      // swipe, which should always leave the chat.
      canPop: !_emojisOpen || defaultTargetPlatform == TargetPlatform.iOS,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeEmojis();
      },
      child: Scaffold(
        backgroundColor: AppColors.paper,
        body: Column(
          children: [
            _ChatHeader(title: _title, type: _type, id: _id, store: _store),
            Expanded(
              child: CustomPaint(
                painter: const _CourtFloor(),
                child: _MessageList(store: _store, type: _type, id: _id, scrollCtrl: _scrollCtrl),
              ),
            ),
            if (_type != 'friend') input else
              Obx(() => _store.friendsLoaded.value && !_store.isFriend(_id)
                  ? _NotFriends(name: _title, bottom: bottom)
                  : input),
          ],
        ),
      ),
    );
  }
}

// ─── Header ───────────────────────────────────────────────────────────────────

class _ChatHeader extends StatelessWidget {
  const _ChatHeader({required this.title, required this.type, required this.id, required this.store});
  final String title;
  final String type;
  final String id;
  final AppController store;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.blue900, AppColors.blue850],
        ),
        boxShadow: [
          BoxShadow(color: Color(0x3318213F), blurRadius: 14, offset: Offset(0, 8)),
          BoxShadow(color: Color(0xFF111B42), offset: Offset(0, 4)),
        ],
      ),
      padding: EdgeInsets.fromLTRB(16, top + 8, 16, 8),
      child: Row(
        children: [
          PageBackButton(),
          const SizedBox(width: 12),
          _HeaderPicture(type: type, id: id, store: store),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppFonts.body(15, color: Colors.white, weight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                Obx(() {
                  final count = store.chatsOf(type)[id]?.length ?? 0;
                  return Text(
                    switch (type) {
                      'friend' => 'Direct message',
                      'tournament' => 'Organiser and players',
                      _ => '$count messages',
                    },
                    style: AppFonts.body(11, color: Colors.white.withOpacity(0.75)),
                  );
                }),
              ],
            ),
          ),
          if (type == 'friend')
            SafetyMenuButton(
              uid: id, name: title, color: Colors.white, onBlocked: goBack),
        ],
      ),
    );
  }
}

/// What the chat is about: the friend, the game's court, or a trophy.
class _HeaderPicture extends StatelessWidget {
  const _HeaderPicture({required this.type, required this.id, required this.store});
  final String type;
  final String id;
  final AppController store;

  static const _size = Size(84, 60);

  @override
  Widget build(BuildContext context) {
    switch (type) {
      case 'friend':
        final p = playerById(id);
        return Raised(
          radius: 24,
          depth: 4,
          padding: const EdgeInsets.all(2),
          child: p == null
              ? const CircleAvatar(radius: 22, backgroundColor: AppColors.mist)
              : AvatarWidget(player: p, size: 44),
        );
      case 'tournament':
        return const TurningTrophy(size: Size(46, 56));
      default:
        return Obx(() {
          final game = store.gameById(id);
          return game == null
              ? const BouncingBall(size: Size(46, 56), radius: 12)
              : GameCourt(game: game, size: _size);
        });
    }
  }
}

// ─── Message list ─────────────────────────────────────────────────────────────

class _MessageList extends StatefulWidget {
  const _MessageList({required this.store, required this.type, required this.id, required this.scrollCtrl});
  final AppController store;
  final String type;
  final String id;
  final ScrollController scrollCtrl;

  @override
  State<_MessageList> createState() => _MessageListState();
}

class _MessageListState extends State<_MessageList> {
  /// How many messages have been on the screen, or were here from the start.
  /// Only the ones after them pop in.
  int? _seen;

  @override
  Widget build(BuildContext context) {
    final _MessageList(:store, :type, :id, :scrollCtrl) = widget;
    return Obx(() {
      final messages = store.chatsOf(type)[id] ?? [];
      final tournament = type == 'tournament'
          ? store.tournaments.firstWhereOrNull((t) => t.id == id)
          : null;

      if (messages.isEmpty) {
        return _EmptyChat(type: type);
      }

      final seen = _seen ??= messages.length;

      return ListView.builder(
        controller: scrollCtrl,
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
        itemCount: messages.length,
        itemBuilder: (_, i) {
          final msg = messages[i];
          final isMe = msg.from == 'me';
          final prev = i > 0 ? messages[i - 1] : null;
          final showSender = !isMe && (prev == null || prev.from != msg.from);

          final bubble = _MessageBubble(
            from: msg.from,
            sender: isMe ? null : _senderOf(msg.from, tournament),
            text: msg.text,
            time: msg.t,
            isMe: isMe,
            showSender: showSender,
          );
          return i < seen
              ? bubble
              : _PopIn(
                  key: ValueKey(i),
                  fromRight: isMe,
                  onShown: () => _seen = math.max(_seen!, i + 1),
                  child: bubble,
                );
        },
      );
    });
  }
}

/// A new message, which swings up from the page once.
class _PopIn extends StatefulWidget {
  const _PopIn({super.key, required this.child, required this.fromRight, required this.onShown});
  final Widget child;
  final bool fromRight;
  final VoidCallback onShown;

  @override
  State<_PopIn> createState() => _PopInState();
}

class _PopInState extends State<_PopIn> with SingleTickerProviderStateMixin {
  late final _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late final _up = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ctrl.value > 0) return;
    if (movesIn(context)) {
      _ctrl.forward();
    } else {
      _ctrl.value = 1;
    }
    widget.onShown();
  }

  @override
  void dispose() {
    _up.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _up,
        child: widget.child,
        builder: (context, child) {
          final left = 1 - _up.value;
          return Opacity(
            opacity: (_ctrl.value * 3).clamp(0, 1),
            child: Transform(
              alignment: widget.fromRight ? Alignment.bottomRight : Alignment.bottomLeft,
              transform: Matrix4.identity()
                ..setEntry(3, 2, .0016)
                ..rotateX(-left * 1.1)
                ..rotateY(left * (widget.fromRight ? .5 : -.5))
                ..scaleByDouble(1 - left * .3, 1 - left * .3, 1, 1),
              child: child,
            ),
          );
        },
      );
}

/// A pale court on the floor behind the messages, too faint to disturb them.
class _CourtFloor extends CustomPainter {
  const _CourtFloor();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.height < 160) return; // the keyboard leaves no room for it
    canvas.clipRect(Offset.zero & size);
    final camera = CourtCamera(
      yaw: .5, pitch: .62,
      box: Rect.fromLTRB(-size.width * .22, size.height * .1, size.width * 1.22, size.height * .96),
    );
    Path area(double x0, double z0, double x1, double z1, [double y = 0]) => Path()
      ..addPolygon([
        camera.at(x0, y, z0), camera.at(x1, y, z0), camera.at(x1, y, z1), camera.at(x0, y, z1),
      ], true);
    canvas
      ..drawPath(area(-5.4, -10.4, 5.4, 10.4, -.9), Paint()..color = const Color(0xFFD5DDF3))
      ..drawPath(area(-5.4, -10.4, 5.4, 10.4), Paint()..color = const Color(0xFFE4EAFA));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = Colors.white;
    canvas.drawPath(area(-5, -10, 5, 10), line);
    for (final (x0, z0, x1, z1) in const [(-5.0, -6.95, 5.0, -6.95), (-5.0, 6.95, 5.0, 6.95), (0.0, -6.95, 0.0, 6.95)]) {
      canvas.drawLine(camera.at(x0, 0, z0), camera.at(x1, 0, z1), line);
    }
    // The net.
    final net = Path()
      ..addPolygon([
        camera.at(-5, 0, 0), camera.at(5, 0, 0), camera.at(5, .95, 0), camera.at(-5, .95, 0),
      ], true);
    canvas
      ..drawPath(net, Paint()..color = const Color(0x66C3CFEE))
      ..drawLine(camera.at(-5, .95, 0), camera.at(5, .95, 0), line);
  }

  @override
  bool shouldRepaint(_CourtFloor old) => false;
}

typedef _Sender = ({String name, String initials, Color? color});

_Sender? _senderOf(String uid, Tournament? tournament) {
  if (tournament?.player(uid) case final p?) {
    final color = p.avatarColor;
    return (name: p.name, initials: p.initials, color: color == null ? null : Color(color));
  }
  final p = playerById(uid);
  return p == null ? null : (name: p.name, initials: p.initials, color: p.avatarColor);
}

final _emoji = RegExp(r'\p{Emoji_Presentation}|\uFE0F|[\u{1F1E6}-\u{1F1FF}]|\u20e3', unicode: true);

/// One to three emojis and nothing else, which are shown large.
bool _isFewEmojis(String text) {
  final all = text.characters.where((c) => c.trim().isNotEmpty);
  return all.isNotEmpty && all.length <= 3 && all.every(_emoji.hasMatch);
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.from,
    required this.sender,
    required this.text,
    required this.time,
    required this.isMe,
    required this.showSender,
  });

  final String from;

  /// Null for me, and for someone who isn't known here any more.
  final _Sender? sender;
  final String text;
  final String time;
  final bool isMe;
  final bool showSender;

  @override
  Widget build(BuildContext context) {
    final player = sender;

    return Padding(
      padding: EdgeInsets.only(
        top: showSender ? 12 : 3,
        bottom: 2,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          if (!isMe) ...[
            // Sender mini avatar
            SizedBox(
              width: 28,
              child: showSender
                  ? AvatarWidget.of(
                      uid: from,
                      initials: player?.initials ?? '?',
                      color: player?.color ?? AppColors.mist,
                      size: 28,
                    )
                  : null,
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                if (showSender && !isMe && player != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 3),
                    child: Text(
                      player.name.split(' ').first,
                      style: AppFonts.mono(9, color: AppColors.ink.withOpacity(0.70), letterSpacing: 0.3),
                    ),
                  ),
                GestureDetector(
                  onLongPress: isMe
                      ? null
                      : () => showSafetyMenu(
                          uid: from, name: player?.name ?? 'this player', content: text),
                  child: Container(
                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.70),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: isMe
                          ? const [Color(0xFF2B3969), AppColors.ink]
                          : const [Colors.white, Color(0xFFF7F9FE)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.ink.withValues(alpha: isMe ? .24 : .13),
                        blurRadius: 12,
                        offset: const Offset(0, 8),
                      ),
                      // The thick lower edge.
                      BoxShadow(
                        color: isMe ? const Color(0xFF070C1F) : const Color(0xFFBCC7E2),
                        offset: const Offset(0, 4),
                      ),
                    ],
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(18),
                      topRight: const Radius.circular(18),
                      bottomLeft: Radius.circular(isMe ? 18 : 4),
                      bottomRight: Radius.circular(isMe ? 4 : 18),
                    ),
                  ),
                  child: Text(
                    text,
                    style: AppFonts.body(_isFewEmojis(text) ? 30 : 14, color: isMe ? Colors.white : AppColors.ink, height: 1.35),
                  ),
                )),
                Padding(
                  padding: const EdgeInsets.only(top: 8, left: 4, right: 4),
                  child: Text(
                    time,
                    style: AppFonts.mono(9, color: AppColors.ink.withOpacity(0.65)),
                  ),
                ),
              ],
            ),
          ),
          if (isMe) const SizedBox(width: 34),
        ],
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.type});
  final String type;

  @override
  Widget build(BuildContext context) {
    return Center(
      // Scrolls when the keyboard leaves too little room.
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 44),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            switch (type) {
              'friend' => const RacketAndBall(),
              'tournament' => const TurningTrophy(size: Size(130, 140), shine: true),
              _ => const BouncingBall(size: Size(130, 150), radius: 32),
            },
            const SizedBox(height: 14),
            Text(
              switch (type) {
                'friend' => 'Say hello!',
                'tournament' => 'Tournament chat is open',
                _ => 'Team chat is open',
              },
              style: AppFonts.display(18, color: AppColors.ink, letterSpacing: -0.3),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              switch (type) {
                'friend' => 'Start the conversation.',
                'tournament' =>
                  'Talk to the organiser and the other players. Press and hold a message to report it.',
                _ => 'Coordinate with your team before the game. Press and hold a message to report it.',
              },
              style: AppFonts.body(13, color: AppColors.ink.withOpacity(0.70), height: 1.5),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

// ─── No longer friends ────────────────────────────────────────────────────────

class _NotFriends extends StatelessWidget {
  const _NotFriends({required this.name, required this.bottom});
  final String name;
  final double bottom;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: Colors.white,
        padding: EdgeInsets.fromLTRB(24, 16, 24, bottom + 16),
        child: Text(
          "You and $name aren't friends, so you can't message each other.",
          textAlign: TextAlign.center,
          style: AppFonts.body(13, color: AppColors.ink.withOpacity(0.7), height: 1.4),
        ),
      );
}

// ─── Input bar ────────────────────────────────────────────────────────────────

class _InputBar extends StatefulWidget {
  const _InputBar({
    required this.ctrl,
    required this.focus,
    required this.onSend,
    required this.emojisOpen,
    required this.onToggleEmojis,
    required this.bottom,
  });
  final TextEditingController ctrl;
  final FocusNode focus;
  final VoidCallback onSend;
  final bool emojisOpen;
  final VoidCallback onToggleEmojis;
  final double bottom;

  @override
  State<_InputBar> createState() => _InputBarState();
}

class _InputBarState extends State<_InputBar> {
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    widget.ctrl.addListener(() {
      final has = widget.ctrl.text.trim().isNotEmpty;
      if (has != _hasText) setState(() => _hasText = has);
    });
  }

  @override
  Widget build(BuildContext context) {
    final keyboardH = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 10, 16, (keyboardH > 0 ? 10 : widget.bottom + 10)),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(color: Color(0x1F18213F), blurRadius: 16, offset: Offset(0, -4)),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 44, maxHeight: 120),
              decoration: BoxDecoration(
                // Pressed into the bar: dark above, light below.
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFCDD4E5), AppColors.mist, Color(0xFFEDF0F7)],
                  stops: [0, .2, 1],
                ),
                boxShadow: const [BoxShadow(color: Color(0xFFF1F4FB), offset: Offset(0, 2))],
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    onPressed: widget.onToggleEmojis,
                    tooltip: widget.emojisOpen ? 'Keyboard' : 'Emojis',
                    constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      widget.emojisOpen ? Icons.keyboard_outlined : Icons.emoji_emotions_outlined,
                      color: AppColors.ink.withOpacity(0.60),
                      size: 24,
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: widget.ctrl,
                      focusNode: widget.focus,
                      maxLines: null,
                      inputFormatters: [LengthLimitingTextInputFormatter(_maxLength)],
                      textCapitalization: TextCapitalization.sentences,
                      style: AppFonts.body(14, color: AppColors.ink),
                      cursorColor: AppColors.blue800,
                      decoration: InputDecoration(
                        hintText: 'Message…',
                        hintStyle: AppFonts.body(14, color: AppColors.ink.withOpacity(0.35)),
                        contentPadding: const EdgeInsets.fromLTRB(0, 11, 16, 13),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                      onSubmitted: (_) => widget.onSend(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Raised(
            onTap: _hasText ? widget.onSend : null,
            label: 'Send',
            color: _hasText ? AppColors.ball : AppColors.mist,
            radius: 22,
            depth: 4,
            child: SizedBox.square(
              dimension: 44,
              child: Icon(
                Icons.arrow_upward_rounded,
                color: _hasText ? AppColors.ink : AppColors.ink.withOpacity(0.35),
                size: 22,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
