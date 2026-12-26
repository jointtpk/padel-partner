import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/controllers/app_controller.dart';
import '../../app/routes.dart';
import '../../core/mock_data.dart' show playerById;
import '../../core/models/tournament.dart';
import '../../core/open_alert.dart';
import '../../core/scene/pictures.dart';
import '../../core/services/deep_link_service.dart';
import '../../core/services/tournament_service.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/ball_indicator.dart';
import '../../core/widgets/circle_icon_button.dart';
import '../../core/widgets/count_badge.dart';
import '../../core/widgets/court_diagram.dart';
import '../../core/widgets/safety_menu.dart';
import '../../core/widgets/share_origin.dart';
import '../../core/widgets/verified_tick.dart';
import 'tournament_play.dart';
import 'tournament_widgets.dart';
import 'web_scores.dart';
import '../../core/navigation.dart';

class TournamentScreen extends StatefulWidget {
  const TournamentScreen({super.key, required this.id});
  final String id;

  @override
  State<TournamentScreen> createState() => _TournamentScreenState();
}

class _TournamentScreenState extends State<TournamentScreen> {
  late final _tournament = TournamentService.instance.watch(widget.id);
  late final _matches = TournamentService.instance.watchMatches(widget.id);

  @override
  Widget build(BuildContext context) => StreamBuilder<Tournament?>(
        stream: _tournament,
        builder: (_, snapshot) {
          final t = snapshot.data;
          if (t == null) {
            final waiting = snapshot.connectionState == ConnectionState.waiting;
            return Scaffold(
              backgroundColor: AppColors.paper,
              body: Column(children: [
                const TournamentHeader(title: 'Tournament'),
                Expanded(
                  child: waiting
                      ? const Center(child: CircularProgressIndicator())
                      : StatusMessage(snapshot.hasError
                          ? "Couldn't load this tournament. Check your connection and try again."
                          : 'This tournament is no longer available.'),
                ),
              ]),
            );
          }
          return StreamBuilder<List<TournamentMatch>>(
            stream: _matches,
            builder: (_, matches) => _page(t, Schedule(t, matches.data ?? const [])),
          );
        },
      );

  Widget _page(Tournament t, Schedule schedule) {
    final uid = TournamentService.instance.myUid;
    final isOrganiser = t.organiserUid == uid;
    final playing = schedule.matches.where((m) => m.isLive).firstOrNull;
    TournamentHeader header([Widget? tabs]) => TournamentHeader(
      title: t.details.name,
      subtitle: '${t.statusLabel(DateTime.now())} · ${t.details.dates}',
      champion: t.team(t.champion)?.name,
      tabs: tabs,
      // The match being played, if there is one.
      picture: playing == null
          ? const TurningTrophy(size: Size(118, 126), shine: true)
          : MiniCourt(players: onCourt(t, playing), size: const Size(156, 126)),
      actions: [
        if (t.hasChatFor(uid)) _ChatButton(tournament: t),
        Builder(
          builder: (button) => CircleIconButton(
            icon: Icons.ios_share_rounded,
            label: 'Share tournament',
            onTap: () => onlyOnce(
                shareTournament, () => shareTournament(button, t, isOrganiser: isOrganiser)),
          ),
        ),
        if (!isOrganiser)
          SafetyMenuButton(
            uid: t.organiserUid,
            name: t.organiser.name,
            color: Colors.white,
            onBlocked: goBack,
          ),
      ],
    );
    final about = _About(tournament: t, schedule: schedule, uid: uid);
    final tabs = {
      if (t.isDrawn && schedule.matches.isNotEmpty) ...{
        'Matches': MatchesTab(schedule: schedule, myUid: uid),
        if (t.standings.isNotEmpty) 'Table': StandingsTab(tournament: t, myUid: uid),
        if (schedule.knockout.isNotEmpty) 'Bracket': BracketTab(schedule: schedule),
      },
      'About': about,
    };
    if (tabs.length == 1) {
      return Scaffold(
        backgroundColor: AppColors.paper,
        body: Column(children: [header(), Expanded(child: about)]),
      );
    }
    return DefaultTabController(
      key: ValueKey(tabs.length),
      length: tabs.length,
      child: Scaffold(
        backgroundColor: AppColors.paper,
        body: Column(children: [
          header(TabBar(
            labelPadding: const EdgeInsets.symmetric(horizontal: 4),
            indicator: const BallIndicator(),
            indicatorSize: TabBarIndicatorSize.label,
            dividerColor: Colors.transparent,
            labelColor: AppColors.ball,
            unselectedLabelColor: Colors.white.withOpacity(0.8),
            labelStyle: AppFonts.body(14, weight: FontWeight.w600),
            unselectedLabelStyle: AppFonts.body(14),
            tabs: [
              for (final name in tabs.keys)
                Tab(child: FittedBox(fit: BoxFit.scaleDown, child: Text(name))),
            ],
          )),
          Expanded(child: TabBarView(children: tabs.values.toList())),
        ]),
      ),
    );
  }
}

