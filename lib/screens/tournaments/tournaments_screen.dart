import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/routes.dart';
import '../../core/models/tournament.dart';
import '../../core/scene/pictures.dart';
import '../../core/scene/tilt.dart';
import '../../core/services/plan_service.dart';
import '../../core/services/tournament_service.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/chip_widget.dart';
import 'tournament_widgets.dart';
import '../../core/navigation.dart';

/// Opens the form, or explains Pro first. The server checks again.
void createTournament({required bool needsPro}) {
  final plan = PlanService.instance..refreshPlan();
  if (!needsPro || plan.plan.value.plan == 'pro') {
    Get.toNamed(Routes.tournamentForm);
  } else {
    showNeedsProSheet();
  }
}

class TournamentsScreen extends StatefulWidget {
  const TournamentsScreen({super.key});

  @override
  State<TournamentsScreen> createState() => _TournamentsScreenState();
}

class _TournamentsScreenState extends State<TournamentsScreen> {
  final _mine = TournamentService.instance.watchMine();
  final _open = TournamentService.instance.watchOpen();
  final _needsPro = TournamentService.instance.watchNeedsPro();

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.paper,
        body: Column(children: [
          const TournamentHeader(
            title: 'Tournaments',
            subtitle: 'Enter with a partner, or follow the scores live.',
            picture: TurningTrophy(size: Size(128, 132), shine: true),
          ),
          Expanded(
            child: StreamBuilder<List<Tournament>>(
              stream: _mine,
              builder: (_, mine) => StreamBuilder<List<Tournament>>(
                stream: _open,
                builder: (_, open) => StreamBuilder<bool>(
                  stream: _needsPro,
                  // If it can't be read, offer creating: the server checks again.
                  builder: (_, needsPro) => _list(mine, open, needsPro: needsPro.data ?? false),
                ),
              ),
            ),
          ),
        ]),
      );

  Widget _list(AsyncSnapshot<List<Tournament>> mine, AsyncSnapshot<List<Tournament>> open,
      {required bool needsPro}) {
    final now = DateTime.now();
    final my = mine.data ?? const <Tournament>[];
    final myIds = {for (final t in my) t.id};
    final others = (open.data ?? const <Tournament>[])
        .where((t) => !myIds.contains(t.id) && t.status != 'cancelled');
    final sections = {
      'My tournaments': my,
      // The next one to start comes first.
      'Open to enter': others.where((t) => t.isOpenAt(now) && !t.isFull).toList().reversed.toList(),
      'On now': others.where((t) => t.status == 'live').toList(),
      'Finished': others.where((t) => t.status == 'finished').take(10).toList(),
    };
    final loading = !mine.hasData && !mine.hasError || !open.hasData && !open.hasError;
    final failed = mine.hasError || open.hasError;
    final empty = sections.values.every((s) => s.isEmpty);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        _buttons(needsPro: needsPro),
        if (failed)
          const StatusMessage("Couldn't load tournaments. Check your connection and open this page again.")
        else if (loading && empty)
          const Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (empty)
          const StatusMessage('No tournaments yet. If an organiser gave you a code, enter it above.'),
        for (final MapEntry(key: title, value: list) in sections.entries)
          if (list.isNotEmpty) ...[
            SectionTitle(title),
            for (final t in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TiltOnScroll(child: TournamentTile(tournament: t, now: now)),
              ),
          ],
      ],
    );
  }

  Widget _buttons({required bool needsPro}) => Obx(() => Row(children: [
        if (canOfferCreating(needsPro: needsPro)) ...[
          Expanded(
            child: ActionButton('Create',
                icon: Icons.add_rounded,
                color: AppColors.ball,
                onPressed: () async => createTournament(needsPro: needsPro)),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: ActionButton('Enter a code',
              icon: Icons.key_rounded, primary: false, onPressed: _enterCode),
        ),
      ]));

  Future<void> _enterCode() async {
    final code = TextEditingController();
    var isOpen = true;
    await showTournamentSheet<void>(
      'Enter an invite code',
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TournamentField(
          controller: code,
          label: 'Code from the organiser',
          hint: 'ABCD-2345',
          maxLength: 12,
          capitalization: TextCapitalization.characters,
        ),
        const SizedBox(height: 14),
        ActionButton('Open tournament', onPressed: () => tryAction(() async {
              final id = await TournamentService.instance.useCode(code.text);
              if (!isOpen) return; // closed while the code was checked
              goBack();
              Get.toNamed(Routes.tournament, arguments: id);
            })),
      ]),
    );
    isOpen = false;
  }
}

class TournamentTile extends StatelessWidget {
  const TournamentTile({super.key, required this.tournament, required this.now});
  final Tournament tournament;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    final uid = TournamentService.instance.myUid;
    final role = t.organiserUid == uid
        ? 'You organise this'
        : t.teamOf(uid) != null
            ? "You're playing"
            : t.memberUids.contains(uid) && t.status == 'registration'
                ? "You're invited"
                : null;
    final live = t.status == 'live';
    final color = live ? Colors.white : AppColors.ink;
    final grey = color.withOpacity(live ? 0.85 : 0.7);
    return TournamentCard(
      color: live ? AppColors.blue800 : Colors.white,
      onTap: () => Get.toNamed(Routes.tournament, arguments: t.id),
      child: Row(children: [
        const TurningTrophy(size: Size(62, 74)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            live
                ? const LiveChip()
                : PPChip(
                    variant: t.isOpenAt(now) && !t.isFull ? ChipVariant.ball : ChipVariant.ghost,
                    child: Text(t.statusLabel(now)),
                  ),
            const SizedBox(height: 6),
            Text(t.details.name, style: AppFonts.display(17, color: color)),
            const SizedBox(height: 4),
            Text(t.details.place, style: AppFonts.body(13, color: grey)),
            Text('${t.details.dates} · ${t.details.format.label}',
                style: AppFonts.body(13, color: grey)),
            const SizedBox(height: 8),
            Wrap(spacing: 12, children: [
              Text('${t.teams.length} of ${t.details.maxTeams} teams',
                  style: AppFonts.mono(11, color: color, weight: FontWeight.w700)),
              if (role != null)
                Text(role,
                    style: AppFonts.mono(11,
                        color: live ? AppColors.ball : AppColors.blue800, weight: FontWeight.w700)),
            ]),
          ]),
        ),
      ]),
    );
  }
}
