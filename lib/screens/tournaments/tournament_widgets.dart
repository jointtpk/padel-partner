import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/models/player.dart';
import '../../core/models/tournament.dart';
import '../../core/scene/pictures.dart';
import '../../core/services/backend_service.dart';
import '../../core/services/billing_service.dart';
import '../../core/services/plan_service.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/circle_icon_button.dart';
import '../../core/widgets/plan_limit_sheet.dart';
import '../../core/widgets/raised.dart';
import '../../core/navigation.dart';
import '../../core/messages.dart';

void showNeedsProSheet() => showProSheet(
      BillingService.instance.isProOnSale
          ? 'Create tournaments with Pro'
          : "You can't create tournaments yet",
      'Pro gives you the draw, the match schedule and live scores. '
          'Entering and following tournaments is always free.',
      notOnSale: 'You can enter and follow tournaments that others organise.',
    );

/// Whether to offer creating a tournament at all. [needsPro] comes last
/// because the Obx around this has to read an observable each time.
bool canOfferCreating({required bool needsPro}) =>
    BillingService.instance.isProOnSale ||
    PlanService.instance.plan.value.plan == 'pro' ||
    !needsPro;

void tournamentToast(String message) => showNote(
      message: message,
      margin: const EdgeInsets.all(16),
      borderRadius: 14,
      backgroundColor: AppColors.ink,
    );

/// Runs something on the server and says why if it was refused. Returns
/// whether it worked.
Future<bool> tryAction(Future<void> Function() action) async {
  try {
    await action();
    return true;
  } on BackendException catch (e) {
    e.reason == 'needs_pro' ? showNeedsProSheet() : tournamentToast(e.message);
    return false;
  }
}

/// The dark top of the tournament screens.
class TournamentHeader extends StatelessWidget {
  const TournamentHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.champion,
    this.actions = const [],
    this.picture,
    this.tabs,
  });
  final String title;
  final String? subtitle;

  /// The winners, once the tournament is over.
  final String? champion;
  final List<Widget> actions;

  /// Beside the title.
  final Widget? picture;
  final Widget? tabs;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        clipBehavior: Clip.hardEdge,
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(.7, .1),
            radius: 1.1,
            colors: [Color(0xFF3A5CC0), AppColors.blue900],
          ),
        ),
        child: Stack(children: [
          if (champion != null) const Positioned.fill(child: FallingBalls()),
          Padding(
            padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 12, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  PageBackButton(),
                  const Spacer(),
                  for (final a in actions) ...[const SizedBox(width: 8), a],
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.display(24, color: Colors.white, letterSpacing: -0.5)),
                      if (subtitle != null) ...[
                        const SizedBox(height: 4),
                        Text(subtitle!,
                            style: AppFonts.body(13, color: Colors.white.withOpacity(0.85))),
                      ],
                      if (champion != null) ...[
                        const SizedBox(height: 8),
                        Text('Champions: $champion',
                            style: AppFonts.display(15, color: AppColors.ball)),
                      ],
                    ]),
                  ),
                  if (picture != null) ...[
                    const SizedBox(width: 8),
                    // With large text the words need the room.
                    MediaQuery.textScalerOf(context).scale(10) > 12
                        ? SizedBox(width: 84, child: FittedBox(child: picture))
                        : picture!,
                  ],
                ]),
                SizedBox(height: tabs == null ? 18 : 8),
                if (tabs != null) tabs!,
              ],
            ),
          ),
        ]),
      );
}

/// The colour of each side of a match: its shirts on the court, and the mark
/// beside its name.
Color sideColor(String side) =>
    side == 'a' ? const Color(0xFFFFB884) : const Color(0xFF9BE0CC);

/// The teams of [m] as the court shows them: the first one on the far side.
/// Nobody while a team isn't known.
Map<int, Player> onCourt(Tournament t, TournamentMatch m) => {
      for (final (s, side) in const ['a', 'b'].indexed)
        for (final (i, p) in (t.team(m.teamId(side))?.players ?? const <TournamentPlayer>[]).indexed)
          s + i * 2: Player(
            id: p.uid ?? '${m.teamId(side)}_$i',
            name: p.name,
            initials: p.initials.isEmpty ? _initials(p.name) : p.initials,
            avatarColor: sideColor(side),
            handle: '', level: 0, tier: '', badge: '', city: '',
            wins: 0, games: 0, age: 0, gender: '',
          ),
    };

