import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import 'bake_store_stub.dart' if (dart.library.io) 'bake_store_io.dart';

/// Bakes virtual geometry once and keeps the result on disk for the next start.
///
/// A bake is found by a hash of everything it was made from, so a changed plant
/// or option is baked again and its old file removed. In the browser nothing is
/// kept.
class BakeCache {
  BakeCache({this.concurrentBakes = 2});

  /// A crown can take a gigabyte while it bakes.
  final int concurrentBakes;

  final BakeStore _store = BakeStore();
  final Queue<Completer<void>> _waiting = Queue();
  int _running = 0;

  /// The geometry [name] from disk, or from [bake] when what it is made of,
  /// [sources], is not that of the file.
  Future<VirtualGeometry> geometry(
    String name, {
    required List<TypedData> sources,
    required Future<VirtualGeometry> Function() bake,
    VirtualGeometryMask? mask,
  }) => _cached(
    name,
    sources,
    bake,
    decode: (bytes) => VirtualGeometry.fromBytes(bytes, mask: mask),
    encode: (geometry) => geometry.toBytes(),
  );

  /// As [geometry], for one that follows joints. [bounds] holds every pose.
  Future<SkinnedVirtualGeometry> skinnedGeometry(
    String name, {
    required List<TypedData> sources,
    required Future<SkinnedVirtualGeometry> Function() bake,
    required Aabb3 bounds,
  }) => _cached(
    name,
    sources,
    bake,
    decode: (bytes) => SkinnedVirtualGeometry.fromBytes(bytes, bounds: bounds),
    encode: (geometry) => geometry.toBytes(),
  );

  Future<T> _cached<T>(
    String name,
    List<TypedData> sources,
    Future<T> Function() bake, {
    required T Function(Uint8List bytes) decode,
    required Uint8List Function(T geometry) encode,
  }) async {
    final bytes = await _store.read(name, sources);
    if (bytes != null) {
      try {
        return decode(bytes);
      } on FormatException {
        // Written by another version of the engine.
      }
    }
    final baked = await _limited(bake);
    if (BakeStore.isSupported) await _store.write(name, sources, encode(baked));
    return baked;
  }

  Future<T> _limited<T>(Future<T> Function() work) async {
    if (_running >= concurrentBakes) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    } else {
      _running++;
    }
    try {
      return await work();
    } finally {
      if (_waiting.isEmpty) {
        _running--;
      } else {
        _waiting.removeFirst().complete();
      }
    }
  }
}
