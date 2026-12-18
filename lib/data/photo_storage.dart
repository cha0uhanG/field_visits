import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Keeps visit photos inside the app's documents folder.
///
/// image_picker returns files in a temp/cache folder the OS may clear, so we
/// copy each photo somewhere durable before the visit is saved.
class PhotoStorage {
  PhotoStorage(this._dir);

  final Directory _dir;

  static Future<PhotoStorage> create() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'visit_photos'));
    await dir.create(recursive: true);
    return PhotoStorage(dir);
  }

  /// Copies [sourcePath] in and returns the stored file name.
  Future<String> keep(String sourcePath, String visitId) async {
    final ext = p.extension(sourcePath);
    final name = '$visitId${ext.isEmpty ? '.jpg' : ext}';
    await File(sourcePath).copy(p.join(_dir.path, name));
    return name;
  }

  File resolve(String fileName) => File(p.join(_dir.path, fileName));
}
