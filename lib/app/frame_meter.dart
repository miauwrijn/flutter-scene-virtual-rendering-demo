import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_scene/scene.dart';

/// How fast the scene draws, measured twice a second.
class FrameMeter extends ChangeNotifier {
  FrameMeter(this._scene) {
    _timer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _measure(),
    );
  }

  final Scene _scene;
  final Stopwatch _clock = Stopwatch()..start();
  late final Timer _timer;
  int _frames = 0;
  int _heldBefore = 0;

  double framesPerSecond = 0;

  VirtualGeometryStatistics get geometry => _scene.virtualGeometry.statistics;

  VirtualShadowStatistics? get shadows => _scene.virtualShadowMap?.statistics;

  /// The mean time between frames, in milliseconds.
  double get frameTime => framesPerSecond > 0 ? 1000 / framesPerSecond : 0;

  /// Counts a frame.
  void tick() => _frames++;

  void _measure() {
    // Without those that showed the picture before, as the GPU was behind.
    final held = _scene.pacedFrameCount;
    final drawn = _frames - (held - _heldBefore);
    framesPerSecond = drawn * 1e6 / _clock.elapsedMicroseconds;
    _heldBefore = held;
    _frames = 0;
    _clock.reset();
    notifyListeners();
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }
}
