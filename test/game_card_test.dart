import 'package:flutter_test/flutter_test.dart';
import 'package:padel_partner/core/mock_data.dart';
import 'package:padel_partner/core/models/game.dart';
import 'package:padel_partner/core/widgets/game_card.dart';

void main() {
  test("a game card shows the host, not the person looking at it", () {
    final host = kMe.copyWith(name: 'Sana Host', initials: 'SH');
    final game = Game(
      id: 'g_1', club: 'KMC', area: 'PECHS', when: 'Tomorrow', time: '11:00 PM',
      duration: '60 min', level: 'Rookie', levelKey: 'rookie', price: 1875,
      spots: 3, total: 4, hostId: 'me', playerIds: const ['me'],
      vibe: 'Social', court: 'Maidan', weather: '—', hostSnapshot: host,
    );
    expect(lineUpPlayer(game, 'me')?.initials, 'SH');
  });
}
