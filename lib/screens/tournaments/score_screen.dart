import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/models/padel_score.dart';
import '../../core/models/tournament.dart';
import '../../core/services/tournament_service.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/circle_icon_button.dart';
import '../../core/widgets/court_diagram.dart';
import '../../core/widgets/raised.dart';
import 'tournament_play.dart';
import 'tournament_widgets.dart';
import '../../core/navigation.dart';

/// One match, live. The organiser also gets the buttons to keep the score.
class ScoreScreen extends StatefulWidget {
  const ScoreScreen({super.key, required this.id, required this.matchId});
  final String id;
  final String matchId;

  @override
  State<ScoreScreen> createState() => _ScoreScreenState();
}

class _ScoreScreenState extends State<ScoreScreen> {
  final _service = TournamentService.instance;
  final _subs = <StreamSubscription<Object?>>[];
  Tournament? _tournament;
  List<TournamentMatch>? _matches;
  bool _failed = false;

  /// This phone's own score. Ahead of the stream for a moment after each tap,
  /// so that two quick taps count as two points.
  String _points = '';
  bool _live = false;

  @override
  void initState() {
    super.initState();
    void failed(Object e) {
      debugPrint('ScoreScreen: $e');
      if (mounted) setState(() => _failed = true);
    }

    _subs.add(_service.watch(widget.id).listen((t) => setState(() {
          _tournament = t;
          _failed = t == null;
        }), onError: failed));
    _subs.add(_service.watchMatches(widget.id).listen((all) => setState(() {
          _matches = all;
          final m = all.where((m) => m.id == widget.matchId).firstOrNull;
          if (m != null && !m.isPending) {
            _points = m.points;
            _live = m.live;
          }
        }), onError: failed));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  void _write(String points) {
    HapticFeedback.lightImpact();
    setState(() {
      _points = points;
      _live = true;
    });
    _service
        .updateMatch(widget.id, widget.matchId, points: points, live: true)
        .catchError((Object e) {
      debugPrint('ScoreScreen: $e');
      tournamentToast("That point wasn't saved. Please check the score.");
    });
  }

  Future<void> _finish([Map<String, dynamic>? result]) => tryAction(() =>
      _service.run('finishMatch', widget.id,
          {'matchId': widget.matchId, ...result ?? {'points': _points}}));

  @override
  Widget build(BuildContext context) {
    final t = _tournament;
    final stored = _matches?.where((m) => m.id == widget.matchId).firstOrNull;
    if (t == null || stored == null) {
      return Scaffold(
        backgroundColor: AppColors.paper,
        body: Column(children: [
          const TournamentHeader(title: 'Match'),
          Expanded(
            child: _failed || (_matches != null && t != null)
                ? const StatusMessage("This match isn't available. Go back and try again.")
                : const Center(child: CircularProgressIndicator()),
          ),
        ]),
      );
    }

    final match = TournamentMatch(
      id: stored.id, stage: stored.stage, group: stored.group, round: stored.round,
      index: stored.index, court: stored.court, startsAt: stored.startsAt,
      a: stored.a, b: stored.b, srcA: stored.srcA, srcB: stored.srcB,
      result: stored.result, points: _points, live: _live,
    );
    final schedule = Schedule(t, [
      for (final m in _matches!) m.id == match.id ? match : m,
    ]);
    final score = PadelScore.of(_points, t.details.scoring);
    final keepsScore = t.organiserUid == _service.myUid;
    final canScore = t.canScore(match, _service.myUid);
    final winner = match.result?.winner ?? score.winner;
    final note = resultNote(match.result);
    final light = Colors.white.withOpacity(0.85);

    return Scaffold(
      backgroundColor: AppColors.blue900,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -.35),
            radius: .9,
            colors: [Color(0xFF35509F), AppColors.blue900],
          ),
        ),
        child: SafeArea(child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Row(children: [
              PageBackButton(),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(schedule.title(match), style: AppFonts.display(17, color: Colors.white)),
                  Text(
                    '${DateFormat('EEE d MMM, h:mm a').format(match.startsAt.toLocal())} · Court ${match.court}',
                    style: AppFonts.body(12, color: light),
                  ),
                ]),
              ),
              if (match.isLive) const LiveChip(),
              if (keepsScore && t.isDrawn)
                IconButton(
                  tooltip: 'More for this match',
                  icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
                  onPressed: () => _menu(schedule, match, canScore),
                ),
            ]),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (_, box) => SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    // As large as the score leaves room for.
                    if (box.maxHeight - MediaQuery.textScalerOf(context).scale(215) case final room
                        when match.isReady && room > 140)
                      ExcludeSemantics(
                        child: CourtDiagram(
                          slotAssignments: onCourt(t, match),
                          litSide: winner == null ? null : (winner == 'a' ? 0 : 1),
                          height: room.clamp(140, 360),
                        ),
                      ),
                    Semantics(
                      liveRegion: true,
                      child: ScoreLines(schedule: schedule, match: match, large: true),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      match.result != null
                          ? (note.isEmpty ? 'Final score' : note)
                          : !match.isReady
                              ? 'Waiting for earlier results'
                              : !match.live
                                  ? 'Not started'
                                  : score.winner != null
                                      ? (canScore ? 'Match over. Confirm the result.' : 'Match over')
                                      : score.situation ?? 'Set ${score.sets.length + 1}',
                      textAlign: TextAlign.center,
                      style: AppFonts.body(14, color: AppColors.ball, weight: FontWeight.w700),
                    ),
                  ]),
                ),
              ),
            ),
          ),
          if (canScore) _pad(schedule, match, score),
        ])),
      ),
    );
  }

  Widget _pad(Schedule schedule, TournamentMatch match, PadelScore score) {
    Widget wide(Widget child) => SizedBox(width: double.infinity, child: child);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(children: [
        if (!match.live)
          wide(ActionButton('Start match',
              color: AppColors.ball, icon: Icons.play_arrow_rounded,
              onPressed: () async => _write(_points)))
        else if (score.winner != null)
          wide(ActionButton(
              '${schedule.side(match, score.winner!)} won. Confirm',
              color: AppColors.success, icon: Icons.check_rounded, onPressed: _finish))
        else
          Row(children: [
            for (final side in const ['a', 'b']) ...[
              if (side == 'b') const SizedBox(width: 12),
              Expanded(child: _PointButton(
                team: schedule.side(match, side),
                color: sideColor(side),
                onTap: () => _write(_points + side),
              )),
            ],
          ]),
        const SizedBox(height: 4),
        Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
          if (_points.isNotEmpty)
            _small(Icons.undo_rounded, 'Undo last point',
                () => _write(_points.substring(0, _points.length - 1))),
          if (score.winner == null)
            _small(Icons.edit_note_rounded, 'Enter final score',
                () => _finalScore(schedule, match)),
        ]),
      ]),
    );
  }

  Widget _small(IconData icon, String label, VoidCallback onPressed) => TextButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          textStyle: AppFonts.body(13, weight: FontWeight.w600),
        ),
      );

  void _menu(Schedule schedule, TournamentMatch match, bool canScore) {
    Widget row(IconData icon, String label, VoidCallback onTap) => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon, color: AppColors.ink),
          title: Text(label, style: AppFonts.body(14)),
          onTap: () {
            goBack();
            onTap();
          },
        );
    showTournamentSheet<void>(
      schedule.title(match),
      Column(children: [
        if (match.result != null)
          row(Icons.edit_outlined, 'Correct this result', () => tryAction(() =>
              _service.run('reopenMatch', widget.id, {'matchId': widget.matchId}))),
        if (canScore) ...[
          row(Icons.directions_walk_rounded, "A team didn't turn up",
              () => _pickWinner(schedule, match, 'walkover')),
          row(Icons.healing_rounded, 'A team retired',
              () => _pickWinner(schedule, match, 'retired')),
          row(Icons.schedule_rounded, 'Change court or time', () => _reschedule(match)),
        ],
        if (match.result == null && !canScore)
          Text('You can keep the score here once both teams are known.', style: AppFonts.body(14)),
      ]),
    );
  }

  void _finalScore(Schedule schedule, TournamentMatch match) => showTournamentSheet<void>(
        'Final score',
        _FinalScoreForm(
          teams: [schedule.side(match, 'a'), schedule.side(match, 'b')],
          rules: schedule.tournament.details.scoring,
          onSave: (sets) => tryAction(() async {
            await _service.run('finishMatch', widget.id,
                {'matchId': widget.matchId, 'sets': sets});
          }),
        ),
      );

  void _pickWinner(Schedule schedule, TournamentMatch match, String kind) =>
      showTournamentSheet<void>(
        'Which team goes through?',
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            kind == 'walkover'
                ? 'Choose the team that turned up. They win the match.'
                : 'Choose the team that did not retire. They win, and the score so far is kept.',
            style: AppFonts.body(13, height: 1.4),
          ),
          const SizedBox(height: 14),
          for (final side in const ['a', 'b'])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ActionButton(schedule.side(match, side), primary: false,
                  onPressed: () async {
                goBack();
                await _finish({'kind': kind, 'winner': side});
              }),
            ),
        ]),
      );

  Future<void> _reschedule(TournamentMatch match) async {
    final start = match.startsAt.toLocal();
    final day = await showDatePicker(
      context: context,
      initialDate: start,
      firstDate: start.subtract(const Duration(days: 60)),
      lastDate: start.add(const Duration(days: 60)),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(start));
    if (time == null) return;
    await showTournamentSheet<void>(
      'Which court?',
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (var court = 1; court <= 12; court++)
          ActionChip(
            label: Text('Court $court'),
            backgroundColor: court == match.court ? AppColors.ball : Colors.white,
            onPressed: () {
              goBack();
              _service
                  .updateMatch(widget.id, widget.matchId,
                      court: court,
                      startsAt: DateTime(day.year, day.month, day.day, time.hour, time.minute))
                  .catchError((Object e) {
                debugPrint('ScoreScreen: $e');
                tournamentToast("The change wasn't saved. Please try again.");
              });
            },
          ),
      ]),
    );
  }
}

