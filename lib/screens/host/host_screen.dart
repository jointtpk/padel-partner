import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../core/widgets/circle_icon_button.dart';
import '../../core/services/plan_service.dart';
import '../../core/widgets/share_game_sheet.dart';
import '../../core/widgets/plan_limit_sheet.dart';
import '../../core/proper_case.dart';
import '../../core/theme/tokens.dart';
import '../../core/mock_data.dart';
import '../../core/models/game.dart';
import '../../core/models/game_time.dart';
import '../../app/controllers/app_controller.dart';
import '../../app/routes.dart' show Routes;
import 'court_location_picker.dart';
import '../../core/navigation.dart';
import '../../core/messages.dart';

// ─── Controller ───────────────────────────────────────────────────────────────

class HostController extends GetxController {
  final step = 1.obs; // 1–4

  // Step 1 – Court
  final club       = ''.obs;
  final city       = 'Karachi'.obs;
  final area       = ''.obs;
  final court      = ''.obs;
  final courtType  = 'Indoor'.obs; // Indoor | Outdoor
  final clubCtrl   = TextEditingController();
  final courtCtrl  = TextEditingController();
  final mapLinkCtrl = TextEditingController();
  final pin        = Rx<LatLng?>(null);

  // Step 2 – Time
  // Index into whenOptions. Late at night the first free slot is tomorrow.
  final selectedWhen =
      (_nextHalfHourSlot().hour < TimeOfDay.now().hour ? 1 : 0).obs;
  final selectedTime = _nextHalfHourSlot().obs;
  final duration     = 90.obs; // minutes: 60 | 90 | 120

  static const whenOptions = ['Today', 'Tomorrow', 'Saturday', 'Sunday', 'Monday'];

  /// Next half-hour boundary at least 30 min from now (e.g. now=5:00 PM → 5:30 PM,
  /// now=5:31 PM → 6:30 PM). Used as a sensible default when hosting today.
  static TimeOfDay _nextHalfHourSlot() {
    final t = DateTime.now().add(const Duration(minutes: 30));
    if (t.minute == 0 || t.minute == 30) {
      return TimeOfDay(hour: t.hour, minute: t.minute);
    }
    if (t.minute < 30) return TimeOfDay(hour: t.hour, minute: 30);
    final rolled = t.add(Duration(minutes: 60 - t.minute));
    return TimeOfDay(hour: rolled.hour, minute: 0);
  }

  // Step 3 – Vibe / Cost
  final vibe         = 'Social'.obs;
  final totalCost    = ''.obs;
  final spots        = 3.obs;   // 1–3 open spots (host fills one)
  final autoApprove  = false.obs;
  final totalCtrl    = TextEditingController();

  static const vibes = ['Social', 'Competitive', 'Practice', 'Beginner-friendly'];

  // Computed
  int get pricePerHead {
    final t = int.tryParse(totalCost.value) ?? 0;
    final heads = spots.value + 1; // open spots + host
    if (heads == 0) return 0;
    return (t / heads).ceil();
  }

  void pickLocation(PickedLocation picked) {
    pin.value = picked.position;
    // Saves typing it again, but never replaces what the host wrote.
    if (picked.name != null && clubCtrl.text.trim().isEmpty) {
      clubCtrl.text = picked.name!;
      club.value = picked.name!;
    }
  }

  // Validation
  bool get step1Valid =>
      club.value.trim().isNotEmpty &&
      area.value.isNotEmpty &&
      court.value.trim().isNotEmpty;

  int get startsAt => GameTime.startOf(whenOptions[selectedWhen.value],
      selectedTime.value.hour, selectedTime.value.minute, DateTime.now())!;

  bool get step2Valid => startsAt > DateTime.now().millisecondsSinceEpoch;

  bool get step3Valid {
    final t = int.tryParse(totalCost.value) ?? 0;
    return t > 0 && vibe.value.isNotEmpty;
  }

