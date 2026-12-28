import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../app/controllers/app_controller.dart';
import '../../core/mock_data.dart';
import '../../core/models/player.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/backend_service.dart';
import '../../core/services/deep_link_service.dart';
import '../../core/services/photo_service.dart';
import '../../core/services/user_storage.dart';
import '../../core/messages.dart';

class SignUpController extends GetxController {
  // ── Step ──────────────────────────────────────────────────────────────────
  final step = 1.obs;

  // ── Step 1 form ───────────────────────────────────────────────────────────
  final nameController    = TextEditingController();
  final emailController   = TextEditingController();
  final dob               = Rx<DateTime?>(null);

  // ── Step 2 OTP ────────────────────────────────────────────────────────────
  final otpController     = TextEditingController();
  final otpText           = ''.obs;

  // ── Step 3 profile ────────────────────────────────────────────────────────
  final usernameController = TextEditingController();
  final bioController      = TextEditingController();
  final bioText            = ''.obs;
  final photo              = Rx<Uint8List?>(null);

  // ── Step 4 tags ───────────────────────────────────────────────────────────
  final tags = <String, String>{}.obs;

  // ── Loading ───────────────────────────────────────────────────────────────
  final isLoading = false.obs;
  final errorMsg  = ''.obs;

  // ── Validation ────────────────────────────────────────────────────────────
  static final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  bool get step1Valid =>
      nameController.text.trim().length > 1 &&
      dob.value != null &&
      _emailRe.hasMatch(emailController.text.trim());

  bool get step2Valid => otpController.text.length == 6;
  bool get step3Valid => usernameController.text.trim().length >= 3;
  bool get step4Valid => tags.length >= 3;

  bool get currentStepValid => switch (step.value) {
        1 => step1Valid,
        2 => step2Valid,
        3 => step3Valid,
        4 => step4Valid,
        _ => false,
      };

  String get _whatIsMissing => switch (step.value) {
        1 => 'Please add ${_listed([
            if (nameController.text.trim().length < 2) 'your full name',
            if (dob.value == null) 'your date of birth',
            if (!_emailRe.hasMatch(emailController.text.trim())) 'a valid email',
          ])}.',
        2 => 'Enter the 6-digit code from the email.',
        3 => 'Choose a username with at least 3 characters.',
        _ => 'Answer at least 3 questions.',
      };

  /// 'a', 'a and b', or 'a, b and c'.
  static String _listed(List<String> items) => items.length < 2
      ? items.join()
      : '${items.take(items.length - 1).join(', ')} and ${items.last}';

  /// Call when the player changes something on the current step.
  void edited() {
    errorMsg.value = '';
    step.refresh();
  }

  String get maskedEmail {
    final e = emailController.text.trim();
    final at = e.indexOf('@');
    if (at <= 1) return e;
    final user = e.substring(0, at);
    final domain = e.substring(at);
    final shown = user.length <= 2 ? user : '${user[0]}${'•' * (user.length - 2)}${user[user.length - 1]}';
    return '$shown$domain';
  }

  // ── Proceed ───────────────────────────────────────────────────────────────
  Future<void> proceed() async {
    if (isLoading.value) return;
    errorMsg.value = currentStepValid ? '' : _whatIsMissing;
    if (!currentStepValid) return;

    if (step.value == 1) {
      await _sendCode();
    } else if (step.value == 2) {
      await _verifyCode();
    } else if (step.value < 4) {
      step.value++;
    } else {
      await _finishSignUp();
    }
  }

  Future<void> _finishSignUp() async {
    isLoading.value = true;
    final ok = await AppController.to.startSession(_newProfile());
    isLoading.value = false;
    if (!ok) {
      showNote(
        message: "Couldn't save your profile. Check your connection and try again.",
      );
      return;
    }
    if (photo.value case final jpeg?
        when !await PhotoService.instance.saveMine(jpeg)) {
      showNote(
        message: "Your photo wasn't saved. Add it again from your profile.",
      );
    }
  }

  Future<void> _sendCode() async {
    isLoading.value = true;
    try {
      await AuthService.instance.requestCode(emailController.text.trim());
      otpController.clear();
      step.value = 2;
    } on BackendException catch (e) {
      errorMsg.value = e.message;
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> _verifyCode() async {
    isLoading.value = true;
    try {
      final email = emailController.text.trim();
      final profile = await AuthService.instance
          .verifyCode(email, otpController.text.trim());
      // Same email = same person, so an account that already has a profile
      // skips the rest of sign-up.
      final existing = await UserStorage.merge(email, profile);
      if (existing == null) {
        step.value = 3;
        return;
      }
      if (!await AppController.to.startSession(existing)) {
        errorMsg.value = "Couldn't open your account. Check your connection "
            'and tap Resend.';
        return;
      }
      showMessage(
        'Welcome back',
        'Signed in as ${existing.name}',
        snackPosition: SnackPosition.BOTTOM,
        margin: const EdgeInsets.all(16),
        borderRadius: 12,
        duration: const Duration(seconds: 2),
      );
    } on BackendException catch (e) {
      errorMsg.value = e.message;
    } finally {
      isLoading.value = false;
    }
  }

  /// Returns whether a new code was sent.
  Future<bool> resendCode() async {
    if (isLoading.value) return false;
    errorMsg.value = '';
    await _sendCode();
    final sent = errorMsg.value.isEmpty;
    if (sent) {
      showMessage('Sent', 'A new code is on its way',
          snackPosition: SnackPosition.BOTTOM,
          margin: const EdgeInsets.all(16), borderRadius: 12,
          duration: const Duration(seconds: 2));
    }
    return sent;
  }

  Player _newProfile() {
    final name = nameController.text.trim();
    final bio = bioController.text.trim();
    return kMe.copyWith(
      name: name,
      handle: '@${usernameController.text.trim()}',
      email: emailController.text.trim(),
      bio: bio.isEmpty ? null : bio,
      age: DateTime.now().year - dob.value!.year,
      tags: Map<String, String>.from(tags),
      initials: AppController.initialsOf(name),
    );
  }

  /// Step 1 is the first page, and after step 2 the email is verified.
  bool get canGoBack => step.value == 2 || step.value == 4;

  void previousStep() {
    if (!canGoBack || isLoading.value) return;
    errorMsg.value = '';
    step.value--;
  }

  void toggleTag(String key, String value) {
    errorMsg.value = '';
    if (tags[key] == value) {
      tags.remove(key);
    } else {
      tags[key] = value;
    }
  }

  /// Puts in the code from the email's link, or a copied one. The player still taps the button.
  bool fillCode(String code) {
    if (step.value > 2 || isLoading.value) return true;
    if (step.value == 1) return false;
    otpController.text = code;
    edited();
    return true;
  }

  @override
  void onInit() {
    super.onInit();
    DeepLinkService.instance.addCodePage(fillCode);
    bioText.value = bioController.text;
    otpText.value = otpController.text;
    bioController.addListener(() => bioText.value = bioController.text);
    otpController.addListener(() => otpText.value = otpController.text);
  }

  @override
  void onClose() {
    DeepLinkService.instance.removeCodePage(fillCode);
    nameController.dispose();
    emailController.dispose();
    otpController.dispose();
    usernameController.dispose();
    bioController.dispose();
    super.onClose();
  }
}
