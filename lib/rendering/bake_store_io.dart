import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Baked geometry in the app's cache folder, a file for each name with the hash
/// of its sources in it.
class BakeStore {
  BakeStore({Future<Directory> Function()? folder})
    : _folder = folder ?? getApplicationCacheDirectory;

  static const bool isSupported = true;

  final Future<Directory> Function() _folder;

  Future<Uint8List?> read(String name, List<TypedData> sources) async {
    final file = await _file(name, sources);
    return await file.exists() ? file.readAsBytes() : null;
  }

  /// Writes the file and removes those of other sources.
  Future<void> write(
    String name,
    List<TypedData> sources,
    Uint8List bytes,
  ) async {
    final file = await _file(name, sources);
    await file.parent.create(recursive: true);
    await for (final other in file.parent.list()) {
      if (other.uri.pathSegments.last.startsWith('$name@')) {
        await other.delete();
      }
    }
    // Under its own name once complete, in case the app is closed meanwhile.
    final part = File('${file.path}.part');
    await part.writeAsBytes(bytes, flush: true);
    await part.rename(file.path);
  }

  Future<File> _file(String name, List<TypedData> sources) async {
    final folder = await _folder();
    final hash = _hash(sources).toRadixString(16).padLeft(16, '0');
    return File('${folder.path}/geometry/$name@$hash');
  }

  /// FNV-1a.
  static int _hash(List<TypedData> sources) {
    var hash = 0x4bf29ce484222325;
    for (final source in sources) {
      for (final byte in Uint8List.sublistView(source)) {
        hash = (hash ^ byte) * 0x100000001b3;
      }
      hash = (hash ^ source.lengthInBytes) * 0x100000001b3;
    }
    return hash & 0x7fffffffffffffff;
  }
}
