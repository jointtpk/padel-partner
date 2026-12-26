import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:intl/intl.dart';

import 'padel_score.dart';

enum TournamentFormat {
  knockout('Knockout', 'Lose once and you are out.', 2, 32),
  league('League', 'Everyone plays everyone. Most wins takes it.', 2, 12),
  groups('Groups, then knockout',
      'The top two of each group go through to the knockout.', 6, 32);

  const TournamentFormat(this.label, this.about, this.minTeams, this.maxTeams);
  final String label;
  final String about;
  final int minTeams;
  final int maxTeams;

  /// How many matches [teams] teams play in all. Mirrors functions/src/draw.js.
  int matchCount(int teams) {
    switch (this) {
      case TournamentFormat.knockout:
        return teams - 1;
      case TournamentFormat.league:
        return teams * (teams - 1) ~/ 2;
      case TournamentFormat.groups:
        final groups = teams < 12 ? 2 : (teams < 24 ? 4 : 8);
        var n = groups * 2 - 1;
        for (var g = 0; g < groups; g++) {
          final size = teams ~/ groups + (g < teams % groups ? 1 : 0);
          n += size * (size - 1) ~/ 2;
        }
        return n;
    }
  }
}

DateTime? _time(Object? v) => v is Timestamp ? v.toDate() : v as DateTime?;

Map<String, dynamic> _map(Object? v) =>
    v is Map ? v.map((k, x) => MapEntry('$k', x)) : <String, dynamic>{};

List<Map<String, dynamic>> _maps(Object? v) =>
    v is List ? v.map(_map).toList() : const [];

/// What the organiser fills in. Dates are 'yyyy-MM-dd' and times 'HH:mm', both
/// in Pakistan time.
class TournamentDetails {
  const TournamentDetails({
    required this.name,
    required this.club,
    required this.area,
    required this.description,
    required this.format,
    required this.maxTeams,
    required this.inviteOnly,
    required this.startsOn,
    required this.endsOn,
    required this.registerBy,
    required this.dayStart,
    required this.dayEnd,
    required this.courts,
    required this.matchMinutes,
    required this.scoring,
  });

  factory TournamentDetails.fromMap(Map<String, dynamic> m) => TournamentDetails(
        name: m['name'] as String,
        club: m['club'] as String,
        area: m['area'] as String? ?? '',
        description: m['description'] as String? ?? '',
        format: TournamentFormat.values.byName(m['format'] as String),
        maxTeams: m['maxTeams'] as int,
        inviteOnly: m['registration'] == 'invite',
        startsOn: m['startsOn'] as String,
        endsOn: m['endsOn'] as String,
        registerBy: m['registerBy'] as String,
        dayStart: m['dayStart'] as String,
        dayEnd: m['dayEnd'] as String,
        courts: m['courts'] as int,
        matchMinutes: m['matchMinutes'] as int,
        scoring: ScoringRules.fromMap(_map(m['scoring'])),
      );

  final String name;
  final String club;
  final String area;
  final String description;
  final TournamentFormat format;
  final int maxTeams;
  final bool inviteOnly;
  final String startsOn;
  final String endsOn;
  final String registerBy;
  final String dayStart;
  final String dayEnd;
  final int courts;
  final int matchMinutes;
  final ScoringRules scoring;

  Map<String, dynamic> toMap() => {
        'name': name,
        'club': club,
        'area': area,
        'description': description,
        'format': format.name,
        'maxTeams': maxTeams,
        'registration': inviteOnly ? 'invite' : 'open',
        'startsOn': startsOn,
        'endsOn': endsOn,
        'registerBy': registerBy,
        'dayStart': dayStart,
        'dayEnd': dayEnd,
        'courts': courts,
        'matchMinutes': matchMinutes,
        'scoring': scoring.toMap(),
      };

  String get place => area.isEmpty ? club : '$club, $area';

  String get dates {
    final a = DateTime.parse(startsOn), b = DateTime.parse(endsOn);
    final end = DateFormat('d MMM yyyy').format(b);
    if (a == b) return DateFormat('EEE d MMM yyyy').format(a);
    final sameMonth = a.year == b.year && a.month == b.month;
    return '${DateFormat(sameMonth ? 'd' : 'd MMM').format(a)} to $end';
  }

  /// How many matches fit in the playing hours on all courts.
  int get matchSlots {
    int minutes(String t) => int.parse(t.substring(0, 2)) * 60 + int.parse(t.substring(3));
    var length = minutes(dayEnd) - minutes(dayStart);
    if (length <= 0) length += 24 * 60; // play past midnight
    final days = DateTime.parse('${endsOn}T00:00Z')
            .difference(DateTime.parse('${startsOn}T00:00Z'))
            .inDays + 1;
    return days < 1 ? 0 : days * (length ~/ matchMinutes) * courts;
  }
}

