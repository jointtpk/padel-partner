import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';
import 'backend_service.dart';

const _useEmulators =
    !kReleaseMode && bool.fromEnvironment('FIREBASE_EMULATORS');

/// The live project, or a made-up one when using the emulators.
FirebaseOptions firebaseOptions() {
  final live = DefaultFirebaseOptions.currentPlatform;
  return _useEmulators ? live.copyWith(projectId: 'demo-padel-partner') : live;
}

/// Points a debug build at a local copy of Firebase instead of the live one:
/// `flutter run --dart-define=FIREBASE_EMULATORS=true`. See functions/README.md.
Future<void> useLocalEmulatorsIfAsked() async {
  if (!_useEmulators) return;
  final host = defaultTargetPlatform == TargetPlatform.android
      ? '10.0.2.2'
      : '127.0.0.1';
  await FirebaseAuth.instance.useAuthEmulator(host, 9099);
  FirebaseFirestore.instance.useFirestoreEmulator(host, 8085);
  FirebaseFunctions.instanceFor(region: BackendService.region)
      .useFunctionsEmulator(host, 5001);
}
