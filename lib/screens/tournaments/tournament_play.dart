import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../app/routes.dart';
import '../../core/models/padel_score.dart';
import '../../core/models/tournament.dart';
import '../../core/scene/pictures.dart';
import '../../core/scene/tilt.dart';
import '../../core/services/tournament_service.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/court_diagram.dart';
import '../../core/widgets/raised.dart';
import 'tournament_widgets.dart';
import 'web_scores.dart';

/// The finished sets of a match, then the games of the set being played.
List<SetScore> setsToShow(TournamentMatch m, ScoringRules rules) {
  if (m.result != null) return m.result!.sets;
  if (!m.live) return const [];
  final s = PadelScore.of(m.points, rules);
  return [
    ...s.sets,
    if (s.winner == null)
      s.isSuperTieBreak
          ? SetScore(s.pointsA, s.pointsB, isSuper: true)
          : SetScore(s.gamesA, s.gamesB),
  ];
}

/// Both teams with their score, one per line. [large] is for the score screen.
class ScoreLines extends StatelessWidget {
  const ScoreLines({super.key, required this.schedule, required this.match, this.large = false});
  final Schedule schedule;
  final TournamentMatch match;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final rules = schedule.tournament.details.scoring;
    final sets = setsToShow(match, rules);
    final score = match.isLive ? PadelScore.of(match.points, rules) : null;
    final color = large ? Colors.white : AppColors.ink;
    final size = large ? 20.0 : 14.0;

    Widget line(String side) {
      final other = side == 'a' ? 'b' : 'a';
      final won = match.result?.winner == side;
      final lost = match.result?.winner == other;
      return Padding(
        padding: EdgeInsets.symmetric(vertical: large ? 10 : 3),
        child: Row(children: [
          if (large) ...[
            Container(
              width: 8, height: 30,
              decoration: BoxDecoration(
                  color: sideColor(side), borderRadius: BorderRadius.circular(4)),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              schedule.side(match, side, short: !large),
              maxLines: large ? 2 : 1,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.body(large ? 16 : 13,
                  color: match.teamId(side) == null || lost ? color.withOpacity(0.7) : color,
                  weight: won || large ? FontWeight.w700 : FontWeight.w500),
            ),
          ),
          for (final s in sets)
            SizedBox(
              width: large ? 38 : 28,
              child: Text('${s.of(side)}',
                  textAlign: TextAlign.center,
                  style: AppFonts.display(size,
                      color: s.of(side) >= s.of(other) ? color : color.withOpacity(0.7),
                      weight: s.of(side) > s.of(other) ? FontWeight.w800 : FontWeight.w500)),
            ),
          if (score != null && score.winner == null && !score.isSuperTieBreak)
            Container(
              width: large ? 52 : 34,
              margin: const EdgeInsets.only(left: 4),
              padding: const EdgeInsets.symmetric(vertical: 1),
              decoration: BoxDecoration(
                  color: AppColors.ball, borderRadius: BorderRadius.circular(6)),
              child: Text(score.pointLabel(side),
                  textAlign: TextAlign.center,
                  style: AppFonts.display(large ? 18 : 12)),
            ),
          if (match.result != null)
            // The same width on both lines, so that the sets stay in columns.
            SizedBox(
              width: large ? 30 : 24,
              child: won
                  ? Icon(Icons.check_circle_rounded,
                      semanticLabel: 'Winner',
                      size: large ? 22 : 16, color: large ? AppColors.ball : AppColors.success)
                  : null,
            ),
        ]),
      );
    }

    return Column(children: [line('a'), line('b')]);
  }
}

String resultNote(MatchResult? r) => switch (r?.kind) {
      'walkover' => 'Walkover',
      'retired' => 'Retired',
      _ => '',
    };

class MatchCard extends StatelessWidget {
  const MatchCard({super.key, required this.schedule, required this.match, this.compact = false});
  final Schedule schedule;
  final TournamentMatch match;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final m = match;
    final when = DateFormat(compact ? 'EEE h:mm a' : 'h:mm a').format(m.startsAt.toLocal());
    final note = resultNote(m.result);
    final canScore = !compact &&
        schedule.tournament.canScore(m, TournamentService.instance.myUid);
    return TournamentCard(
      padding: compact ? 10 : 14,
      onTap: () => openMatch(schedule, m),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(
                [
                  if (!compact) schedule.title(m),
                  when,
                  'Court ${m.court}',
                  if (note.isNotEmpty) note,
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.mono(10, color: AppColors.ink.withOpacity(0.7)),
              ),
            ),
            if (m.isLive) const LiveChip(),
          ]),
          SizedBox(height: compact ? 2 : 6),
          ScoreLines(schedule: schedule, match: m),
          if (canScore)
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: KeepScoreButton(schedule: schedule, match: m),
              ),
            ),
        ],
      ),
    );
  }
}