class _PointButton extends StatelessWidget {
  const _PointButton({required this.team, required this.color, required this.onTap});
  final String team;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Raised(
        color: AppColors.ball,
        radius: 22,
        depth: 9,
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 92),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            // The same mark as beside the team's score.
            Container(
              width: 44, height: 8,
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: AppColors.ink, width: 1),
              ),
            ),
            Text('Point to', style: AppFonts.body(13)),
            const SizedBox(height: 2),
            SizedBox(
              width: double.infinity,
              child: Text(team,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.display(17)),
            ),
          ]),
        ),
      );
}

/// Games won in each set, for matches that weren't scored point by point.
class _FinalScoreForm extends StatefulWidget {
  const _FinalScoreForm({required this.teams, required this.rules, required this.onSave});
  final List<String> teams;
  final ScoringRules rules;
  /// Returns whether it was saved.
  final Future<bool> Function(List<Map<String, int>> sets) onSave;

  @override
  State<_FinalScoreForm> createState() => _FinalScoreFormState();
}

class _FinalScoreFormState extends State<_FinalScoreForm> {
  late final _fields = [
    for (var side = 0; side < 2; side++)
      [for (var i = 0; i < widget.rules.bestOf; i++) TextEditingController()],
  ];

  @override
  void dispose() {
    for (final c in _fields.expand((f) => f)) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final sets = <Map<String, int>>[];
    for (var i = 0; i < widget.rules.bestOf; i++) {
      final a = int.tryParse(_fields[0][i].text), b = int.tryParse(_fields[1][i].text);
      if (a == null && b == null) continue; // a set that wasn't needed
      if (a == null || b == null) {
        tournamentToast('Fill in both sides of each set that was played.');
        return;
      }
      sets.add({'a': a, 'b': b});
    }
    if (await widget.onSave(sets) && mounted) goBack();
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            for (var i = 0; i < widget.rules.bestOf; i++)
              Container(
                width: 54,
                margin: const EdgeInsets.only(left: 8, bottom: 6),
                child: Text('Set ${i + 1}',
                    textAlign: TextAlign.center, style: AppFonts.mono(11)),
              ),
          ]),
          for (var side = 0; side < 2; side++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: [
                Expanded(child: Text(widget.teams[side], style: AppFonts.body(14, weight: FontWeight.w600))),
                for (var i = 0; i < widget.rules.bestOf; i++)
                  Container(
                    width: 54,
                    margin: const EdgeInsets.only(left: 8),
                    child: Semantics(
                      label: '${widget.teams[side]}, set ${i + 1}',
                      child: TextField(
                      controller: _fields[side][i],
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      maxLength: 2,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: AppFonts.display(16),
                      decoration: InputDecoration(
                        counterText: '',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    )),
                  ),
              ]),
            ),
          Text(
            widget.rules.bestOf == 1
                ? 'Enter the games each team won.'
                : widget.rules.decider == 'super'
                    ? 'Enter the games in each set. For set 3, enter the tie-break points. '
                        'Leave it empty if it wasn\'t played.'
                    : 'Enter the games in each set. Leave set 3 empty if it wasn\'t played.',
            style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.7), height: 1.35),
          ),
          const SizedBox(height: 14),
          ActionButton('Save result', onPressed: _save),
        ],
      );
}
