import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Takes a photo with the camera or picks one from the gallery. Null if cancelled.
Future<String?> pickMeterImage(ImageSource source) async {
  final picker = ImagePicker();
  final file = await picker.pickImage(
    source: source,
    imageQuality: 90,
    maxWidth: 2400,
  );
  return file?.path;
}

/// Reads all text in the photo, fully on the phone (no internet needed).
Future<String> recognizeText(String imagePath) async {
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final result = await recognizer.processImage(InputImage.fromFilePath(imagePath));
    return result.text;
  } finally {
    await recognizer.close();
  }
}

/// Copies the photo into the app's own storage so it is not lost with the cache.
Future<String?> savePhoto(String sourcePath) async {
  try {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'meter_photos'));
    if (!await dir.exists()) await dir.create(recursive: true);
    final dest = p.join(dir.path, 'm_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await File(sourcePath).copy(dest);
    return dest;
  } catch (_) {
    return null;
  }
}