void openMatch(Schedule schedule, TournamentMatch m) =>
    Get.toNamed(Routes.score, arguments: (schedule.tournament.id, m.id));

/// For the organiser, on a match that can be scored now.
class KeepScoreButton extends StatelessWidget {
  const KeepScoreButton({super.key, required this.schedule, required this.match});
  final Schedule schedule;
  final TournamentMatch match;

  @override
  Widget build(BuildContext context) => Raised(
        color: AppColors.ball,
        radius: 14,
        depth: 4,
        onTap: () => openMatch(schedule, match),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.scoreboard_outlined, size: 18, color: AppColors.ink),
          const SizedBox(width: 8),
          Flexible(
            child: Text(match.live ? 'Continue scoring' : 'Keep score',
                style: AppFonts.body(14, weight: FontWeight.w700)),
          ),
        ]),
      );
}

/// Shows the organiser which match to score next, first thing on the page.
class _NextToScore extends StatelessWidget {
  const _NextToScore({required this.schedule, required this.match});
  final Schedule schedule;
  final TournamentMatch match;

  @override
  Widget build(BuildContext context) {
    final m = match;
    return TournamentCard(
      color: AppColors.blue800,
      onTap: () => openMatch(schedule, m),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.live ? 'You are scoring' : 'Next to score',
                  style: AppFonts.body(13, color: AppColors.ball, weight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('${schedule.side(m, 'a')} against ${schedule.side(m, 'b')}',
                  style: AppFonts.display(17, color: Colors.white)),
              const SizedBox(height: 4),
              Text(
                  '${schedule.title(m)} · ${DateFormat('EEE h:mm a').format(m.startsAt.toLocal())} · Court ${m.court}',
                  style: AppFonts.body(12, color: Colors.white.withOpacity(0.9))),
            ]),
          ),
          MiniCourt(players: onCourt(schedule.tournament, m), size: const Size(120, 92)),
        ]),
        const SizedBox(height: 10),
        SizedBox(width: double.infinity, child: Center(child: KeepScoreButton(schedule: schedule, match: m))),
      ]),
    );
  }
}

/// All matches: the ones being played, then day by day.
class MatchesTab extends StatefulWidget {
  const MatchesTab({super.key, required this.schedule, required this.myUid});
  final Schedule schedule;
  final String? myUid;

  @override
  State<MatchesTab> createState() => _MatchesTabState();
}

class _MatchesTabState extends State<MatchesTab> {
  bool _onlyMine = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.schedule;
    final myTeam = s.tournament.teamOf(widget.myUid)?.id;
    final matches = _onlyMine
        ? s.matches.where((m) => m.a == myTeam || m.b == myTeam).toList()
        : s.matches;
    final live = matches.where((m) => m.isLive).toList();
    final toScore = s.matches.where((m) => s.tournament.canScore(m, widget.myUid));
    final next = toScore.where((m) => m.live).firstOrNull ?? toScore.firstOrNull;
    final days = <String, List<TournamentMatch>>{};
    for (final m in matches.where((m) => !m.isLive)) {
      (days[DateFormat('EEEE d MMMM').format(m.startsAt.toLocal())] ??= []).add(m);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        if (next != null) _NextToScore(schedule: s, match: next),
        WebScoresCard(
            tournament: s.tournament, isOrganiser: s.tournament.organiserUid == widget.myUid),
        if (myTeam != null)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Only my matches', style: AppFonts.body(14)),
            value: _onlyMine,
            onChanged: (v) => setState(() => _onlyMine = v),
          ),
        for (final MapEntry(key: title, value: list) in {
          if (live.isNotEmpty) 'On court now': live,
          ...days,
        }.entries) ...[
          SectionTitle(title),
          for (final m in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TiltOnScroll(child: MatchCard(schedule: s, match: m)),
            ),
        ],
      ],
    );
  }
}

