import 'package:intl/intl.dart';

import 'game.dart';

/// Works out when games start. Days and times are in Pakistan time, whatever
/// the phone is set to.
///
/// A game stores what the host picked as text (`'Tomorrow'`, `'6:30 PM'`) and,
/// since the server counts games played, the moment it starts in [Game.startsAt].
class GameTime {
  GameTime._();

  static final RegExp _timeRe =
      RegExp(r'^\s*(\d{1,2}):(\d{2})\s*([AaPp][Mm])\s*$');

  static const _weekdays = [
    'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday',
  ];

  static const _pakistan = Duration(hours: 5); // no daylight saving

  /// The start picked as [when] ('Today', 'Tomorrow' or a weekday) and a time,
  /// in milliseconds. A weekday means its next occurrence that hasn't passed.
  /// Null if [when] can't be understood.
  static int? startOf(String when, int hour, int minute, DateTime now) {
    final today = now.toUtc().add(_pakistan);
    final label = when.trim().toLowerCase();
    int on(int ahead) =>
        _at(today.year, today.month, today.day + ahead, hour, minute);
    if (label == 'today') return on(0);
    if (label == 'tomorrow' || label == 'tmrw') return on(1);
    final weekday = _weekdays.indexOf(label) + 1;
    if (weekday == 0) return null;
    final start = on((weekday - today.weekday) % 7);
    return start > now.millisecondsSinceEpoch
        ? start
        : on((weekday - today.weekday) % 7 + 7);
  }

  /// [startsAt] moved to another time on the same day.
  static int sameDayAt(int startsAt, int hour, int minute) {
    final d = DateTime.fromMillisecondsSinceEpoch(startsAt, isUtc: true)
        .add(_pakistan);
    return _at(d.year, d.month, d.day, hour, minute);
  }

  static int _at(int y, int m, int d, int hour, int minute) =>
      DateTime.utc(y, m, d, hour, minute)
          .subtract(_pakistan)
          .millisecondsSinceEpoch;

  /// True if the game's start time has already passed.
  static bool hasStarted(Game game) {
    final now = DateTime.now();
    final start = startOfGame(game, now);
    return start != null && start <= now.millisecondsSinceEpoch;
  }

  /// When [game] starts, in milliseconds. Null if that can't be worked out.
  static int? startOfGame(Game game, DateTime now) =>
      game.startsAt ?? _fromText(game, now);

  /// True once the game has been played. Counts its length as the server does.
  static bool isOver(Game game, DateTime now) {
    final start = startOfGame(game, now);
    if (start == null) return false;
    final digits = RegExp(r'^\s*(\d+)').firstMatch(game.duration)?.group(1);
    final minutes = (int.tryParse(digits ?? '') ?? 90).clamp(30, 240);
    return start + minutes * 60000 <= now.millisecondsSinceEpoch;
  }

  /// The day [game] is on, as seen from [now]. The text the host picked goes
  /// out of date: a game made for 'Tomorrow' is 'Today' a day later.
  static String dayLabel(Game game, [DateTime? now]) {
    if (game.startsAt == null) return game.when;
    final (on, ahead) = _dayOf(game.startsAt!, now ?? DateTime.now());
    return switch (ahead) {
      -1 => 'Yesterday',
      0 => 'Today',
      1 => 'Tomorrow',
      > 1 && <= 7 => DateFormat('EEEE', 'en_US').format(on),
      _ => DateFormat('EEE d MMM', 'en_US').format(on),
    };
  }

  /// Whether [game] is on [day]: 'today', 'tomorrow' or a weekday. Tomorrow's
  /// game is also found under the weekday that tomorrow is.
  static bool isOnDay(Game game, String day, DateTime now) {
    if (dayLabel(game, now).toLowerCase() == day) return true;
    if (game.startsAt == null) return false;
    final (on, ahead) = _dayOf(game.startsAt!, now);
    return ahead >= 0 && _weekdays[on.weekday - 1] == day;
  }

  /// The date of [startsAt], and how many days after [now] it is.
  static (DateTime, int) _dayOf(int startsAt, DateTime now) {
    DateTime date(DateTime t) {
      final p = t.toUtc().add(_pakistan);
      return DateTime.utc(p.year, p.month, p.day);
    }

    final on = date(DateTime.fromMillisecondsSinceEpoch(startsAt));
    return (on, on.difference(date(now)).inDays);
  }

  /// Orders games by start, earliest first. Unknown starts go last.
  static int compareStarts(Game a, Game b, DateTime now) {
    final x = startOfGame(a, now), y = startOfGame(b, now);
    if (x == y) return a.id.compareTo(b.id);
    if (x == null) return 1;
    if (y == null) return -1;
    return x.compareTo(y);
  }

  /// For games made by older app versions, which only have the text.
  static int? _fromText(Game game, DateTime now) {
    final m = _timeRe.firstMatch(game.time);
    if (m == null) return null;
    final hour = int.parse(m.group(1)!) % 12 +
        (m.group(3)!.toUpperCase() == 'PM' ? 12 : 0);
    return startOf(game.when, hour, int.parse(m.group(2)!), now);
  }
}
