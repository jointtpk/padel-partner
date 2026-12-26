import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/game.dart';
import '../models/game_time.dart';
import '../services/deep_link_service.dart';
import '../theme/tokens.dart';
import 'ball_widget.dart';
import 'chip_widget.dart';
import 'circle_icon_button.dart';
import 'pp_logo.dart';
import 'share_origin.dart';

/// Opens the share options for [game]. [isHost] must only be true for the
/// user's own game, see [DeepLinkService.buildShareUrl].
Future<void> showShareGameSheet(Game game, {required bool isHost}) =>
    Get.bottomSheet<void>(
      ShareGameSheet(game: game, isHost: isHost),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
    );

/// The invitation text that goes out with the link. Plain text on purpose:
/// WhatsApp's web page turns emoji in a shared link into question marks.
String shareGameMessage(Game game, String url, {required bool isHost}) {
  final spots = game.spots > 0
      ? '${game.spots} spot${game.spots == 1 ? '' : 's'} open'
      : 'Line-up is full';
  // After the invitation, as WhatsApp shows a preview of the first link.
  final location = courtMapUrl(game);
  return [
    isHost ? "I'm hosting a padel game!" : 'Check out this padel game!',
    '',
    '${game.club}, ${game.area}',
    '${GameTime.dayLabel(game)}, ${game.time} (${game.duration})',
    'Rs ${_fmt(game.price)} per head',
    '$spots',
    '',
    '${game.spots > 0 ? 'Tap to join' : 'See the game'}: $url',
    if (location != null) 'Location: $location',
  ].join('\n');
}

/// Links to a map, and nothing else a host could type in. The same as in
/// functions/src/invite.js.
final _mapLink = RegExp(
    r'(?:^|\s)(?:https?://)?'
    r'((?:maps\.app\.goo\.gl/|goo\.gl/maps/|maps\.apple\.com/|maps\.google\.com(?:\.pk)?/|(?:www\.)?google\.com(?:\.pk)?/maps[/?@])\S+)',
    caseSensitive: false);

/// A map link to the court: the one the host pasted, else their pin. Null if
/// they gave neither.
String? courtMapUrl(Game game) {
  // Sharing from Google Maps can put the place's name in front of the link.
  final pasted = _mapLink.firstMatch(game.mapLink ?? '');
  if (pasted != null) return 'https://${pasted[1]}';
  final (lat, lng) = (game.pinLat, game.pinLng);
  if (lat == null || lng == null) return null;
  return 'https://www.google.com/maps/search/?api=1'
      '&query=${lat.toStringAsFixed(6)}%2C${lng.toStringAsFixed(6)}';
}

String _fmt(int n) => n
    .toString()
    .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

class ShareGameSheet extends StatefulWidget {
  const ShareGameSheet({super.key, required this.game, required this.isHost});
  final Game game;
  final bool isHost;

  @override
  State<ShareGameSheet> createState() => _ShareGameSheetState();
}

class _ShareGameSheetState extends State<ShareGameSheet> {
  final _posterKey = GlobalKey();
  late final Future<String> _url =
      DeepLinkService.buildShareUrl(widget.game, isHost: widget.isHost);
  bool _busy = false;
  String? _note;

  @override
  void initState() {
    super.initState();
    _url.ignore(); // start early; a failure surfaces in _run
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      await action();
    } catch (e) {
      debugPrint('ShareGameSheet error: $e');
      _say("That didn't work. Try More instead.");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _say(String note) {
    if (mounted) setState(() => _note = note);
  }

  Future<String> _message() async =>
      shareGameMessage(widget.game, await _url, isHost: widget.isHost);

  Future<void> _whatsApp() async {
    final text = Uri.encodeComponent(await _message());
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse('whatsapp://send?text=$text'),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // WhatsApp isn't installed: fall through to its web page.
    }
    if (!opened) {
      opened = await launchUrl(
        Uri.parse('https://wa.me/?text=$text'),
        mode: LaunchMode.externalApplication,
      );
    }
    if (!opened) _say("WhatsApp didn't open. Try More instead.");
  }

