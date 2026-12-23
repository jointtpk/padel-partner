import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:padel_partner/core/services/deep_link_service.dart';

void main() {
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
