enum OtpResult { accepted, wrong, expired, locked }

/// One emailed verification code: expires after [lifetime], works once, and
/// is discarded after [maxAttempts] wrong guesses.
///
/// This limits guessing through the app's own screens. It is not proof of
/// identity to the backend: the code is created and checked on the device, so
/// a modified app can skip it. Closing that needs server-side verification.
class OtpChallenge {
  OtpChallenge(this._code, {DateTime Function() clock = DateTime.now})
      : _clock = clock,
        _issuedAt = clock();

  static const maxAttempts = 5;
  static const lifetime = Duration(minutes: 10);

  final String _code;
  final DateTime Function() _clock;
  final DateTime _issuedAt;
  int _failures = 0;
  bool _used = false;

  OtpResult verify(String entered) {
    if (_failures >= maxAttempts) return OtpResult.locked;
    if (_used || _clock().difference(_issuedAt) > lifetime) {
      return OtpResult.expired;
    }
    if (entered != _code) {
      _failures++;
      return _failures >= maxAttempts ? OtpResult.locked : OtpResult.wrong;
    }
    _used = true;
    return OtpResult.accepted;
  }
}

extension OtpResultMessage on OtpResult {
  /// What to tell the user, or an empty string when the code was accepted.
  String get message => switch (this) {
        OtpResult.accepted => '',
        OtpResult.wrong => 'Wrong code. Double-check and try again.',
        OtpResult.expired => 'Code expired. Tap Resend.',
        OtpResult.locked => 'Too many wrong codes. Tap Resend for a new one.',
      };
}