  /// Returns null when the current step is valid, otherwise a short message
  /// describing what's missing.
  String? validationError() {
    switch (step.value) {
      case 1:
        final missing = <String>[];
        if (club.value.trim().isEmpty) missing.add('club name');
        if (area.value.isEmpty) missing.add('area');
        if (court.value.trim().isEmpty) missing.add('court name');
        if (missing.isEmpty) return null;
        return 'Please add ${missing.join(', ')}.';
      case 2:
        return step2Valid ? null : 'That time has already passed.';
      case 3:
        final t = int.tryParse(totalCost.value) ?? 0;
        if (t <= 0) return 'Enter the total court cost.';
        if (vibe.value.isEmpty) return 'Pick a game vibe.';
        return null;
      default:
        return null;
    }
  }

  /// Set just after moving on. The button stays in the same place, so a quick
  /// second press would otherwise skip a step, or publish without a review.
  Timer? _justMoved;

  void nextStep() {
    if (step.value == 4 || isSettling) return;
    step.value++;
    _justMoved = Timer(const Duration(milliseconds: 600), () {});
  }

  bool get isSettling => _justMoved?.isActive ?? false;

  void prevStep() {
    if (step.value > 1 && !isPublishing.value) step.value--;
  }

  @override
  void onClose() {
    _justMoved?.cancel();
    clubCtrl.dispose();
    courtCtrl.dispose();
    mapLinkCtrl.dispose();
    totalCtrl.dispose();
    super.onClose();
  }

  @override
  void onReady() {
    super.onReady();
    // Say so before the form is filled in, not after.
    if (!PlanService.instance.allows(LimitedAction.host)) {
      goBack();
      showPlanLimitSheet(LimitedAction.host);
    }
  }

  final isPublishing = false.obs;

  Future<void> publish() async {
    if (isPublishing.value || isSettling) return;
    if (!PlanService.instance.allows(LimitedAction.host)) {
      showPlanLimitSheet(LimitedAction.host);
      return;
    }
    final store = AppController.to;
    final whenLabel = whenOptions[selectedWhen.value];
    final h = selectedTime.value.hour;
    final m = selectedTime.value.minute.toString().padLeft(2, '0');
    final period = h >= 12 ? 'PM' : 'AM';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    final timeStr = '$h12:$m $period';

    final game = Game(
      id: 'g_${DateTime.now().millisecondsSinceEpoch}',
      club: clubCtrl.text.trim(),
      area: area.value,
      when: whenLabel,
      time: timeStr,
      duration: '${duration.value} min',
      startsAt: startsAt,
      level: levelByKey(kMe.tier).label,
      levelKey: kMe.tier,
      price: pricePerHead,
      spots: spots.value,
      total: spots.value + 1,
      hostId: kMe.id,
      playerIds: [kMe.id],
      vibe: vibe.value,
      court: '${courtCtrl.text.trim()} · ${courtType.value}',
      weather: courtType.value == 'Indoor' ? 'Indoor' : '—',
      hot: false,
      totalCost: int.tryParse(totalCost.value) ?? 0,
      autoApprove: autoApprove.value,
      pinLat: pin.value?.latitude,
      pinLng: pin.value?.longitude,
      mapLink: mapLinkCtrl.text.trim().isEmpty ? null : mapLinkCtrl.text.trim(),
    );

    isPublishing.value = true;
    final bool published;
    try {
      published = await store.addHostedGame(game);
    } finally {
      isPublishing.value = false;
    }
    if (!published) return;
    Get.offAllNamed(Routes.home);

    showMessage(
      '',
      '',
      titleText: Text('Game published!', style: AppFonts.display(14, color: AppColors.ink)),
      messageText: Text('Share with friends to fill your spots.', style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.65))),
      backgroundColor: AppColors.ball,
      borderRadius: 14,
      margin: const EdgeInsets.all(16),
      duration: const Duration(seconds: 6),
      mainButton: TextButton(
        onPressed: () {
          Get.closeCurrentSnackbar();
          showShareGameSheet(game, isHost: true);
        },
        child: Text('Share', style: AppFonts.body(14, color: AppColors.ink, weight: FontWeight.w700)),
      ),
    );
  }
}

// ─── Screen ───────────────────────────────────────────────────────────────────

