import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../app/controllers/app_controller.dart';
import '../../core/mock_data.dart';
import '../../core/models/player.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/backend_service.dart';
import '../../core/services/user_storage.dart';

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
  final photoPath          = Rx<String?>(null);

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
    if (!currentStepValid) return;
    if (isLoading.value) return;
    errorMsg.value = '';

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
      Get.rawSnackbar(
        message: "Couldn't save your profile. Check your connection and try again.",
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
      Get.snackbar(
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

  Future<void> resendCode() async {
    if (isLoading.value) return;
    if (emailController.text.trim().isEmpty) return;
    await _sendCode();
    if (errorMsg.value.isEmpty) {
      Get.snackbar('Sent', 'A new code is on its way',
          snackPosition: SnackPosition.BOTTOM,
          margin: const EdgeInsets.all(16), borderRadius: 12,
          duration: const Duration(seconds: 2));
    }
  }

  Player _newProfile() {
    final name = nameController.text.trim();
    final bio = bioController.text.trim();
    return kMe.copyWith(
      name: name,
      handle: '@${usernameController.text.trim()}',
      email: emailController.text.trim(),
      bio: bio.isEmpty ? null : bio,
      photoPath: photoPath.value,
      age: DateTime.now().year - dob.value!.year,
      tags: Map<String, String>.from(tags),
      initials: AppController.initialsOf(name),
    );
  }

  void goBack() {
    // The email is already verified, so there is nothing to go back to.
    if (step.value == 3) return;
    if (step.value > 1) {
      step.value--;
    } else {
      Get.back();
    }
  }

  void toggleTag(String key, String value) {
    if (tags[key] == value) {
      tags.remove(key);
    } else {
      tags[key] = value;
    }
  }

  @override
  void onInit() {
    super.onInit();
    bioText.value = bioController.text;
    otpText.value = otpController.text;
    bioController.addListener(() => bioText.value = bioController.text);
    otpController.addListener(() => otpText.value = otpController.text);
  }

  @override
  void onClose() {
    nameController.dispose();
    emailController.dispose();
    otpController.dispose();
    usernameController.dispose();
    bioController.dispose();
    super.onClose();
  }
}
