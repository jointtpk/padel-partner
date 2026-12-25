import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/routes.dart';
import '../services/photo_service.dart';
import '../theme/tokens.dart';

/// Asks players who have no photo to add one, until they do or close it.
/// Photos chosen before they were shared never left the phone, so those
/// players are asked too.
class AddPhotoCard extends StatefulWidget {
  const AddPhotoCard({super.key});

  @override
  State<AddPhotoCard> createState() => _AddPhotoCardState();
}

class _AddPhotoCardState extends State<AddPhotoCard> {
  static const _kClosedKey = 'add_photo_closed_v1';

  /// Until it's known whether they closed it before.
  bool _closed = true;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((sp) {
      if (mounted) setState(() => _closed = sp.getBool(_kClosedKey) ?? false);
    });
  }

  Future<void> _close() async {
    setState(() => _closed = true);
    await (await SharedPreferences.getInstance()).setBool(_kClosedKey, true);
  }

  @override
  Widget build(BuildContext context) => Obx(() {
        if (!PhotoService.instance.iHaveNone.value || _closed) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: AppColors.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              onTap: () => Get.toNamed(Routes.editProfile),
              contentPadding: const EdgeInsets.only(left: 14, right: 4),
              leading: const Icon(Icons.add_a_photo_outlined, color: AppColors.blue800),
              title: Text('Add your photo', style: AppFonts.display(14, color: AppColors.ink)),
              subtitle: Text('Other players will see it instead of your initials.',
                  style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.60))),
              trailing: IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close_rounded, size: 20),
                onPressed: _close,
              ),
            ),
          ),
        );
      });
}
