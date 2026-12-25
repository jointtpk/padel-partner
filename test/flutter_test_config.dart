import 'dart:async';

import 'package:padel_partner/core/scene/moving.dart';

/// Tests wait for the screen to come to rest, which it never does while a ball
/// keeps bouncing. `scene_test.dart` turns the movement back on.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  scenesMove = false;
  await testMain();
}
