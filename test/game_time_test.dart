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
}
