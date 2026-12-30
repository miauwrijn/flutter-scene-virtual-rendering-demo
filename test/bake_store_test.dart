import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:virtual_rendering_demo/rendering/bake_store_io.dart';

void main() {
  late Directory folder;
  late BakeStore store;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('bake_store_test');
    store = BakeStore(folder: () async => folder);
  });
  tearDown(() => folder.deleteSync(recursive: true));

  final sources = [
    Float32List.fromList([1, 2, 3]),
  ];
  final changed = [
    Float32List.fromList([1, 2, 4]),
  ];
  final bytes = Uint8List.fromList([7, 8, 9]);

  test('gives back what was written for the same sources', () async {
    await store.write('palm', sources, bytes);
    expect(await store.read('palm', sources), bytes);
  });

  test('knows nothing of changed sources', () async {
    await store.write('palm', sources, bytes);
    expect(await store.read('palm', changed), isNull);
  });

  test('a new bake replaces the old one and leaves others', () async {
    await store.write('palm', sources, bytes);
    await store.write('palm_wood', sources, bytes);
    await store.write('palm', changed, bytes);
    expect(await store.read('palm', sources), isNull);
    expect(await store.read('palm', changed), bytes);
    expect(await store.read('palm_wood', sources), bytes);
  });
}
