import 'package:flutter/services.dart';

final _wordStart = RegExp(r'(?<=^|[\s\-(/&.])\p{Ll}', unicode: true);

/// Capitalises the first letter of every word: "padel up" becomes "Padel Up".
/// The other letters are left alone, so "DHA" and "McDonald" survive.
String toProperCase(String text) => text.replaceAllMapped(_wordStart, (m) {
      final lower = m[0]!;
      final upper = lower.toUpperCase();
      // A few letters grow when capitalised ("ß" to "SS"), which would move
      // the cursor.
      return upper.length == lower.length ? upper : lower;
    });

/// Applies [toProperCase] while the user types or pastes. The keyboard's own
/// capitalisation is only a hint that phones can have switched off.
class ProperCaseFormatter extends TextInputFormatter {
  const ProperCaseFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) =>
      newValue.copyWith(text: toProperCase(newValue.text));
}