  /// Instagram takes pictures, not text, so it gets the poster. The link goes
  /// on the clipboard, ready to paste into a story sticker or a message.
  Future<void> _instagram() async {
    final png = await _posterPng();
    await Clipboard.setData(ClipboardData(text: await _url));
    _say('Link copied. Choose Instagram, then paste the link there.');
    await Share.shareXFiles(
      [XFile.fromData(png, mimeType: 'image/png', name: 'padel-game.png')],
      fileNameOverrides: ['padel-game.png'],
      sharePositionOrigin: shareOrigin(context),
    );
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: await _url));
    HapticFeedback.lightImpact();
    _say('Link copied.');
  }

  Future<void> _more() async => Share.share(
        await _message(),
        subject: 'Join my padel game',
        sharePositionOrigin: shareOrigin(context),
      );

  Future<Uint8List> _posterPng() async {
    final boundary = _posterKey.currentContext!.findRenderObject()!
        as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 3); // 1080 x 1350
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 14, 20, 16 + media.padding.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40, height: 4,
              decoration: BoxDecoration(
                color: AppColors.ink.withOpacity(0.15),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const SizedBox(width: 44),
                Expanded(
                  child: Text('Share this game',
                      textAlign: TextAlign.center, style: AppFonts.display(20)),
                ),
                CircleIconButton(
                  icon: Icons.close_rounded,
                  label: 'Close',
                  background: AppColors.mist,
                  foreground: AppColors.ink,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: SizedBox(
                height: (media.size.height * 0.42).clamp(220.0, 380.0),
                child: FittedBox(
                  child: RepaintBoundary(
                    key: _posterKey,
                    child: GamePoster(game: widget.game),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Option(
                  label: 'WhatsApp',
                  color: const Color(0xFF25D366),
                  icon: const _WhatsAppGlyph(),
                  onTap: () => _run(_whatsApp),
                ),
                _Option(
                  label: 'Instagram',
                  gradient: const LinearGradient(
                    begin: Alignment.bottomLeft,
                    end: Alignment.topRight,
                    colors: [Color(0xFFFEC564), Color(0xFFE1306C), Color(0xFF833AB4)],
                  ),
                  icon: const _InstagramGlyph(),
                  onTap: () => _run(_instagram),
                ),
                _Option(
                  label: 'Copy link',
                  color: AppColors.blue50,
                  icon: const Icon(Icons.link_rounded, color: AppColors.blue800, size: 28),
                  onTap: () => _run(_copy),
                ),
                _Option(
                  label: 'More',
                  color: AppColors.mist,
                  icon: const Icon(Icons.more_horiz_rounded, color: AppColors.ink, size: 28),
                  onTap: () => _run(_more),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Center(
                child: _busy && _note == null
                    ? const SizedBox(
                        width: 20, height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.blue800),
                      )
                    : Semantics(
                        liveRegion: true,
                        child: Text(
                        _note ?? 'Instagram gets this picture, WhatsApp gets the details and link.',
                        textAlign: TextAlign.center,
                        style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.70)),
                      )),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.label,
    required this.icon,
    required this.onTap,
    this.color,
    this.gradient,
  });
  final String label;
  final Widget icon;
  final VoidCallback onTap;
  final Color? color;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            children: [
              Container(
                width: 60, height: 60,
                decoration: BoxDecoration(color: color, gradient: gradient, shape: BoxShape.circle),
                child: Center(child: icon),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label, style: AppFonts.body(12, weight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The picture shared to Instagram: 4:5, the tallest size its feed shows whole.
class GamePoster extends StatelessWidget {
  const GamePoster({super.key, required this.game});
  final Game game;

  @override
  Widget build(BuildContext context) {
    final white70 = Colors.white.withOpacity(0.80);
    // Fixed size and text scale, so the picture is the same on every phone.
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: Container(
        width: 360, height: 450,
        clipBehavior: Clip.hardEdge,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.blue900, AppColors.blue800],
          ),
        ),
        child: Stack(
          children: [
            const Positioned(right: -50, top: -50, child: BallWidget(size: 190, glow: false)),
            Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PPLogo(size: 24, dark: true),
                  const Spacer(),
                  LevelBadge(levelKey: game.levelKey, size: 'lg'),
                  const SizedBox(height: 14),
                  Text(
                    game.club,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.display(34, color: Colors.white, height: 1.1),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    game.area,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.body(16, color: white70),
                  ),
                  const SizedBox(height: 16),
                  Text('${GameTime.dayLabel(game)}, ${game.time}',
                      style: AppFonts.display(20, color: AppColors.ball)),
                  const SizedBox(height: 4),
                  Text('${game.duration} · Rs ${_fmt(game.price)} per head',
                      style: AppFonts.body(15, color: white70)),
                  const SizedBox(height: 18),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    decoration: BoxDecoration(
                      color: AppColors.ball,
                      borderRadius: BorderRadius.circular(kBorderRadiusPill),
                    ),
                    child: Text(
                      game.spots > 0
                          ? '${game.spots} spot${game.spots == 1 ? '' : 's'} open. Join us!'
                          : 'Game on!',
                      textAlign: TextAlign.center,
                      style: AppFonts.display(16),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── App marks ────────────────────────────────────────────────────────────────

class _WhatsAppGlyph extends StatelessWidget {
  const _WhatsAppGlyph();

  @override
  Widget build(BuildContext context) => const SizedBox(
        width: 34, height: 34,
        child: CustomPaint(
          painter: _BubblePainter(),
          child: Center(child: Icon(Icons.call, color: Colors.white, size: 17)),
        ),
      );
}

class _BubblePainter extends CustomPainter {
  const _BubblePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final circle = Path()
      ..addOval(Rect.fromCircle(center: size.center(Offset.zero), radius: s * 0.44));
    final tail = Path()
      ..moveTo(s * 0.04, s * 0.96)
      ..lineTo(s * 0.12, s * 0.66)
      ..lineTo(s * 0.36, s * 0.88)
      ..close();
    canvas.drawPath(
      Path.combine(PathOperation.union, circle, tail),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = s * 0.08,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _InstagramGlyph extends StatelessWidget {
  const _InstagramGlyph();

  @override
  Widget build(BuildContext context) =>
      const CustomPaint(size: Size(30, 30), painter: _CameraPainter());
}

class _CameraPainter extends CustomPainter {
  const _CameraPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final line = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.09;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        (Offset.zero & size).deflate(s * 0.05),
        Radius.circular(s * 0.28),
      ),
      line,
    );
    canvas.drawCircle(size.center(Offset.zero), s * 0.21, line);
    canvas.drawCircle(Offset(s * 0.74, s * 0.26), s * 0.06, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
