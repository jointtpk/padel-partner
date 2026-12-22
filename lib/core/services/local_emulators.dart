import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'backend_service.dart';

/// Points a debug build at a local copy of Firebase instead of the live one:
/// `flutter run --dart-define=FIREBASE_EMULATORS=true`. See functions/README.md.
Future<void> useLocalEmulatorsIfAsked() async {
  if (kReleaseMode || !const bool.fromEnvironment('FIREBASE_EMULATORS')) return;
  final host = defaultTargetPlatform == TargetPlatform.android
      ? '10.0.2.2'
      : '127.0.0.1';
  await FirebaseAuth.instance.useAuthEmulator(host, 9099);
  FirebaseFirestore.instance.useFirestoreEmulator(host, 8085);
  FirebaseFunctions.instanceFor(region: BackendService.region)
      .useFunctionsEmulator(host, 5001);
}
