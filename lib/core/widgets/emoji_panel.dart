import 'dart:math';

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Emojis to add to the text in [ctrl], shown where the keyboard would be.
class EmojiPanel extends StatefulWidget {
  const EmojiPanel({
    super.key,
    required this.ctrl,
    required this.maxLength,
    required this.keyboardHeight,
  });

  final TextEditingController ctrl;
  final int maxLength;

  /// How much of the screen the keyboard covers, which is some of it while the
  /// keyboard slides away and while searching for an emoji.
  final double keyboardHeight;

  @override
  State<EmojiPanel> createState() => _EmojiPanelState();
}

class _EmojiPanelState extends State<EmojiPanel> {
  static const _height = 300.0;

  /// Room for the search box and its row of results above the keyboard.
  static const _searchHeight = 124.0;

  final _recent = EmojiPickerUtils().getRecentEmojis();

  @override
  void initState() {
    super.initState();
    // The picker adds at the cursor, and there is none before the first tap.
    if (!widget.ctrl.selection.isValid) {
      widget.ctrl.selection =
          TextSelection.collapsed(offset: widget.ctrl.text.length);
    }
  }

  /// The picker has no limit of its own, so an emoji too many comes out again.
  void _keepToLimit(Category? _, Emoji emoji) {
    final value = widget.ctrl.value;
    if (value.text.characters.length <= widget.maxLength) return;
    final end = value.selection.end;
    widget.ctrl.value =
        value.replaced(TextRange(start: end - emoji.emoji.length, end: end), '');
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final full = min(_height, screen.height * 0.45);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      color: Colors.white,
      padding: EdgeInsets.only(bottom: bottom),
      height: max(min(_searchHeight, full), full - widget.keyboardHeight) + bottom,
      // Cut off rather than squeezed while the keyboard slides away.
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: full,
          maxHeight: full,
          child: FutureBuilder(
            future: _recent,
            builder: (_, recent) => recent.connectionState != ConnectionState.done
                ? const SizedBox.shrink()
                : _picker(screen.width, hasRecent: recent.data?.isNotEmpty ?? false),
          ),
        ),
      ),
    );
  }

  Widget _picker(double width, {required bool hasRecent}) {
    final faded = AppColors.ink.withOpacity(0.60);
    return EmojiPicker(
      textEditingController: widget.ctrl,
      onEmojiSelected: _keepToLimit,
      config: Config(
        height: null,
        emojiViewConfig: EmojiViewConfig(
          columns: width ~/ 46,
          backgroundColor: Colors.white,
          recentsLimit: 40,
        ),
        categoryViewConfig: CategoryViewConfig(
          initCategory: hasRecent ? Category.RECENT : Category.SMILEYS,
          backgroundColor: Colors.white,
          indicatorColor: AppColors.blue800,
          iconColorSelected: AppColors.blue800,
          iconColor: faded,
          dividerColor: AppColors.line,
        ),
        bottomActionBarConfig: BottomActionBarConfig(
          backgroundColor: Colors.white,
          buttonColor: Colors.white,
          buttonIconColor: faded,
        ),
        searchViewConfig: SearchViewConfig(
          backgroundColor: Colors.white,
          buttonIconColor: faded,
          hintText: 'Search emojis',
          inputTextStyle: AppFonts.body(14),
          hintTextStyle: AppFonts.body(14, color: faded),
        ),
      ),
    );
  }
}
