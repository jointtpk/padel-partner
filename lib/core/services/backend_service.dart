import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

/// Why the server refused or couldn't do something.
class BackendException implements Exception {
  const BackendException(this.message, {this.reason, this.limit});

  /// Safe to show to the user.
  final String message;

  /// For example 'free_limit', 'other_account' or 'locked'.
  final String? reason;

  /// With reason 'free_limit': 'host', 'join' or 'chat'.
  final String? limit;

  @override
  String toString() => 'BackendException($reason): $message';
}

/// Calls the server in `functions/`. Everything a modified app must not be
/// able to skip happens there: sign-in, purchase checks and free limits.
class BackendService {
  /// Tests replace this one with a fake.
  static BackendService instance = BackendService();

  /// Must match the region in functions/src/index.js.
  static const region = 'us-central1';

  Future<Map<String, dynamic>> call(String name,
      [Map<String, dynamic> data = const {},
      Duration timeout = const Duration(seconds: 30)]) async {
    try {
      final result = await FirebaseFunctions.instanceFor(region: region)
          .httpsCallable(name, options: HttpsCallableOptions(timeout: timeout))
          .call<Object?>(data);
      return deepMap(result.data);
    } on FirebaseFunctionsException catch (e) {
      debugPrint('BackendService.$name: ${e.code} ${e.message}');
      final details = e.details is Map ? e.details as Map : const {};
      // Only the server's own refusals carry a message meant for people.
      const ours = {
        'invalid-argument', 'permission-denied', 'resource-exhausted',
        'failed-precondition', 'already-exists', 'not-found', 'unauthenticated',
      };
      throw BackendException(
        ours.contains(e.code) && (e.message ?? '').contains(' ')
            ? e.message!
            : _unreachable,
        reason: details['reason'] as String?,
        limit: details['limit'] as String?,
      );
    } catch (e) {
      debugPrint('BackendService.$name error: $e');
      throw const BackendException(_unreachable);
    }
  }

  static const _unreachable =
      "Couldn't reach the server. Check your connection and try again.";

  /// The plugin returns nested `Map<Object?, Object?>`.
  @visibleForTesting
  static Map<String, dynamic> deepMap(Object? value) => value is Map
      ? value.map((k, v) => MapEntry('$k', _deep(v)))
      : <String, dynamic>{};

  static Object? _deep(Object? v) => switch (v) {
        Map() => deepMap(v),
        List() => [for (final x in v) _deep(x)],
        _ => v,
      };
}
