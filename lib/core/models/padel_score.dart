/// How a tournament's matches are scored. The options follow the FIP Rules of
/// Padel, 2026.
class ScoringRules {
  const ScoringRules({
    this.bestOf = 3,
    this.setTo = 6,
    this.deuce = 'golden',
    this.decider = 'super',
  });

  factory ScoringRules.fromMap(Map<String, dynamic> m) => ScoringRules(
        bestOf: m['bestOf'] as int? ?? 3,
        setTo: m['setTo'] as int? ?? 6,
        deuce: m['deuce'] as String? ?? 'advantage',
        decider: m['decider'] as String? ?? 'set',
      );

  final int bestOf; // 1 | 3
  final int setTo; // 6, or 4 for mini-sets
  final String deuce; // 'advantage' | 'golden' | 'star'
  final String decider; // 'set' | 'super' (a tie-break to 10)

  Map<String, dynamic> toMap() =>
      {'bestOf': bestOf, 'setTo': setTo, 'deuce': deuce, 'decider': decider};

  String get summary => [
        bestOf == 1 ? 'One set' : 'Best of 3 sets',
        if (setTo == 4) 'first to 4 games',
        switch (deuce) {
          'golden' => 'golden point',
          'star' => 'star point',
          _ => 'advantage',
        },
        if (bestOf == 3 && decider == 'super') 'super tie-break decider',
      ].join(', ');
}

/// One finished set. [ta] and [tb] are the tie-break points, when known.
class SetScore {
  const SetScore(this.a, this.b, {this.ta, this.tb, this.isSuper = false});

  factory SetScore.fromMap(Map<String, dynamic> m) => SetScore(
        m['a'] as int, m['b'] as int,
        ta: m['ta'] as int?, tb: m['tb'] as int?,
        isSuper: m['super'] == true,
      );

  final int a;
  final int b;
  final int? ta;
  final int? tb;
  final bool isSuper;

  int of(String side) => side == 'a' ? a : b;
}

/// The score after a list of points such as 'aabab', one letter per point won.
///
/// The server has the same rules in functions/src/scoring.js and decides the
/// result. Both are tested against test/shared/scoring_cases.json.
class PadelScore {
  PadelScore._(this.rules);

  factory PadelScore.of(String points, ScoringRules rules) {
    final s = PadelScore._(rules);
    for (var i = 0; i < points.length && s.winner == null; i++) {
      s._add(points[i]);
    }
    return s;
  }

  final ScoringRules rules;
  final sets = <SetScore>[];
  int gamesA = 0, gamesB = 0;
  int pointsA = 0, pointsB = 0;
  int _setsA = 0, _setsB = 0;

  /// 'a' or 'b' once the match is over.
  String? winner;

  bool get isSuperTieBreak =>
      rules.decider == 'super' && rules.bestOf == 3 && _setsA == 1 && _setsB == 1;
  bool get isTieBreak => gamesA == rules.setTo && gamesB == rules.setTo;

  int games(String side) => side == 'a' ? gamesA : gamesB;

  void _add(String side) {
    final isA = side == 'a';
    isA ? pointsA++ : pointsB++;
    final mine = isA ? pointsA : pointsB;
    final lead = mine - (isA ? pointsB : pointsA);
    if (isSuperTieBreak) {
      if (mine >= 10 && lead >= 2) {
        _endSet(isA, SetScore(pointsA, pointsB, isSuper: true));
      }
    } else if (isTieBreak) {
      if (mine >= 7 && lead >= 2) {
        isA ? gamesA++ : gamesB++;
        _endSet(isA, SetScore(gamesA, gamesB, ta: pointsA, tb: pointsB));
      }
    } else if (mine >= 4 &&
        (lead >= 2 ||
            rules.deuce == 'golden' ||
            (rules.deuce == 'star' && mine == 6))) {
      isA ? gamesA++ : gamesB++;
      pointsA = pointsB = 0;
      final won = isA ? gamesA : gamesB;
      if (won >= rules.setTo && won - (isA ? gamesB : gamesA) >= 2) {
        _endSet(isA, SetScore(gamesA, gamesB));
      }
    }
  }

  void _endSet(bool isA, SetScore set) {
    sets.add(set);
    gamesA = gamesB = pointsA = pointsB = 0;
    final won = isA ? ++_setsA : ++_setsB;
    if (won == (rules.bestOf + 1) ~/ 2) winner = isA ? 'a' : 'b';
  }

  /// '0', '15', '30', '40' or 'AD'; plain numbers in a tie-break.
  String pointLabel(String side) {
    final mine = side == 'a' ? pointsA : pointsB;
    final theirs = side == 'a' ? pointsB : pointsA;
    if (isSuperTieBreak || isTieBreak) return '$mine';
    if (mine > 3 && mine > theirs) return 'AD';
    return const ['0', '15', '30', '40'][mine.clamp(0, 3)];
  }

  /// What is special about the next point, or null.
  String? get situation {
    if (winner != null) return null;
    if (isSuperTieBreak) return 'Super tie-break, first to 10';
    if (isTieBreak) return 'Tie-break, first to 7';
    if (pointsA < 3 || pointsA != pointsB) return null;
    if (rules.deuce == 'golden') return 'Golden point';
    if (rules.deuce == 'star' && pointsA == 5) return 'Star point';
    return 'Deuce';
  }
}
