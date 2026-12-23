import 'auth_service.dart';

/// The signed-in player's uid, used for everything stored in Firestore.
///
/// Independent from `kMe.id`, which stays `'me'` so existing local checks
/// keep working unchanged.
class IdentityService {
  IdentityService._();
  static final IdentityService instance = IdentityService._();

  /// Null when nobody is signed in.
  String? get cached => AuthService.instance.uid;

  Future<String?> uid() async => cached;
}
