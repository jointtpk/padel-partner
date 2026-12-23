import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:padel_partner/firebase_options.dart';

void main() {
  // iPhone sets Firebase up natively first. If the two copies of the settings
  // drift apart, setup in Dart fails and the app runs without a server.
  test('the iPhone launch code uses the same Firebase settings', () {
    final swift = File('ios/Runner/AppDelegate.swift').readAsStringSync();
    const ios = DefaultFirebaseOptions.ios;
    for (final value in [ios.apiKey, ios.appId, ios.messagingSenderId, ios.projectId, ios.storageBucket, ios.iosBundleId]) {
      expect(swift, contains('"$value"'));
    }
  });
}