class HostScreen extends StatelessWidget {
  const HostScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.put(HostController());
    return Obx(() => PopScope(
      // The phone's own back button goes one step back too.
      canPop: ctrl.step.value == 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) ctrl.prevStep();
      },
      child: Scaffold(
      backgroundColor: AppColors.blue900,
      body: Column(
        children: [
          _Header(ctrl: ctrl),
          Expanded(
            child: Obx(() {
              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    position: Tween<Offset>(begin: const Offset(0.06, 0), end: Offset.zero).animate(anim),
                    child: child,
                  ),
                ),
                child: switch (ctrl.step.value) {
                  2 => _Step2Time(ctrl: ctrl, key: const ValueKey(2)),
                  3 => _Step3Vibe(ctrl: ctrl, key: const ValueKey(3)),
                  4 => _Step4Review(ctrl: ctrl, key: const ValueKey(4)),
                  _ => _Step1Court(ctrl: ctrl, key: const ValueKey(1)),
                },
              );
            }),
          ),
          _CtaBar(ctrl: ctrl),
        ],
      ),
    )));
  }
}

// ─── Header ───────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({required this.ctrl});
  final HostController ctrl;

  static const _titles = ['Court details', 'Date & time', 'Vibe & cost', 'Review & publish'];

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Obx(() {
      final s = ctrl.step.value;
      return Container(
        color: AppColors.blue900,
        padding: EdgeInsets.fromLTRB(20, top + 12, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Back + step counter
            Row(
              children: [
                PageBackButton(onTap: s == 1 ? null : ctrl.prevStep),
                const Spacer(),
                Text(
                  'STEP $s OF 4',
                  style: AppFonts.mono(11, color: Colors.white.withOpacity(0.55), letterSpacing: 0.8),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              _titles[s - 1],
              style: AppFonts.display(26, color: Colors.white, letterSpacing: -0.5),
            ),
            const SizedBox(height: 14),
            // Progress segments
            Row(
              children: List.generate(4, (i) {
                final filled = i < s;
                return Expanded(
                  child: Container(
                    height: 3,
                    margin: EdgeInsets.only(right: i < 3 ? 6 : 0),
                    decoration: BoxDecoration(
                      color: filled ? AppColors.ball : Colors.white.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                );
              }),
            ),
          ],
        ),
      );
    });
  }
}

// ─── Step 1: Court ────────────────────────────────────────────────────────────

class _Step1Court extends StatelessWidget {
  const _Step1Court({super.key, required this.ctrl});
  final HostController ctrl;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel('Club name'),
          const SizedBox(height: 8),
          _TextInput(controller: ctrl.clubCtrl, hint: 'e.g. Padel Up Karachi', properCase: true, onChanged: (_) => ctrl.club.value = ctrl.clubCtrl.text),

          const SizedBox(height: 20),
          _SectionLabel('City'),
          const SizedBox(height: 8),
          Obx(() => _DropdownField<String>(
            value: ctrl.city.value,
            items: kPkCities,
            label: (c) => c,
            onChanged: (v) {
              ctrl.city.value = v!;
              ctrl.area.value = '';
            },
          )),

          const SizedBox(height: 20),
          _SectionLabel('Area'),
          const SizedBox(height: 8),
          Obx(() {
            final areas = kPkAreas[ctrl.city.value] ?? [];
            return _DropdownField<String>(
              value: ctrl.area.value.isEmpty ? null : ctrl.area.value,
              items: areas,
              label: (a) => a,
              hint: 'Select area',
              onChanged: (v) => ctrl.area.value = v ?? '',
            );
          }),

          const SizedBox(height: 20),
          _SectionLabel('Court name / number'),
          const SizedBox(height: 8),
          _TextInput(controller: ctrl.courtCtrl, hint: 'e.g. Court 2', properCase: true, onChanged: (_) => ctrl.court.value = ctrl.courtCtrl.text),

          const SizedBox(height: 20),
          _SectionLabel('Court type'),
          const SizedBox(height: 8),
          Obx(() => Row(
            children: ['Indoor', 'Outdoor'].map((t) {
              final active = ctrl.courtType.value == t;
              return Expanded(
                child: GestureDetector(
                  onTap: () => ctrl.courtType.value = t,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: EdgeInsets.only(right: t == 'Indoor' ? 8 : 0),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: active ? AppColors.ball : Colors.white.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: active ? AppColors.ball : Colors.white.withOpacity(0.14)),
                    ),
                    child: Center(
                      child: Text(
                        t,
                        style: AppFonts.body(14, color: active ? AppColors.ink : Colors.white, weight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          )),

          const SizedBox(height: 20),
          _SectionLabel('Pin location (optional)'),
          const SizedBox(height: 8),
          Obx(() => CourtLocationField(
            city: ctrl.city.value,
            pin: ctrl.pin.value,
            onPicked: ctrl.pickLocation,
            onCleared: () => ctrl.pin.value = null,
          )),

          const SizedBox(height: 14),
          _SectionLabel('Or paste a Google Maps link (optional)'),
          const SizedBox(height: 8),
          _TextInput(
            controller: ctrl.mapLinkCtrl,
            hint: 'https://maps.app.goo.gl/...',
            keyboardType: TextInputType.url,
            onChanged: (_) {},
          ),
        ],
      ),
    );
  }
}

// ─── Step 2: Time ─────────────────────────────────────────────────────────────

class _Step2Time extends StatelessWidget {
  const _Step2Time({super.key, required this.ctrl});
  final HostController ctrl;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel('Day'),
          const SizedBox(height: 8),
          Obx(() => Wrap(
            spacing: 8, runSpacing: 8,
            children: List.generate(HostController.whenOptions.length, (i) {
              final active = ctrl.selectedWhen.value == i;
              return GestureDetector(
                onTap: () => ctrl.selectedWhen.value = i,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  decoration: BoxDecoration(
                    color: active ? AppColors.ball : Colors.white.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(kBorderRadiusPill),
                    border: Border.all(color: active ? AppColors.ball : Colors.white.withOpacity(0.14)),
                  ),
                  child: Text(
                    HostController.whenOptions[i],
                    style: AppFonts.body(13, color: active ? AppColors.ink : Colors.white, weight: FontWeight.w600),
                  ),
                ),
              );
            }),
          )),

          const SizedBox(height: 28),
          _SectionLabel('Start time'),
          const SizedBox(height: 8),
          Obx(() {
            final t = ctrl.selectedTime.value;
            final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
            final m = t.minute.toString().padLeft(2, '0');
            final period = t.hour >= 12 ? 'PM' : 'AM';
            return GestureDetector(
              onTap: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: ctrl.selectedTime.value,
                  builder: (ctx, child) => Theme(
                    data: ThemeData.dark().copyWith(
                      colorScheme: const ColorScheme.dark(
                        primary: AppColors.ball,
                        onPrimary: AppColors.ink,
                        surface: AppColors.blue800,
                      ),
                    ),
                    child: child!,
                  ),
                );
                if (picked != null) ctrl.selectedTime.value = picked;
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white.withOpacity(0.14)),
                ),
                child: Row(
                  children: [
                    Text(
                      '$h:$m $period',
                      style: AppFonts.display(28, color: AppColors.ball, letterSpacing: -0.5),
                    ),
                    const Spacer(),
                    Icon(Icons.access_time_rounded, color: Colors.white.withOpacity(0.45)),
                  ],
                ),
              ),
            );
          }),

          const SizedBox(height: 28),
          _SectionLabel('Duration'),
          const SizedBox(height: 8),
          Obx(() => Row(
            children: [60, 90, 120].map((d) {
              final active = ctrl.duration.value == d;
              return Expanded(
                child: GestureDetector(
                  onTap: () => ctrl.duration.value = d,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: EdgeInsets.only(right: d < 120 ? 8 : 0),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: active ? AppColors.ball : Colors.white.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: active ? AppColors.ball : Colors.white.withOpacity(0.14)),
                    ),
                    child: Column(
                      children: [
                        Text('$d', style: AppFonts.display(20, color: active ? AppColors.ink : Colors.white)),
                        Text('min', style: AppFonts.mono(9, color: active ? AppColors.ink.withOpacity(0.55) : Colors.white.withOpacity(0.45))),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          )),
        ],
      ),
    );
  }
}

