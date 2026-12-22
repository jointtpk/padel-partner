import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:padel_partner/core/services/deep_link_service.dart';
import 'package:padel_partner/core/services/identity_service.dart';
import 'package:padel_partner/core/services/otp_challenge.dart';

void main() {
  group('email code', () {
    test('works once', () {
      final c = OtpChallenge('1234');
      expect(c.verify('1234'), OtpResult.accepted);
      expect(c.verify('1234'), OtpResult.expired);
    });

    test('locks after five wrong guesses, even for the right code', () {
      final c = OtpChallenge('1234');
      for (var i = 0; i < OtpChallenge.maxAttempts - 1; i++) {
        expect(c.verify('0000'), OtpResult.wrong);
      }
      expect(c.verify('0000'), OtpResult.locked);
      expect(c.verify('1234'), OtpResult.locked);
    });

    test('expires', () {
      var now = DateTime(2026);
      final c = OtpChallenge('1234', clock: () => now);
      now = now.add(OtpChallenge.lifetime + const Duration(seconds: 1));
      expect(c.verify('1234'), OtpResult.expired);
    });
  });

  test('sync uids are long, unique and safe to use in a DM id', () {
    final uids = {for (var i = 0; i < 1000; i++) IdentityService.generateUid()};
    expect(uids, hasLength(1000));
    expect(uids, everyElement(matches(r'^u_[0-9a-z]{24}$')));
  });

  group('deep links', () {
    String encode(Object? json) =>
        base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');

    test('accept the ids the app creates and refuse path tricks', () {
      expect(DeepLinkService.isValidGameId('g_1766430000000'), isTrue);
      for (final id in ['', 'a/requests/b', '../users/x', 'a b', 'x' * 129]) {
        expect(DeepLinkService.isValidGameId(id), isFalse, reason: id);
      }
    });

    test('decode a normal embedded game', () {
      expect(DeepLinkService.decodeEmbedded(encode({'id': 'g_1'}))?.id, 'g_1');
    });

    test('refuse unsafe, malformed and oversized embedded games', () {
      for (final bad in [
        encode({'id': 'a/requests/b'}),
        encode({'club': 'no id'}),
        encode([1, 2]),
        '%%%',
        encode({'id': 'g_1', 'club': 'x' * 40000}),
      ]) {
        expect(DeepLinkService.decodeEmbedded(bad), isNull);
      }
    });
  });
}
