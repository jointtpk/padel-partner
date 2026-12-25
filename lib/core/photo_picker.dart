import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import 'messages.dart';

/// Lets the player choose a picture, and returns it ready to be their profile
/// photo. Null if they changed their mind or it can't be used.
Future<Uint8List?> pickProfilePhoto() async {
  try {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
      requestFullMetadata: false,
    );
    return file == null ? null : await squareJpeg(await file.readAsBytes());
  } catch (e) {
    debugPrint('pickProfilePhoto error: $e');
    showNote(message: "Couldn't open that picture. Please try another one.");
    return null;
  }
}

/// The middle of [picture] as a small square JPEG. It is drawn again from its
/// pixels, so nothing hidden in the file, such as where it was taken, is kept.
Future<Uint8List> squareJpeg(Uint8List picture, {int size = 320}) async {
  final codec = await ui.instantiateImageCodec(picture);
  final source = (await codec.getNextFrame()).image;
  codec.dispose();
  final side = source.width < source.height ? source.width : source.height;
  final target = ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble());
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
    ..drawRect(target, ui.Paint()..color = const ui.Color(0xFFFFFFFF))
    ..drawImageRect(
      source,
      ui.Rect.fromLTWH((source.width - side) / 2, (source.height - side) / 2,
          side.toDouble(), side.toDouble()),
      target,
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
  final drawing = recorder.endRecording();
  final square = await drawing.toImage(size, size);
  final pixels = await square.toByteData();
  source.dispose();
  drawing.dispose();
  square.dispose();
  return img.encodeJpg(
    img.Image.fromBytes(
        width: size, height: size, bytes: pixels!.buffer, numChannels: 4),
    quality: 82,
  );
}