// ─── Step 3: Vibe & cost ──────────────────────────────────────────────────────

class _Step3Vibe extends StatelessWidget {
  const _Step3Vibe({super.key, required this.ctrl});
  final HostController ctrl;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel('Game vibe'),
          const SizedBox(height: 8),
          Obx(() => Wrap(
            spacing: 8, runSpacing: 8,
            children: HostController.vibes.map((v) {
              final active = ctrl.vibe.value == v;
              return GestureDetector(
                onTap: () => ctrl.vibe.value = v,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: active ? AppColors.ball : Colors.white.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(kBorderRadiusPill),
                    border: Border.all(color: active ? AppColors.ball : Colors.white.withOpacity(0.14)),
                  ),
                  child: Text(
                    v,
                    style: AppFonts.body(13, color: active ? AppColors.ink : Colors.white, weight: FontWeight.w600),
                  ),
                ),
              );
            }).toList(),
          )),

          const SizedBox(height: 28),
          _SectionLabel('Total court cost (Rs)'),
          const SizedBox(height: 4),
          Text(
            'Split evenly between all players',
            style: AppFonts.body(12, color: Colors.white.withOpacity(0.45)),
          ),
          const SizedBox(height: 10),
          _TextInput(
            controller: ctrl.totalCtrl,
            hint: 'e.g. 4800',
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (v) => ctrl.totalCost.value = v,
          ),
          const SizedBox(height: 8),
          Obx(() {
            final pph = ctrl.pricePerHead;
            if (pph == 0) return const SizedBox.shrink();
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.ball.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 16, color: AppColors.ball),
                  const SizedBox(width: 8),
                  Text(
                    'Rs $pph per head (${ctrl.spots.value + 1} players)',
                    style: AppFonts.body(12, color: AppColors.ball),
                  ),
                ],
              ),
            );
          }),

          const SizedBox(height: 28),
          _SectionLabel('Open spots'),
          const SizedBox(height: 4),
          Text(
            'You fill one spot as host',
            style: AppFonts.body(12, color: Colors.white.withOpacity(0.45)),
          ),
          const SizedBox(height: 10),
          Obx(() => Row(
            children: [
              _StepperBtn(
                icon: Icons.remove_rounded,
                onTap: ctrl.spots.value > 1 ? () => ctrl.spots.value-- : null,
              ),
              const SizedBox(width: 20),
              Text(
                '${ctrl.spots.value}',
                style: AppFonts.display(32, color: Colors.white),
              ),
              const SizedBox(width: 20),
              _StepperBtn(
                icon: Icons.add_rounded,
                onTap: ctrl.spots.value < 3 ? () => ctrl.spots.value++ : null,
              ),
              const SizedBox(width: 16),
              Text(
                'spots open',
                style: AppFonts.body(14, color: Colors.white.withOpacity(0.55)),
              ),
            ],
          )),

          const SizedBox(height: 28),
          _SectionLabel('Approval mode'),
          const SizedBox(height: 8),
          Obx(() => GestureDetector(
            onTap: () => ctrl.autoApprove.value = !ctrl.autoApprove.value,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withOpacity(0.14)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ctrl.autoApprove.value ? 'Auto-approve' : 'Manual approval',
                          style: AppFonts.body(14, color: Colors.white, weight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          ctrl.autoApprove.value
                              ? 'Anyone can join instantly'
                              : 'You approve each request',
                          style: AppFonts.body(12, color: Colors.white.withOpacity(0.50)),
                        ),
                      ],
                    ),
                  ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 44,
                    height: 26,
                    decoration: BoxDecoration(
                      color: ctrl.autoApprove.value ? AppColors.ball : Colors.white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: AnimatedAlign(
                      duration: const Duration(milliseconds: 180),
                      alignment: ctrl.autoApprove.value ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.all(3),
                        width: 20, height: 20,
                        decoration: BoxDecoration(
                          color: ctrl.autoApprove.value ? AppColors.ink : Colors.white,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )),
        ],
      ),
    );
  }
}