/// Shares a link. For an invite-only tournament the organiser's link also
/// lets people enter. [button] is the context of what was tapped.
Future<void> shareTournament(BuildContext button, Tournament t, {required bool isOrganiser}) async {
  try {
    final origin = shareOrigin(button);
    final code = isOrganiser && t.details.inviteOnly && t.status == 'registration'
        ? await TournamentService.instance.inviteCode(t.id)
        : null;
    final url = DeepLinkService.tournamentUrl(t.id, code: code);
    final canEnter = t.isOpenAt(DateTime.now()) && !t.isFull &&
        (code != null || !t.details.inviteOnly);
    await Share.share(sharePositionOrigin: origin, [
      '${t.details.name}, a padel tournament',
      '',
      t.details.place,
      t.details.dates,
      '',
      '${canEnter ? 'Enter your team' : 'Follow the scores'}: $url',
    ].join('\n'));
  } catch (e) {
    debugPrint('shareTournament: $e');
    tournamentToast("Couldn't open sharing. Please try again.");
  }
}

class _ChatButton extends StatelessWidget {
  const _ChatButton({required this.tournament});
  final Tournament tournament;

  @override
  Widget build(BuildContext context) => Obx(() {
        final unread = AppController.to.unreadInTournament(tournament.id);
        return Stack(clipBehavior: Clip.none, children: [
          CircleIconButton(
            icon: Icons.chat_bubble_outline_rounded,
            label: unread == 0 ? 'Tournament chat' : 'Tournament chat, $unread new',
            onTap: () => openTournamentChat(tournament.id, tournament.details.name),
          ),
          if (unread > 0)
            Positioned(top: -4, right: -4, child: ExcludeSemantics(child: CountBadge(unread))),
        ]);
      });
}

class _About extends StatelessWidget {
  const _About({required this.tournament, required this.schedule, required this.uid});
  final Tournament tournament;
  final Schedule schedule;
  final String? uid;

  Future<bool> _run(String action, [Map<String, dynamic> data = const {}]) =>
      tryAction(() => TournamentService.instance.run(action, tournament.id, data));

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    final d = t.details;
    final isOrganiser = t.organiserUid == uid;
    final grey = AppColors.ink.withOpacity(0.7);

