import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:padel_partner/app/controllers/app_controller.dart';
import 'package:padel_partner/core/proper_case.dart';
import 'package:padel_partner/screens/edit_profile/edit_profile_screen.dart';
import 'package:padel_partner/screens/sign_up/sign_up_screen.dart';

void main() {
  test('capitalises each word and keeps the other letters', () {
    expect(toProperCase('padel up karachi'), 'Padel Up Karachi');
    expect(toProperCase('DHA phase 6'), 'DHA Phase 6');
    expect(toProperCase('al-noor (north)'), 'Al-Noor (North)');
    expect(toProperCase("zara's McDonald"), "Zara's McDonald");
    expect(toProperCase('élan  ß '), 'Élan  ß ');
    expect(toProperCase(''), '');
  });

  test('keeps the cursor and the keyboard composition in place', () {
    const typed = TextEditingValue(
      text: 'padel up',
      selection: TextSelection.collapsed(offset: 3),
      composing: TextRange(start: 0, end: 5),
    );
    final out = const ProperCaseFormatter()
        .formatEditUpdate(TextEditingValue.empty, typed);
    expect(out, typed.copyWith(text: 'Padel Up'));
  });

  Finder field(String hint) => find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == hint);
  String text(WidgetTester t, String hint) =>
      t.widget<TextField>(field(hint)).controller!.text;

  testWidgets('sign-up capitalises the name but not the email', (t) async {
    await t.pumpWidget(const GetMaterialApp(home: SignUpScreen()));
    await t.enterText(field('Zara Ahmad'), 'sara khan');
    await t.enterText(field('you@email.com'), 'sara@example.com');
    expect(text(t, 'Zara Ahmad'), 'Sara Khan');
    expect(text(t, 'you@email.com'), 'sara@example.com');
  });

  testWidgets('profile capitalises name and city but not username', (t) async {
    Get.put(AppController());
    await t.pumpWidget(const GetMaterialApp(home: EditProfileScreen()));
    await t.enterText(field('Your name'), 'sara khan');
    await t.enterText(field('e.g. DHA Phase 6'), 'lahore cantt');
    await t.enterText(field('username'), 'sara.k');
    expect(text(t, 'Your name'), 'Sara Khan');
    expect(text(t, 'e.g. DHA Phase 6'), 'Lahore Cantt');
    expect(text(t, 'username'), 'sara.k');
  });
}