// ─── Step 4: Review & publish ─────────────────────────────────────────────────

class _Step4Review extends StatelessWidget {
  const _Step4Review({super.key, required this.ctrl});
  final HostController ctrl;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      child: Obx(() {
        final t = ctrl.selectedTime.value;
        final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
        final m = t.minute.toString().padLeft(2, '0');
        final period = t.hour >= 12 ? 'PM' : 'AM';

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Looks good?', style: AppFonts.display(22, color: Colors.white, letterSpacing: -0.4)),
            const SizedBox(height: 4),
            Text('Review your game before going live.', style: AppFonts.body(13, color: Colors.white.withOpacity(0.55))),
            const SizedBox(height: 24),

            // Preview card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.ink, width: 2),
                boxShadow: [BoxShadow(color: AppColors.ink.withOpacity(0.12), blurRadius: 0, offset: const Offset(4, 4))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ctrl.clubCtrl.text.isEmpty ? 'Your club' : ctrl.clubCtrl.text,
                    style: AppFonts.display(20, color: AppColors.ink, letterSpacing: -0.4),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${ctrl.area.value.isEmpty ? ctrl.city.value : ctrl.area.value} · ${ctrl.courtCtrl.text.isEmpty ? 'Court' : ctrl.courtCtrl.text} · ${ctrl.courtType.value}',
                    style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.55)),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _ReviewPill(HostController.whenOptions[ctrl.selectedWhen.value]),
                      const SizedBox(width: 8),
                      _ReviewPill('$h:$m $period'),
                      const SizedBox(width: 8),
                      _ReviewPill('${ctrl.duration.value}min'),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Vibe', style: AppFonts.mono(9, color: AppColors.ink.withOpacity(0.45), letterSpacing: 0.4)),
                            Text(ctrl.vibe.value, style: AppFonts.body(13, color: AppColors.ink, weight: FontWeight.w600)),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Open spots', style: AppFonts.mono(9, color: AppColors.ink.withOpacity(0.45), letterSpacing: 0.4)),
                            Text('${ctrl.spots.value} of ${ctrl.spots.value + 1}', style: AppFonts.body(13, color: AppColors.ink, weight: FontWeight.w600)),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Per head', style: AppFonts.mono(9, color: AppColors.ink.withOpacity(0.45), letterSpacing: 0.4)),
                            Text(
                              ctrl.pricePerHead > 0 ? 'Rs ${ctrl.pricePerHead}' : '—',
                              style: AppFonts.body(13, color: AppColors.ink, weight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: ctrl.autoApprove.value ? AppColors.ball.withOpacity(0.18) : AppColors.blue50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      ctrl.autoApprove.value ? 'Auto-approve' : 'Host approves',
                      style: AppFonts.body(11, color: AppColors.ink, weight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),
            _ReviewRow(icon: Icons.stadium_outlined, label: 'Club', value: ctrl.clubCtrl.text.isEmpty ? '—' : ctrl.clubCtrl.text),
            _ReviewRow(icon: Icons.place_outlined, label: 'Area', value: ctrl.area.value.isEmpty ? ctrl.city.value : ctrl.area.value),
            _ReviewRow(icon: Icons.sports_tennis_rounded, label: 'Court', value: '${ctrl.courtCtrl.text} · ${ctrl.courtType.value}'),
            _ReviewRow(icon: Icons.calendar_today_rounded, label: 'When', value: '${HostController.whenOptions[ctrl.selectedWhen.value]}, $h:$m $period'),
            _ReviewRow(icon: Icons.payments_outlined, label: 'Total cost', value: ctrl.totalCost.value.isEmpty ? '—' : 'Rs ${ctrl.totalCost.value}'),
          ],
        );
      }),
    );
  }
}

