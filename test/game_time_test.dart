import 'package:flutter_test/flutter_test.dart';
import 'package:padel_partner/core/models/game.dart';
import 'package:padel_partner/core/models/game_time.dart';

void main() {
  // Wednesday 23 December 2026, 1:30 AM in Pakistan, still Tuesday in UTC.
  final now = DateTime.utc(2026, 12, 22, 20, 30);
  DateTime at(int? ms) => DateTime.fromMillisecondsSinceEpoch(ms!, isUtc: true);

  test('days are counted in Pakistan time', () {
    expect(at(GameTime.startOf('Today', 20, 0, now)), DateTime.utc(2026, 12, 23, 15));
    expect(at(GameTime.startOf('Tomorrow', 20, 0, now)), DateTime.utc(2026, 12, 24, 15));
    expect(at(GameTime.startOf('Saturday', 0, 30, now)), DateTime.utc(2026, 12, 25, 19, 30));
    expect(at(GameTime.startOf('Monday', 20, 0, now)), DateTime.utc(2026, 12, 28, 15));
    expect(at(GameTime.startOf('Wednesday', 20, 0, now)), DateTime.utc(2026, 12, 23, 15)); // still ahead today
    expect(at(GameTime.startOf('Wednesday', 1, 0, now)), DateTime.utc(2026, 12, 29, 20)); // already passed
  });

  test('a stored start time decides whether a game has started', () {
    final tomorrow = {'id': 'g_1', 'when': 'Tomorrow', 'time': '8:00 PM'};
    expect(GameTime.hasStarted(Game.fromMap(tomorrow)), isFalse);
    expect(GameTime.hasStarted(Game.fromMap({...tomorrow, 'startsAt': 5})), isTrue);
  });

  test('changing only the time keeps the day', () {
    final start = GameTime.startOf('Tomorrow', 20, 0, now);
    expect(at(GameTime.sameDayAt(start!, 1, 0)), DateTime.utc(2026, 12, 23, 20));
  });

  test('a game without a start time never overwrites one on the server', () {
    final old = Game.fromMap({'id': 'g_1'});
    expect(old.toMap().containsKey('startsAt'), isFalse);
    expect(Game.fromMap({'id': 'g_1', 'startsAt': 5}).toMap()['startsAt'], 5);
  });

  Game game(String id, String when, {int? startsAt, String duration = '90 min'}) =>
      Game.fromMap({'id': id, 'when': when, 'time': '8:00 PM', 'startsAt': startsAt, 'duration': duration});

  test('games are ordered by start, with unknown ones last', () {
    final games = [
      game('unknown', 'Someday'),
      game('saturday', 'Saturday', startsAt: GameTime.startOf('Saturday', 20, 0, now)),
      game('old app', 'Tomorrow'),
      game('today', 'Tomorrow', startsAt: GameTime.startOf('Today', 23, 0, now)),
    ]..sort((a, b) => GameTime.compareStarts(a, b, now));
    expect(games.map((g) => g.id), ['today', 'old app', 'saturday', 'unknown']);
  });

  test('a game is over once its length has passed', () {
    final start = now.millisecondsSinceEpoch;
    final g = game('g', 'Today', startsAt: start, duration: '60 min');
    expect(GameTime.isOver(g, now.add(const Duration(minutes: 59))), isFalse);
    expect(GameTime.isOver(g, now.add(const Duration(minutes: 60))), isTrue);
    expect(GameTime.isOver(game('g', 'Someday'), now), isFalse);
  });

  test('the day shown follows the calendar', () {
    final g = game('g', 'Tomorrow', startsAt: GameTime.startOf('Saturday', 0, 30, now));
    String on(int daysLater) => GameTime.dayLabel(g, now.add(Duration(days: daysLater)));
    expect([on(0), on(2), on(3), on(4), on(5)],
        ['Saturday', 'Tomorrow', 'Today', 'Yesterday', 'Sat 26 Dec']);
    expect(GameTime.dayLabel(game('g', 'Tomorrow'), now), 'Tomorrow');
  });

  test('a game is found under its current day and its weekday', () {
    final g = game('g', 'Tomorrow', startsAt: GameTime.startOf('Today', 20, 0, now)); // Wednesday
    bool on(String day, [DateTime? at]) => GameTime.isOnDay(g, day, at ?? now);
    expect([on('today'), on('wednesday'), on('tomorrow')], [true, true, false]);
    expect(on('wednesday', now.add(const Duration(days: 2))), isFalse); // played
    expect(GameTime.isOnDay(game('g', 'Tomorrow'), 'tomorrow', now), isTrue);
  });
}
