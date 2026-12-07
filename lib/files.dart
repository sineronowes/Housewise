import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// App documents folder, set once at start-up.
String docsPath = '';

Future<void> initFiles() async {
  docsPath = (await getApplicationDocumentsDirectory()).path;
}

/// Photos are stored as "folder/name.jpg", relative to the app folder,
/// so a restored backup works on any phone.
File photoFile(String rel) => File(p.join(docsPath, rel));

/// Takes a photo or picks one from the gallery, shrinks it and keeps a private copy.
/// Returns the relative path, or null if the user cancelled.
Future<String?> pickAndStoreImage(ImageSource source, String folder) async {
  final x = await ImagePicker().pickImage(
    source: source,
    maxWidth: 1600,
    imageQuality: 75,
  );
  if (x == null) return null;
  final dir = Directory(p.join(docsPath, folder));
  if (!await dir.exists()) await dir.create(recursive: true);
  final name = '${DateTime.now().microsecondsSinceEpoch}.jpg';
  await File(x.path).copy(p.join(dir.path, name));
  return '$folder/$name';
}

Future<void> deletePhoto(String? rel) async {
  if (rel == null || rel.isEmpty) return;
  try {
    final f = photoFile(rel);
    if (await f.exists()) await f.delete();
  } catch (_) {}
}