class _ReviewPill extends StatelessWidget {
  const _ReviewPill(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.ink.withOpacity(0.06),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(label, style: AppFonts.mono(11, color: AppColors.ink)),
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icon, color: AppColors.ball, size: 20),
          const SizedBox(width: 12),
          Text(label, style: AppFonts.mono(11, color: Colors.white.withOpacity(0.45), letterSpacing: 0.3)),
          const Spacer(),
          Text(value, style: AppFonts.body(13, color: Colors.white, weight: FontWeight.w500)),
        ],
      ),
    );
  }
}

// ─── CTA bar ─────────────────────────────────────────────────────────────────

class _CtaBar extends StatelessWidget {
  const _CtaBar({required this.ctrl});
  final HostController ctrl;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    return Obx(() {
      final s = ctrl.step.value;
      final isLast = s == 4;
      final publishing = ctrl.isPublishing.value;
      final isValid = switch (s) {
        2 => ctrl.step2Valid,
        3 => ctrl.step3Valid,
        4 => true,
        _ => ctrl.step1Valid,
      };

      return Container(
        padding: EdgeInsets.fromLTRB(20, 14, 20, bottom + 14),
        decoration: BoxDecoration(
          color: AppColors.blue900,
          border: Border(top: BorderSide(color: Colors.white.withOpacity(0.08))),
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: publishing ? null : () {
            if (ctrl.isSettling) return;
            if (!isValid) {
              final msg = ctrl.validationError() ?? 'Please complete this step.';
              showMessage(
                '',
                '',
                titleText: Text('Hold up', style: AppFonts.display(13, color: AppColors.ink)),
                messageText: Text(msg, style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.7))),
                backgroundColor: AppColors.ball,
                borderRadius: 14,
                margin: const EdgeInsets.all(16),
                duration: const Duration(seconds: 2),
              );
              return;
            }
            if (isLast) {
              ctrl.publish();
            } else {
              ctrl.nextStep();
            }
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 17),
            decoration: BoxDecoration(
              color: isValid && !publishing ? AppColors.ball : Colors.white.withOpacity(0.10),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(
              child: Text(
                publishing ? 'Publishing…' : isLast ? 'Publish game' : 'Continue',
                style: AppFonts.body(16, color: isValid && !publishing ? AppColors.ink : Colors.white.withOpacity(0.60), weight: FontWeight.w700),
              ),
            ),
          ),
        ),
      );
    });
  }
}

