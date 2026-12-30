import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_scene/scene.dart' hide Material;
import 'package:vector_math/vector_math.dart' show radians;

import 'control_panel.dart';
import 'demo_settings.dart';
import 'frame_meter.dart';
import 'island_scene.dart';
import 'viewpoints.dart';

/// The islands with a flying camera and a panel over them.
class DemoScreen extends StatefulWidget {
  const DemoScreen({super.key});

  @override
  State<DemoScreen> createState() => _DemoScreenState();
}

class _DemoScreenState extends State<DemoScreen> {
  final Scene _scene = Scene();
  final DemoSettings _settings = DemoSettings();
  late final FrameMeter _meter = FrameMeter(_scene);

  final Node _cameraNode = Node(name: 'Camera');
  final CameraComponent _camera = CameraComponent(activateOnMount: true);
  late FlyCameraController _controller;

  IslandScene? _island;
  String? _status = 'Starting';
  Object? _error;

  @override
  void initState() {
    super.initState();
    _cameraNode.addComponent(_camera);
    _look(Viewpoint.all.first);
    _scene.add(_cameraNode);
    unawaited(_load());
  }

  @override
  void dispose() {
    _meter.dispose();
    _island?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final island = await IslandScene.load(_scene, _setStatus);
      if (!mounted) return island.dispose();
      island.apply(_settings);
      setState(() => _island = island);
      await island.populate(_setStatus);
    } on Object catch (error, stack) {
      debugPrint('$error\n$stack');
      if (mounted) setState(() => _error = error);
    }
  }

  void _setStatus(String? status) {
    if (mounted) setState(() => _status = status);
  }

  void _look(Viewpoint viewpoint) {
    final old = _cameraNode.getComponent<FlyCameraController>();
    if (old != null) _cameraNode.removeComponent(old);
    _controller = FlyCameraController(
      position: viewpoint.eye,
      yaw: viewpoint.yaw,
      pitch: viewpoint.pitch,
      speed: 12,
      boostMultiplier: 8,
      lookSensitivity: 0.003,
      movementSmoothing: 0.15,
      smoothing: 0.05,
    );
    _cameraNode.addComponent(_controller);
    _camera.projection = PerspectiveProjection(
      fovRadiansY: radians(viewpoint.fieldOfView),
      near: 0.1,
      far: 60000,
    );
  }

  void _onTick(Duration elapsed, double deltaSeconds) {
    _meter.tick();
    final island = _island;
    if (island == null) return;
    island.update(elapsed, deltaSeconds, _controller.position);
  }

  @override
  Widget build(BuildContext context) {
    if (_error case final error?) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Center(child: Text('The islands could not be drawn.\n$error')),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_island != null)
          CameraControls(
            controller: _controller,
            child: SceneView(_scene, onTick: _onTick),
          ),
        Positioned(
          left: 16,
          top: 16,
          bottom: 16,
          child: Align(
            alignment: Alignment.topLeft,
            // The keys keep flying the camera after a click on the panel.
            child: ExcludeFocus(
              child: ControlPanel(
                settings: _settings,
                meter: _meter,
                status: _status,
                onViewpoint: (viewpoint) => setState(() => _look(viewpoint)),
                onChanged: () => setState(() => _island?.apply(_settings)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