class TournamentPlayer {
  const TournamentPlayer({
    required this.name,
    this.uid,
    this.isPro = false,
    this.initials = '',
    this.avatarColor,
  });

  factory TournamentPlayer.fromMap(Map<String, dynamic> m) => TournamentPlayer(
        name: m['name'] as String? ?? 'Player',
        uid: m['uid'] as String?,
        isPro: m['isPro'] == true,
        initials: m['initials'] as String? ?? '',
        avatarColor: (m['avatarColor'] as num?)?.toInt(),
      );

  final String name;

  /// Null for a player who was entered by name.
  final String? uid;
  final bool isPro;
  final String initials;
  final int? avatarColor;
}

class TournamentTeam {
  const TournamentTeam({required this.id, required this.players});

  factory TournamentTeam.fromMap(Map<String, dynamic> m) => TournamentTeam(
        id: m['id'] as String,
        players: _maps(m['players']).map(TournamentPlayer.fromMap).toList(),
      );

  final String id;
  final List<TournamentPlayer> players;

  String get name => players.map((p) => p.name).join(' & ');

  /// First names only, for the bracket and the scoreboard.
  String get shortName =>
      players.map((p) => p.name.trim().split(RegExp(r'\s+')).first).join(' & ');

  bool has(String? uid) => uid != null && players.any((p) => p.uid == uid);
}

class StandingsRow {
  StandingsRow.fromMap(Map<String, dynamic> m)
      : team = m['team'] as String,
        played = m['played'] as int,
        won = m['won'] as int,
        lost = m['lost'] as int,
        setDifference = (m['setsFor'] as int) - (m['setsAgainst'] as int),
        gameDifference = (m['gamesFor'] as int) - (m['gamesAgainst'] as int);

  final String team;
  final int played, won, lost, setDifference, gameDifference;
}

class Tournament {
  Tournament({
    required this.id,
    required this.details,
    required this.status,
    required this.organiserUid,
    required this.organiser,
    required this.memberUids,
    required this.teams,
    required this.standings,
    required this.registrationEndsAt,
    this.champion,
    this.playerUids,
    this.webScores = false,
  });

  factory Tournament.fromMap(String id, Map<String, dynamic> m) => Tournament(
        id: id,
        details: TournamentDetails.fromMap(m),
        status: m['status'] as String,
        organiserUid: m['organiserUid'] as String,
        organiser: TournamentPlayer.fromMap(_map(m['organiser'])),
        memberUids: (m['memberUids'] as List).cast<String>(),
        teams: _maps(m['teams']).map(TournamentTeam.fromMap).toList(),
        standings: [
          for (final g in _maps(m['standings']))
            _maps(g['rows']).map(StandingsRow.fromMap).toList(),
        ],
        registrationEndsAt: _time(m['registrationEndsAt'])!,
        champion: m['champion'] as String?,
        playerUids: (m['playerUids'] as List?)?.cast<String>(),
        webScores: m['webScores'] == true,
      );

  final String id;
  final TournamentDetails details;
  final String status; // 'registration' | 'live' | 'finished' | 'cancelled'
  final String organiserUid;
  final TournamentPlayer organiser;
  final List<String> memberUids;
  final List<TournamentTeam> teams;

  /// One table per group, best team first.
  final List<List<StandingsRow>> standings;
  final DateTime registrationEndsAt;
  final String? champion;

  /// Whom the server lets into the chat besides the organiser. Null if the
  /// tournament is from before there were chats and nobody has opened it yet.
  final List<String>? playerUids;

  /// Whether anyone with the web address can follow the scores.
  final bool webScores;

  bool get isDrawn => status == 'live' || status == 'finished';
  bool get isFull => teams.length >= details.maxTeams;
  bool isOpenAt(DateTime now) =>
      status == 'registration' && now.isBefore(registrationEndsAt);

  /// Whether [uid] can keep the score of [m] now.
  bool canScore(TournamentMatch m, String? uid) =>
      uid == organiserUid && status == 'live' && m.isReady && m.result == null;

  TournamentTeam? team(String? id) =>
      teams.where((t) => t.id == id).firstOrNull;
  TournamentTeam? teamOf(String? uid) =>
      teams.where((t) => t.has(uid)).firstOrNull;

  /// The chat is for the organiser and everyone in a team.
  bool hasChatFor(String? uid) =>
      uid != null && (uid == organiserUid || teamOf(uid) != null);

  TournamentPlayer? player(String uid) => uid == organiserUid
      ? organiser
      : teamOf(uid)?.players.firstWhere((p) => p.uid == uid);

