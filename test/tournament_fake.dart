import 'dart:async';

import 'package:padel_partner/core/models/booking.dart';
import 'package:padel_partner/core/models/tournament.dart';
import 'package:padel_partner/core/services/tournament_service.dart';

TournamentDetails sampleDetails({
  String name = 'Winter Cup',
  String format = 'knockout',
  String registration = 'open',
  int maxTeams = 8,
  String dayStart = '10:00',
  String dayEnd = '22:00',
}) =>
    TournamentDetails.fromMap({
      'name': name, 'club': 'Padel Up', 'area': 'DHA Phase 6, Karachi',
      'description': 'Rs 5,000 per team. Trophies for the winners and runners-up.',
      'format': format, 'maxTeams': maxTeams, 'registration': registration,
      'startsOn': '2027-01-02', 'endsOn': '2027-01-03', 'registerBy': '2026-12-30',
      'dayStart': dayStart, 'dayEnd': dayEnd, 'courts': 2, 'matchMinutes': 60,
      'scoring': {'bestOf': 3, 'setTo': 6, 'deuce': 'golden', 'decider': 'super'},
    });

const _names = [
  ['Ali Khan', 'Sana Tariq'], ['Bilal Ahmed', 'Omar Sheikh'], ['Hina Raza', 'Zara Malik'],
  ['Danish Iqbal', 'Faisal Noor'], ['Ayesha Siddiqui', 'Maryam Butt'], ['Hamza Ali', 'Usman Ghani'],
];

List<TournamentTeam> _teams(int n) => [
      for (var i = 0; i < n; i++)
        TournamentTeam(id: 't$i', players: [for (final p in _names[i]) TournamentPlayer(name: p, uid: 'u_$p')]),
    ];

StandingsRow _row(String team, int won, int lost, int sets, int games) => StandingsRow.fromMap({
      'team': team, 'played': won + lost, 'won': won, 'lost': lost,
      'setsFor': sets > 0 ? sets : 0, 'setsAgainst': sets < 0 ? -sets : 0,
      'gamesFor': games > 0 ? games : 0, 'gamesAgainst': games < 0 ? -games : 0,
    });

Tournament _tournament(String id, TournamentDetails d, String status, int teams,
        [List<List<StandingsRow>> standings = const [], bool webScores = false]) =>
    Tournament(
      id: id, details: d, status: status, organiserUid: 'boss',
      organiser: const TournamentPlayer(name: 'Hasnain', uid: 'boss', isPro: true),
      memberUids: const ['boss'], teams: _teams(teams), standings: standings,
      webScores: webScores,
      registrationEndsAt: DateTime.now().add(const Duration(days: 3)),
    );

/// Tournaments kept in memory, stored a moment after each change as Firestore
/// would. No Firebase needed.
class FakeTournaments extends TournamentService {
  String uid = 'boss';
  final writes = <String>[];
  final calls = <(String, Map<String, dynamic>)>[];
  final _changed = StreamController<void>.broadcast();

  late final _all = {
    for (final t in [
      _tournament('cup', sampleDetails(maxTeams: 4), 'live', 4),
      _tournament('signup', sampleDetails(name: 'Ramadan Night League', format: 'league', registration: 'invite'), 'registration', 3),
      _tournament('groups', sampleDetails(name: 'Karachi Open', format: 'groups'), 'live', 6, [
        [_row('t0', 2, 0, 4, 11), _row('t2', 1, 1, 0, 2), _row('t4', 0, 2, -4, -13)],
        [_row('t1', 2, 0, 3, 8), _row('t5', 1, 1, 1, 1), _row('t3', 0, 2, -4, -9)],
      ]),
    ])
      t.id: t,
  };

  /// Whether the organiser put the scores on the web.
  bool webScores = false;

  final _points = {'k1_1': '${'aaaabbbb' * 4}aaaaaaaa${'bbbbaaaa' * 2}bbbab'};

  String pointsOf(String matchId) => _points[matchId]!;
  void setPoints(String matchId, String points) {
    _points[matchId] = points;
    _changed.add(null);
  }

  TournamentMatch _match(String id, int round, int index, int hour,
          {String? a, String? b, String? srcA, String? srcB, MatchResult? result}) =>
      TournamentMatch(
        id: id, stage: 'knockout', round: round, index: index, court: index + 1,
        startsAt: DateTime(2027, 1, 2, hour), a: a, b: b, srcA: srcA, srcB: srcB,
        points: _points[id] ?? '', live: _points[id] != null, result: result,
      );

  List<TournamentMatch> get _matches => [
        _match('k1_0', 1, 0, 10, a: 't0', b: 't3',
            result: MatchResult.fromMap({
              'winner': 'a', 'kind': 'played',
              'sets': [{'a': 6, 'b': 4}, {'a': 6, 'b': 7}, {'a': 10, 'b': 8, 'super': true}],
            })),
        _match('k1_1', 1, 1, 10, a: 't1', b: 't2'),
        _match('k2_0', 2, 0, 11, a: 't0', srcA: 'match:k1_0', srcB: 'match:k1_1'),
      ];

  Stream<T> _live<T>(T Function() read) async* {
    yield read();
    yield* _changed.stream.map((_) => read());
  }

  @override
  String? get myUid => uid;
  @override
  Stream<List<Tournament>> watchMine() => _live(() => [_all['signup']!, _all['cup']!]);
  @override
  Stream<List<Tournament>> watchOpen() => _live(() => [_all['groups']!, _all['cup']!]);
  bool _needsPro = false;
  void setNeedsPro(bool value) {
    _needsPro = value;
    _changed.add(null);
  }

  @override
  Stream<bool> watchNeedsPro() => _live(() => _needsPro);
  @override
  Stream<Tournament?> watch(String id) => _live(() {
        final t = _all[id];
        return t == null || !webScores
            ? t
            : _tournament(id, t.details, t.status, t.teams.length, t.standings, true);
      });
  @override
  Stream<List<TournamentMatch>> watchMatches(String id) =>
      _live(() => id == 'signup' ? const [] : _matches);
  @override
  Future<String> inviteCode(String id) async => 'ABCD2345';

  final chat = <ChatMessage>[];
  bool chatFails = false;
  void addMessage(ChatMessage m) {
    chat.add(m);
    _changed.add(null);
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String id) =>
      _live(() => id == 'cup' ? [...chat] : const []);
  @override
  Future<void> sendMessage(String id, ChatMessage message) async {
    if (chatFails) throw StateError('refused');
    addMessage(ChatMessage(
        from: message.from, text: message.text, t: message.t,
        sentAt: DateTime.now().microsecondsSinceEpoch));
  }

  @override
  Future<Map<String, dynamic>> run(String action, String id,
      [Map<String, dynamic> data = const {}]) async {
    calls.add((action, data));
    if (action == 'setWebScores') {
      webScores = data['on'] as bool;
      _changed.add(null);
    }
    return {};
  }

  @override
  Future<void> updateMatch(String id, String matchId,
      {String? points, bool? live, int? court, DateTime? startsAt}) async {
    if (points == null) return;
    writes.add(points);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    setPoints(matchId, points);
  }
}
