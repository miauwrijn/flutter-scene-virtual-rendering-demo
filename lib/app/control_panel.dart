import 'package:material_ui/material_ui.dart';

import 'demo_settings.dart';
import 'frame_meter.dart';
import 'viewpoints.dart';

/// White text on a dark panel: how fast it runs, where to look from, and what
/// to turn on and off.
class ControlPanel extends StatelessWidget {
  const ControlPanel({
    super.key,
    required this.settings,
    required this.meter,
    required this.onViewpoint,
    required this.onChanged,
    this.status,
  });

  final DemoSettings settings;
  final FrameMeter meter;

  /// What is still being made, or null when everything is there.
  final String? status;
  final ValueChanged<Viewpoint> onViewpoint;

  /// Called after [settings] changed.
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xD9101418),
    borderRadius: BorderRadius.circular(10),
    child: SizedBox(
      width: 264,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: DefaultTextStyle(
          style: const TextStyle(color: Colors.white, fontSize: 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ListenableBuilder(
                listenable: meter,
                builder: (context, _) => _Measurements(meter),
              ),
              if (status case final status?) ...[
                const SizedBox(height: 10),
                const LinearProgressIndicator(minHeight: 2),
                const SizedBox(height: 6),
                Text(status),
              ],
              const _Heading('Views'),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final viewpoint in Viewpoint.all)
                    _PanelButton(
                      viewpoint.name,
                      onPressed: () => onViewpoint(viewpoint),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                spacing: 6,
                children: [
                  for (final (label, on) in const [
                    ('All on', true),
                    ('All off', false),
                  ])
                    _PanelButton(
                      label,
                      onPressed: () {
                        settings.setAll(on);
                        onChanged();
                      },
                    ),
                ],
              ),
              const _Heading('Rendering'),
              _toggle(
                'Virtual geometry',
                settings.virtualGeometry,
                (on) => settings.virtualGeometry = on,
              ),
              _toggle(
                'Virtual shadow maps',
                settings.virtualShadows,
                (on) => settings.virtualShadows = on,
              ),
              _toggle(
                'Surface cache lighting',
                settings.surfaceCache,
                (on) => settings.surfaceCache = on,
              ),
              _toggle(
                'Contact shadows',
                settings.contactShadows,
                (on) => settings.contactShadows = on,
              ),
              _toggle(
                'Anti-aliasing',
                settings.antiAliasing,
                (on) => settings.antiAliasing = on,
              ),
              _toggle('Bloom', settings.bloom, (on) => settings.bloom = on),
              _toggle(
                'Automatic exposure',
                settings.autoExposure,
                (on) => settings.autoExposure = on,
              ),
              _toggle(
                'Color grading',
                settings.colorGrading,
                (on) => settings.colorGrading = on,
              ),
              const _Heading('Sky and movement'),
              _toggle(
                'Clouds and haze',
                settings.atmosphere,
                (on) => settings.atmosphere = on,
              ),
              _toggle('Clouds', settings.clouds, (on) => settings.clouds = on),
              _toggle('Wind', settings.wind, (on) => settings.wind = on),
              _toggle(
                'Moving sea and clouds',
                settings.motion,
                (on) => settings.motion = on,
              ),
              const _Heading('In the scene'),
              for (final part in ScenePart.values)
                _toggle(
                  part.label,
                  !settings.hidden.contains(part),
                  (on) => on
                      ? settings.hidden.remove(part)
                      : settings.hidden.add(part),
                ),
              _toggle(
                'Rippled sand',
                settings.sandRipples,
                (on) => settings.sandRipples = on,
              ),
              _Heading('Time of day  ${_clock(settings.timeOfDay)}'),
              SliderTheme(
                data: const SliderThemeData(
                  trackHeight: 2,
                  padding: EdgeInsets.symmetric(vertical: 8),
                  activeTrackColor: Colors.white,
                  thumbColor: Colors.white,
                ),
                child: Slider(
                  min: 6,
                  max: 18.5,
                  value: settings.timeOfDay,
                  onChanged: (hour) {
                    settings.timeOfDay = hour;
                    onChanged();
                  },
                ),
              ),
              const _Heading('Debug view'),
              DropdownButton<DemoDebugView>(
                value: settings.debugView,
                isDense: true,
                isExpanded: true,
                dropdownColor: const Color(0xFF1A2026),
                style: const TextStyle(color: Colors.white, fontSize: 13),
                items: [
                  for (final view in DemoDebugView.values)
                    DropdownMenuItem(value: view, child: Text(view.label)),
                ],
                onChanged: (view) {
                  settings.debugView = view!;
                  onChanged();
                },
              ),
              const SizedBox(height: 12),
              const Text(
                'Drag to look. W A S D to fly, Q and E for down and up, '
                'shift to go faster.',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  static String _clock(double hours) {
    final minutes = (hours * 60).round();
    return '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}';
  }

  Widget _toggle(String label, bool value, ValueChanged<bool> set) => InkWell(
    onTap: () {
      set(!value);
      onChanged();
    },
    child: Row(
      children: [
        Expanded(child: Text(label)),
        SizedBox(
          height: 28,
          child: FittedBox(
            child: Switch(
              value: value,
              onChanged: (on) {
                set(on);
                onChanged();
              },
            ),
          ),
        ),
      ],
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 6),
    child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
  );
}

class _PanelButton extends StatelessWidget {
  const _PanelButton(this.label, {required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    style: OutlinedButton.styleFrom(
      foregroundColor: Colors.white,
      side: const BorderSide(color: Colors.white38),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      minimumSize: const Size(0, 30),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: const TextStyle(fontSize: 12),
    ),
    // The keyboard stays with the camera.
    onPressed: onPressed,
    child: Text(label),
  );
}

class _Measurements extends StatelessWidget {
  const _Measurements(this.meter);

  final FrameMeter meter;

  @override
  Widget build(BuildContext context) {
    final geometry = meter.geometry;
    final shadows = meter.shadows;
    final size =
        MediaQuery.sizeOf(context) * MediaQuery.devicePixelRatioOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${meter.framesPerSecond.toStringAsFixed(0)} fps   '
          '${meter.frameTime.toStringAsFixed(1)} ms',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        Text('${size.width.round()} by ${size.height.round()} pixels'),
        if (geometry.triangles > 0)
          Text(
            '${_short(geometry.triangles)} of '
            '${_short(geometry.sourceTriangles)} triangles',
          ),
        if (shadows != null) Text('${shadows.drawnPages} shadow pages drawn'),
      ],
    );
  }

  static String _short(int count) => switch (count) {
    >= 1000000000 => '${(count / 1e9).toStringAsFixed(1)} billion',
    >= 1000000 => '${(count / 1e6).toStringAsFixed(1)} million',
    _ => '${(count / 1e3).toStringAsFixed(0)} thousand',
  };
}