  String statusLabel(DateTime now) => switch (status) {
        'live' => 'On now',
        'finished' => 'Finished',
        'cancelled' => 'Cancelled',
        _ when !isOpenAt(now) => 'Registration closed',
        _ when isFull => 'Full',
        _ => details.inviteOnly ? 'Invite only' : 'Open to enter',
      };
}

class MatchResult {
  const MatchResult({required this.winner, required this.kind, required this.sets});

  factory MatchResult.fromMap(Map<String, dynamic> m) => MatchResult(
        winner: m['winner'] as String,
        kind: m['kind'] as String,
        sets: _maps(m['sets']).map(SetScore.fromMap).toList(),
      );

  final String winner; // 'a' | 'b'
  final String kind; // 'played' | 'walkover' | 'retired'
  final List<SetScore> sets;
}

class TournamentMatch {
  const TournamentMatch({
    required this.id,
    required this.stage,
    required this.round,
    required this.index,
    required this.court,
    required this.startsAt,
    this.group,
    this.a,
    this.b,
    this.srcA,
    this.srcB,
    this.points = '',
    this.live = false,
    this.result,
    this.isPending = false,
  });

  factory TournamentMatch.fromMap(Map<String, dynamic> m, {bool isPending = false}) =>
      TournamentMatch(
        id: m['id'] as String,
        stage: m['stage'] as String,
        group: m['group'] as int?,
        round: m['round'] as int,
        index: m['index'] as int,
        court: m['court'] as int,
        startsAt: _time(m['startsAt'])!,
        a: m['a'] as String?,
        b: m['b'] as String?,
        srcA: m['srcA'] as String?,
        srcB: m['srcB'] as String?,
        points: m['points'] as String? ?? '',
        live: m['live'] == true,
        result: m['result'] == null ? null : MatchResult.fromMap(_map(m['result'])),
        isPending: isPending,
      );

  final String id;
  final String stage; // 'group' | 'knockout'
  final int? group;
  final int round;
  final int index;
  final int court;
  final DateTime startsAt;

  /// Team ids, or null while they aren't known.
  final String? a;
  final String? b;

  /// Where a team comes from: 'match:k1_0' or 'group:0:1'.
  final String? srcA;
  final String? srcB;
  final String points;
  final bool live;
  final MatchResult? result;

  /// Whether this phone still has a change to send.
  final bool isPending;

  bool get isKnockout => stage == 'knockout';
  bool get isLive => live && result == null;
  bool get isReady => a != null && b != null;

  String? teamId(String side) => side == 'a' ? a : b;
}

String groupName(int group) => 'Group ${String.fromCharCode(65 + group)}';

/// 'Final', 'Semi-final' and so on. [rounds] is how many knockout rounds there are.
String knockoutRoundName(int round, int rounds) => switch (rounds - round) {
      0 => 'Final',
      1 => 'Semi-final',
      2 => 'Quarter-final',
      final left => 'Round of ${2 << left}',
    };

/// A tournament's matches, with the names that depend on all of them.
class Schedule {
  Schedule(this.tournament, Iterable<TournamentMatch> all)
      : matches = [...all]..sort((x, y) {
          final byTime = x.startsAt.compareTo(y.startsAt);
          return byTime != 0 ? byTime : x.court.compareTo(y.court);
        });

  final Tournament tournament;
  final List<TournamentMatch> matches;

  late final List<TournamentMatch> knockout =
      matches.where((m) => m.isKnockout).toList();
  late final int rounds =
      knockout.fold(0, (n, m) => m.round > n ? m.round : n);

  TournamentMatch? match(String id) => matches.where((m) => m.id == id).firstOrNull;

  String title(TournamentMatch m) {
    if (!m.isKnockout) {
      return tournament.details.format == TournamentFormat.league
          ? 'Round ${m.round}'
          : groupName(m.group ?? 0);
    }
    final name = knockoutRoundName(m.round, rounds);
    return m.round == rounds ? name : '$name ${m.index + 1}';
  }

  /// The team's name, or who it will be.
  String side(TournamentMatch m, String side, {bool short = true}) {
    final team = tournament.team(m.teamId(side));
    if (team != null) return short ? team.shortName : team.name;
    final src = ((side == 'a' ? m.srcA : m.srcB) ?? '').split(':');
    if (src.first == 'match') {
      final from = match(src[1]);
      if (from != null) return 'Winner of ${title(from).toLowerCase()}';
    } else if (src.first == 'group') {
      final place = src[2] == '0' ? 'Winner' : 'Runner-up';
      return '$place of ${groupName(int.parse(src[1]))}';
    }
    return 'To be decided';
  }
}