String _initials(String name) =>
    name.trim().split(RegExp(r'\s+')).take(2).map((w) => w.characters.firstOrNull ?? '').join().toUpperCase();

/// A white card that stands off the page. [color] is for one that stands out.
class TournamentCard extends StatelessWidget {
  const TournamentCard({super.key, required this.child, this.onTap, this.padding = 16, this.color = Colors.white});
  final Widget child;
  final VoidCallback? onTap;
  final double padding;
  final Color color;

  @override
  Widget build(BuildContext context) => Raised(
        color: color,
        radius: 20,
        onTap: onTap,
        padding: EdgeInsets.all(padding),
        child: SizedBox(width: double.infinity, child: child),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 10),
        child: Row(children: [
          Expanded(child: Text(text, style: AppFonts.display(16))),
          if (trailing != null) trailing!,
        ]),
      );
}

/// Red while a match is being played.
class LiveChip extends StatelessWidget {
  const LiveChip({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.hot,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text('Live',
            style: AppFonts.mono(10, color: Colors.white, weight: FontWeight.w700)),
      );
}

class StatusMessage extends StatelessWidget {
  const StatusMessage(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(text,
              textAlign: TextAlign.center,
              style: AppFonts.body(14, color: AppColors.ink.withOpacity(0.7), height: 1.4)),
        ),
      );
}

/// A white sheet that stays above the keyboard and scrolls when it has to.
Future<T?> showTournamentSheet<T>(String title, Widget child) => Get.bottomSheet<T>(
      Builder(
        builder: (context) => Material(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                  20, 22, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, style: AppFonts.display(19)),
                  const SizedBox(height: 14),
                  child,
                ],
              ),
            ),
          ),
        ),
      ),
      isScrollControlled: true,
    );

Future<bool> confirm(String title, String body, String action) async =>
    await Get.dialog<bool>(AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => goBack(false), child: const Text('Not now')),
        TextButton(
          onPressed: () => goBack(true),
          child: Text(action, style: const TextStyle(color: AppColors.hot)),
        ),
      ],
    )) ??
    false;

class TournamentField extends StatelessWidget {
  const TournamentField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.maxLength,
    this.maxLines = 1,
    this.capitalization = TextCapitalization.words,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final int? maxLength;
  final int maxLines;
  final TextCapitalization capitalization;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        maxLength: maxLength,
        maxLines: maxLines,
        textCapitalization: capitalization,
        onChanged: onChanged,
        style: AppFonts.body(14),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          counterText: '',
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.line),
          ),
        ),
      );
}

/// A button that shows it is working until [onPressed] is done, so that a
/// second tap can't send the same thing twice.
class ActionButton extends StatefulWidget {
  const ActionButton(this.label, {super.key, required this.onPressed, this.icon, this.primary = true, this.color});
  final String label;
  final Future<void> Function()? onPressed;
  final IconData? icon;
  final bool primary;
  final Color? color;

  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.primary ? widget.color ?? AppColors.ink : Colors.white;
    final fg = !widget.primary
        ? widget.color ?? AppColors.ink
        : color.computeLuminance() > .5 ? AppColors.ink : Colors.white;
    final onTap = _busy || widget.onPressed == null ? null : _run;
    final button = Raised(
      color: color,
      radius: 16,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (_busy)
            SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
          else if (widget.icon != null)
            Icon(widget.icon, size: 18, color: fg),
          if (_busy || widget.icon != null) const SizedBox(width: 8),
          Flexible(
            child: Text(widget.label,
                textAlign: TextAlign.center,
                style: AppFonts.body(14, color: fg, weight: FontWeight.w700)),
          ),
        ],
      ),
    );
    return onTap != null
        ? button
        : Semantics(button: true, enabled: false, child: Opacity(opacity: .5, child: button));
  }
}