    Widget fact(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 18, color: AppColors.blue800),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: AppFonts.body(13, height: 1.35))),
          ]),
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        if (t.status == 'cancelled')
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: TournamentCard(child: Text('The organiser cancelled this tournament.')),
          ),
        TournamentCard(
          child: Column(children: [
            fact(Icons.place_outlined, d.place),
            fact(Icons.event_outlined, d.dates),
            fact(Icons.account_tree_outlined, d.format.label),
            fact(Icons.scoreboard_outlined, d.scoring.summary),
            if (t.status == 'registration')
              fact(Icons.how_to_reg_outlined,
                  '${d.inviteOnly ? 'Invite only' : 'Open to everyone'}. Registration '
                  '${t.isOpenAt(DateTime.now()) ? 'closes after' : 'closed on'} '
                  '${DateFormat('EEE d MMM').format(DateTime.parse(d.registerBy))}.'),
            Row(children: [
              const Icon(Icons.person_outline_rounded, size: 18, color: AppColors.blue800),
              const SizedBox(width: 10),
              Flexible(child: Text('Organised by ${t.organiser.name}', style: AppFonts.body(13))),
              if (t.organiser.isPro) ...[const SizedBox(width: 6), const VerifiedTick()],
            ]),
          ]),
        ),
        if (t.status != 'cancelled') WebScoresCard(tournament: t, isOrganiser: isOrganiser),
        if (d.description.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(d.description, style: AppFonts.body(13, height: 1.45)),
        ],
        if (t.status == 'registration') ..._entry(t),
        if (isOrganiser && t.status != 'cancelled' && t.status != 'finished') ..._organiser(t),
        SectionTitle('Teams',
            trailing: Text('${t.teams.length} of ${d.maxTeams}',
                style: AppFonts.mono(12, color: grey))),
        if (t.teams.isEmpty)
          Text('No teams yet.', style: AppFonts.body(13, color: grey)),
        for (final (i, team) in t.teams.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TournamentCard(
              padding: 12,
              child: Row(children: [
                SizedBox(width: 26, child: Text('${i + 1}', style: AppFonts.mono(12, color: grey))),
                Expanded(
                  child: Text(team.name,
                      style: AppFonts.body(14,
                          weight: team.has(uid) ? FontWeight.w800 : FontWeight.w500)),
                ),
                if (isOrganiser && t.status == 'registration')
                  IconButton(
                    tooltip: 'Remove ${team.name}',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.close_rounded, size: 20, color: grey),
                    onPressed: () async {
                      if (await confirm('Remove this team?',
                          "${team.name} won't be able to enter again unless you invite them.", 'Remove')) {
                        await _run('removeTeam', {'teamId': team.id});
                      }
                    },
                  ),
              ]),
            ),
          ),
      ],
    );
  }

  List<Widget> _entry(Tournament t) {
    final team = t.teamOf(uid);
    if (team != null) {
      return [
        const SizedBox(height: 14),
        TournamentCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text("You're in", style: AppFonts.display(16)),
            const SizedBox(height: 4),
            Text(team.name, style: AppFonts.body(13)),
            const SizedBox(height: 10),
            ActionButton('Withdraw', primary: false, color: AppColors.hot, onPressed: () async {
              if (await confirm('Withdraw your team?',
                  'Your place goes back to the tournament.', 'Withdraw')) {
                await _run('removeTeam', {'teamId': team.id});
              }
            }),
          ]),
        ),
      ];
    }
    if (!t.isOpenAt(DateTime.now()) || t.isFull) return const [];
    if (t.details.inviteOnly && !t.memberUids.contains(uid)) {
      return const [
        SizedBox(height: 14),
        TournamentCard(
          child: Text('This tournament is invite only. Ask the organiser for an invite '
              'or their code, then use "Enter a code" on the Tournaments page.'),
        ),
      ];
    }
    return [
      const SizedBox(height: 14),
      SizedBox(
        width: double.infinity,
        child: ActionButton('Enter with a partner',
            icon: Icons.how_to_reg_rounded,
            onPressed: () => showTournamentSheet<void>('Choose your partner', _EnterForm(tournament: t))),
      ),
    ];
  }

  List<Widget> _organiser(Tournament t) {
    final started = schedule.matches.any((m) => m.live || m.result != null);
    final registering = t.status == 'registration';
    final enough = t.teams.length >= t.details.format.minTeams;
    return [
      const SectionTitle('Organiser'),
      if (registering) ...[
        SizedBox(
          width: double.infinity,
          child: ActionButton('Make the draw', icon: Icons.shuffle_rounded, color: AppColors.blue800,
              onPressed: !enough ? null : () async {
            if (await confirm('Make the draw?',
                'This closes registration with ${t.teams.length} teams, draws them at random '
                'and schedules every match. You can undo it until the first match starts.', 'Make the draw')) {
              await _run('makeDraw');
            }
          }),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
              '${enough ? '' : 'Needs at least ${t.details.format.minTeams} teams. '}'
              'After the draw, each match gets a Keep score button.',
              style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.7), height: 1.35)),
        ),
        const SizedBox(height: 10),
      ],
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (registering) ...[
          ActionButton('Invite', icon: Icons.person_add_alt_rounded, primary: false,
              onPressed: () => showTournamentSheet<void>('Invite players', _InviteForm(tournament: t))),
          ActionButton('Add a team', icon: Icons.group_add_outlined, primary: false,
              onPressed: t.isFull ? null
                  : () => showTournamentSheet<void>('Add a team', _AddTeamForm(id: t.id))),
          ActionButton('Edit', icon: Icons.edit_outlined, primary: false,
              onPressed: () async => Get.toNamed(Routes.tournamentForm, arguments: t)),
        ] else if (!started)
          ActionButton('Undo the draw', icon: Icons.undo_rounded, primary: false,
              onPressed: () async {
            if (await confirm('Undo the draw?', 'Registration opens again if the deadline allows.', 'Undo')) {
              await _run('undoDraw');
            }
          }),
        ActionButton('Cancel tournament', primary: false, color: AppColors.hot, onPressed: () async {
          if (await confirm('Cancel this tournament?', "This can't be undone.", 'Cancel tournament')) {
            await _run('cancel');
          }
        }),
      ]),
      if (!registering)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text('To enter scores, open Matches and tap Keep score.',
              style: AppFonts.body(13, color: AppColors.ink.withOpacity(0.7))),
        ),
    ];
  }
}

List<({String uid, String name})> _friends() => [
      for (final f in AppController.to.friends)
        if (f.status == 'friends')
          (uid: f.userId, name: playerById(f.userId)?.name ?? 'Player'),
    ];

class _EnterForm extends StatefulWidget {
  const _EnterForm({required this.tournament});
  final Tournament tournament;

  @override
  State<_EnterForm> createState() => _EnterFormState();
}