// ─── Shared UI primitives ─────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppFonts.mono(11, color: Colors.white.withOpacity(0.50), letterSpacing: 0.6),
    );
  }
}

class _TextInput extends StatelessWidget {
  const _TextInput({
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.keyboardType,
    this.inputFormatters,
    this.properCase = false,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final bool properCase;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.14)),
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        keyboardType: keyboardType,
        textCapitalization: properCase ? TextCapitalization.words : TextCapitalization.none,
        inputFormatters: [...?inputFormatters, if (properCase) const ProperCaseFormatter()],
        style: AppFonts.body(15, color: Colors.white),
        cursorColor: AppColors.ball,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: AppFonts.body(15, color: Colors.white.withOpacity(0.30)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          border: InputBorder.none,
        ),
      ),
    );
  }
}

class _DropdownField<T> extends StatelessWidget {
  const _DropdownField({
    required this.value,
    required this.items,
    required this.label,
    required this.onChanged,
    this.hint,
  });

  final T? value;
  final List<T> items;
  final String Function(T) label;
  final ValueChanged<T?> onChanged;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.14)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          hint: hint != null ? Text(hint!, style: AppFonts.body(15, color: Colors.white.withOpacity(0.30))) : null,
          dropdownColor: AppColors.blue800,
          style: AppFonts.body(15, color: Colors.white),
          iconEnabledColor: Colors.white.withOpacity(0.40),
          isExpanded: true,
          items: items.map((item) => DropdownMenuItem<T>(
            value: item,
            child: Text(label(item), style: AppFonts.body(15, color: Colors.white)),
          )).toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _StepperBtn extends StatelessWidget {
  const _StepperBtn({required this.icon, required this.onTap});
  final IconData icon;

  /// Null when there is nothing left to add or take away.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: icon == Icons.add || icon == Icons.add_rounded ? 'More' : 'Fewer',
      child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44, height: 44,
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.10),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withOpacity(0.18)),
        ),
        child: Icon(icon,
            color: Colors.white.withOpacity(onTap == null ? 0.25 : 1), size: 20),
      ),
    ));
  }
}
