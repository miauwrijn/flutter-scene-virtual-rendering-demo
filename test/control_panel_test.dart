import 'package:flutter_scene/scene.dart' hide Material;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtual_rendering_demo/app/control_panel.dart';
import 'package:virtual_rendering_demo/app/demo_settings.dart';
import 'package:virtual_rendering_demo/app/frame_meter.dart';
import 'package:virtual_rendering_demo/app/viewpoints.dart';

/// A meter without a scene, which needs a GPU.
class _StillMeter extends ChangeNotifier implements FrameMeter {
  @override
  double framesPerSecond = 60;
  @override
  double get frameTime => 1000 / 60;
  @override
  final VirtualGeometryStatistics geometry = VirtualGeometryStatistics();
  @override
  VirtualShadowStatistics? get shadows => null;
  @override
  void tick() {}
}

void main() {
  testWidgets('the panel changes the settings and picks views', (tester) async {
    final settings = DemoSettings();
    final meter = _StillMeter();
    addTearDown(meter.dispose);
    var changes = 0;
    Viewpoint? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: ControlPanel(
            settings: settings,
            meter: meter,
            onViewpoint: (viewpoint) => picked = viewpoint,
            onChanged: () => changes++,
          ),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Clouds'));
    await tester.tap(find.text('Clouds'));
    expect(settings.clouds, isFalse);
    expect(changes, 1);

    await tester.ensureVisible(find.text('Wreck'));
    await tester.tap(find.text('Wreck'));
    expect(picked?.name, 'Wreck');

    await tester.ensureVisible(find.text('Pines').last);
    // The view of the pines comes first.
    await tester.tap(find.text('Pines').last);
    expect(settings.hidden, {ScenePart.pines});

    await tester.ensureVisible(find.text('All off'));
    await tester.tap(find.text('All off'));
    expect(settings.hidden, ScenePart.values.toSet());
    expect(settings.atmosphere || settings.bloom, isFalse);
    expect(settings.virtualGeometry, isTrue);
    await tester.tap(find.text('All on'));
    expect(settings.hidden, isEmpty);
    expect(settings.atmosphere && settings.surfaceCache, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