class StandingsTab extends StatelessWidget {
  const StandingsTab({super.key, required this.tournament, required this.myUid});
  final Tournament tournament;
  final String? myUid;

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    final isLeague = t.details.format == TournamentFormat.league;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        for (final (i, rows) in t.standings.indexed) ...[
          SectionTitle(isLeague ? 'Table' : groupName(i)),
          TournamentCard(
            padding: 12,
            child: Column(children: [
              _row('', 'Team', const ['P', 'W', 'L', 'Sets', 'Games'], heading: true),
              for (final (place, r) in rows.indexed)
                _row(
                  '${place + 1}',
                  t.team(r.team)?.shortName ?? '',
                  ['${r.played}', '${r.won}', '${r.lost}', _signed(r.setDifference), _signed(r.gameDifference)],
                  goesThrough: !isLeague && place < 2,
                  mine: t.team(r.team)?.has(myUid) ?? false,
                ),
            ]),
          ),
        ],
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            '${isLeague ? '' : 'The top two of each group go through. '}'
            'Level teams are split by the match between them if there are two, '
            'then by sets and games difference.',
            style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.7), height: 1.35),
          ),
        ),
      ],
    );
  }

  static String _signed(int n) => n > 0 ? '+$n' : '$n';

  Widget _row(String place, String team, List<String> cells,
      {bool heading = false, bool goesThrough = false, bool mine = false}) {
    final style = heading
        ? AppFonts.mono(10, color: AppColors.ink.withOpacity(0.7))
        : AppFonts.body(12, weight: mine ? FontWeight.w800 : FontWeight.w500);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(children: [
        Container(
          width: 22,
          alignment: Alignment.center,
          decoration: goesThrough
              ? BoxDecoration(color: AppColors.ball, borderRadius: BorderRadius.circular(6))
              : null,
          child: Text(place, style: style),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(team, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
        for (final (i, c) in cells.indexed)
          SizedBox(width: i < 3 ? 26 : 46, 
              child: FittedBox(
                  fit: BoxFit.scaleDown, child: Text(c, maxLines: 1, style: style))),
      ]),
    );
  }
}

/// The knockout, one column per round. Scrolls both ways.
class BracketTab extends StatelessWidget {
  const BracketTab({super.key, required this.schedule});
  final Schedule schedule;

  static const _width = 236.0, _gap = 28.0, _title = 40.0, _trophy = 104.0;

  @override
  Widget build(BuildContext context) {
    final s = schedule;
    // Grows with the phone's own text size.
    final height = MediaQuery.textScalerOf(context).scale(98) + 34;
    final firstRound = 1 << (s.rounds - 1);
    double middle(int round, int index) =>
        _title + (index + 0.5) * (1 << (round - 1)) * height;
    double left(int round) => (round - 1) * (_width + _gap);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none, // or the shadows would end in a line
        child: SizedBox(
          width: left(s.rounds) + _width + _trophy,
          height: _title + firstRound * height,
          child: CustomPaint(
            painter: _BracketLines([
              for (final m in s.knockout)
                for (final src in [m.srcA, m.srcB])
                  if (src != null && src.startsWith('match:'))
                    if (s.match(src.substring(6)) case final from?)
                      (
                        Offset(left(from.round) + _width, middle(from.round, from.index)),
                        Offset(left(m.round), middle(m.round, m.index)),
                      ),
            ]),
            child: Stack(children: [
              Positioned(
                left: left(s.rounds) + _width + 12,
                top: middle(s.rounds, 0) - 50,
                child: const TurningTrophy(size: Size(_trophy - 12, 100)),
              ),
              for (var r = 1; r <= s.rounds; r++)
                Positioned(
                  left: left(r), top: 0, width: _width,
                  child: Text(knockoutRoundName(r, s.rounds), style: AppFonts.display(14)),
                ),
              for (final m in s.knockout)
                Positioned(
                  left: left(m.round), width: _width,
                  top: middle(m.round, m.index) - height / 2, height: height,
                  child: Center(child: MatchCard(schedule: s, match: m, compact: true)),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _BracketLines extends CustomPainter {
  _BracketLines(this.lines);
  final List<(Offset, Offset)> lines;

  @override
  void paint(Canvas canvas, Size size) {
    Paint line(Color color) => Paint()
      ..color = color
      ..strokeWidth = 5
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    // Standing off the page like the cards.
    final edge = line(const Color(0xFF93A6DC)), top = line(AppColors.blue200);
    for (final (from, to) in lines) {
      final x = (from.dx + to.dx) / 2;
      final path = Path()
        ..moveTo(from.dx, from.dy)
        ..lineTo(x, from.dy)
        ..lineTo(x, to.dy)
        ..lineTo(to.dx, to.dy);
      canvas
        ..drawPath(path.shift(const Offset(0, 3)), edge)
        ..drawPath(path, top);
    }
  }

  @override
  bool shouldRepaint(_BracketLines old) => true;
}