class _EnterFormState extends State<_EnterForm> {
  final _name = TextEditingController();
  String? _partner;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _enter() async {
    if (_partner == null && _name.text.trim().isEmpty) {
      tournamentToast("Choose a friend or type your partner's name.");
      return;
    }
    await tryAction(() async {
      await TournamentService.instance.run('enter', widget.tournament.id,
          _partner != null ? {'partnerUid': _partner} : {'partnerName': _name.text.trim()});
      if (mounted) goBack(); // may have been closed meanwhile
    });
  }

  @override
  Widget build(BuildContext context) {
    final free = _friends().where((f) => widget.tournament.teamOf(f.uid) == null).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (free.isNotEmpty) ...[
        Text('A friend in the app', style: AppFonts.body(13, weight: FontWeight.w600)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final f in free)
            ChoiceChip(
              label: Text(f.name),
              selected: _partner == f.uid,
              selectedColor: AppColors.ball,
              onSelected: (on) => setState(() {
                _partner = on ? f.uid : null;
                if (on) _name.clear();
              }),
            ),
        ]),
        const SizedBox(height: 14),
      ],
      TournamentField(
        controller: _name,
        label: free.isEmpty ? "Your partner's name" : 'Or type their name',
        maxLength: 60,
        onChanged: (_) {
          if (_partner != null) setState(() => _partner = null);
        },
      ),
      const SizedBox(height: 14),
      ActionButton('Enter tournament', onPressed: _enter),
    ]);
  }
}

class _AddTeamForm extends StatefulWidget {
  const _AddTeamForm({required this.id});
  final String id;

  @override
  State<_AddTeamForm> createState() => _AddTeamFormState();
}

class _AddTeamFormState extends State<_AddTeamForm> {
  final _names = [TextEditingController(), TextEditingController()];

  @override
  void dispose() {
    for (final c in _names) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text("For players who aren't in the app.", style: AppFonts.body(13)),
        const SizedBox(height: 12),
        TournamentField(controller: _names[0], label: 'First player', maxLength: 60),
        const SizedBox(height: 10),
        TournamentField(controller: _names[1], label: 'Second player', maxLength: 60),
        const SizedBox(height: 14),
        ActionButton('Add team', onPressed: () => tryAction(() async {
              await TournamentService.instance.run('addTeam', widget.id,
                  {'names': [for (final c in _names) c.text.trim()]});
              if (mounted) goBack();
            })),
      ]);
}

class _InviteForm extends StatefulWidget {
  const _InviteForm({required this.tournament});
  final Tournament tournament;

  @override
  State<_InviteForm> createState() => _InviteFormState();
}

class _InviteFormState extends State<_InviteForm> {
  late final _code = TournamentService.instance.inviteCode(widget.tournament.id);
  final _chosen = <String>{};

  @override
  Widget build(BuildContext context) {
    final t = widget.tournament;
    final friends = _friends();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Anyone with this code can enter:', style: AppFonts.body(13)),
      const SizedBox(height: 6),
      FutureBuilder<String>(
        future: _code,
        builder: (_, s) {
          final code = s.data;
          final shown = code == null ? '' : '${code.substring(0, 4)}-${code.substring(4)}';
          return Row(children: [
            Expanded(
              child: Text(s.hasError ? "Couldn't load the code." : shown.isEmpty ? '…' : shown,
                  style: AppFonts.display(s.hasError ? 14 : 24, letterSpacing: 1)),
            ),
            IconButton(
              tooltip: 'Copy code',
              icon: const Icon(Icons.copy_rounded),
              onPressed: shown.isEmpty ? null : () {
                Clipboard.setData(ClipboardData(text: shown));
                tournamentToast('Code copied.');
              },
            ),
          ]);
        },
      ),
      const SizedBox(height: 6),
      Builder(
        builder: (button) => ActionButton('Share the link',
            icon: Icons.ios_share_rounded, primary: false,
            onPressed: () => shareTournament(button, t, isOrganiser: true)),
      ),
      const SizedBox(height: 18),
      Text(friends.isEmpty ? 'Friends you add in the app can be invited here too.' : 'Invite friends',
          style: AppFonts.body(13, weight: FontWeight.w600)),
      if (friends.isNotEmpty) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final f in friends)
            t.memberUids.contains(f.uid)
                ? Chip(label: Text(f.name), avatar: const Icon(Icons.check_rounded, size: 18))
                : FilterChip(
                    label: Text(f.name),
                    selected: _chosen.contains(f.uid),
                    selectedColor: AppColors.ball,
                    onSelected: (on) => setState(
                        () => on ? _chosen.add(f.uid) : _chosen.remove(f.uid)),
                  ),
        ]),
        const SizedBox(height: 14),
        ActionButton('Send invites', onPressed: _chosen.isEmpty ? null : () => tryAction(() async {
              await TournamentService.instance.run('invite', t.id, {'uids': _chosen.toList()});
              if (mounted) goBack();
              tournamentToast('Invited. It now shows in their tournaments.');
            })),
      ],
    ]);
  }
}
