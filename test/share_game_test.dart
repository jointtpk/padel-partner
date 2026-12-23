import 'package:flutter_test/flutter_test.dart';
import 'package:padel_partner/core/models/game.dart';
import 'package:padel_partner/core/services/deep_link_service.dart';
import 'package:padel_partner/core/widgets/share_game_sheet.dart';

Game game({int spots = 3}) => Game(
      id: 'g_1', club: 'KMC', area: 'PECHS', when: 'Tomorrow', time: '11:00 PM',
      duration: '60 min', level: 'Rookie', levelKey: 'rookie', price: 1875,
      spots: spots, total: 4, hostId: 'me', playerIds: const ['me'],
      vibe: 'Social', court: 'Maidan · Outdoor', weather: '—',
    );

void main() {
  test('message carries the details and the link', () {
    final text = shareGameMessage(game(), 'https://x.test/g/1', isHost: true);
    expect(text, contains("I'm hosting"));
    expect(text, contains('KMC, PECHS'));
    expect(text, contains('Tomorrow, 11:00 PM'));
    expect(text, contains('Rs 1,875 per head'));
    expect(text, contains('3 spots open'));
    expect(text.runes.every((r) => r < 128), isTrue, reason: 'no emoji');
    expect(text, endsWith('Tap to join: https://x.test/g/1'));
  });

  test('a full game, shared by someone else, does not invite people to join', () {
    final text = shareGameMessage(game(spots: 0), 'u', isHost: false);
    expect(text, isNot(contains('hosting')));
    expect(text, isNot(contains('Tap to join')));
    expect(text, contains('Line-up is full'));
    expect(shareGameMessage(game(spots: 1), 'u', isHost: true), contains('1 spot open'));
  });

  test("sharing someone else's game links to it without publishing", () async {
    expect(
      await DeepLinkService.buildShareUrl(game(), isHost: false),
      'https://padelpartner-74b7d.web.app/g/g_1',
    );
  });

  test("the host's offline link still carries the game", () async {
    // No Firebase in tests, so neither lookup nor publishing can work.
    expect(
      await DeepLinkService.buildShareUrl(game(), isHost: true),
      startsWith('padelpartner://join?d='),
    );
  });
}
