import 'dart:typed_data';

/// Where there are no files, nothing is kept.
class BakeStore {
  static const bool isSupported = false;

  Future<Uint8List?> read(String name, List<TypedData> sources) async => null;

  Future<void> write(
    String name,
    List<TypedData> sources,
    Uint8List bytes,
  ) async {}
}
