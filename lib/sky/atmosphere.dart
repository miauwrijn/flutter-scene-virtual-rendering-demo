import 'dart:math' as math;
import 'dart:typed_data';

import 'package:vector_math/vector_math.dart';

/// The Earth's atmosphere after Hillaire (2020), and the two tables that the
/// shaders read (shaders/sky/air.glsl, which has the same constants). Lengths
/// are kilometres.
abstract final class Atmosphere {
  static const double groundRadius = 6360;
  static const double topRadius = 6460;

  static final Vector3 _rayleigh = Vector3(5.802e-3, 13.558e-3, 33.1e-3);
  static final Vector3 _ozone = Vector3(0.650e-3, 1.881e-3, 0.085e-3);
  static const double _mieScattering = 3.996e-3;
  static const double _mieExtinction = 4.440e-3;

  static const int transmittanceWidth = 256;
  static const int transmittanceHeight = 64;
  static const int scatteringSize = 32;

  /// The share of the sunlight that reaches the ground when the sun stands
  /// [altitude] radians high.
  static Vector3 sunlightAt(double altitude) {
    const radius = groundRadius + 0.1;
    final horizon = -_cosine(groundRadius / radius);
    final mu = math.sin(altitude);
    // The disc sinks over its own width.
    const halfDisc = 0.0047;
    final visible = ((mu - horizon + halfDisc) / (2 * halfDisc)).clamp(0, 1);
    if (visible <= 0) return Vector3.zero();
    return _transmittance(radius, math.max(mu, horizon + 1e-4)) *
        visible.toDouble();
  }

  static double _cosine(double sine) => math.sqrt(1 - sine * sine);

  static Vector3 _extinction(double height) =>
      _rayleigh * math.exp(-height / 8) +
      Vector3.all(_mieExtinction * math.exp(-height / 1.2)) +
      _ozone * math.max(0, 1 - (height - 25).abs() / 15);

  static Vector3 _scattering(double height) =>
      _rayleigh * math.exp(-height / 8) +
      Vector3.all(_mieScattering * math.exp(-height / 1.2));

  static bool _hitsGround(double r, double mu) =>
      mu < 0 && r * r * (mu * mu - 1) + groundRadius * groundRadius >= 0;

  static double _toTop(double r, double mu) => math.max(
    0,
    -r * mu +
        math.sqrt(math.max(0, r * r * (mu * mu - 1) + topRadius * topRadius)),
  );

  static double _toGround(double r, double mu) => math.max(
    0,
    -r * mu -
        math.sqrt(
          math.max(0, r * r * (mu * mu - 1) + groundRadius * groundRadius),
        ),
  );

  static Vector3 _exp(Vector3 v) =>
      Vector3(math.exp(v.x), math.exp(v.y), math.exp(v.z));

  /// The light left from the top of the atmosphere, at the radius [r] toward
  /// a direction whose cosine with up is [mu].
  static Vector3 _transmittance(double r, double mu) {
    if (_hitsGround(r, mu)) return Vector3.zero();
    const steps = 40;
    final dt = _toTop(r, mu) / steps;
    final depth = Vector3.zero();
    for (var i = 0; i < steps; i++) {
      final t = (i + 0.5) * dt;
      final height = math.sqrt(r * r + t * t + 2 * r * mu * t) - groundRadius;
      depth.addScaled(_extinction(height), -dt);
    }
    return _exp(depth);
  }

  static final double _toHorizon = math.sqrt(
    topRadius * topRadius - groundRadius * groundRadius,
  );

  /// [_transmittance] over the length of the ray to the top (columns) and the
  /// height (rows), as four floats a texel. After Bruneton (2008).
  static Float32List transmittanceTable() {
    final table = Float32List(transmittanceWidth * transmittanceHeight * 4);
    var at = 0;
    for (var row = 0; row < transmittanceHeight; row++) {
      final rho = _toHorizon * (row + 0.5) / transmittanceHeight;
      final r = math.sqrt(rho * rho + groundRadius * groundRadius);
      final shortest = topRadius - r, longest = rho + _toHorizon;
      for (var column = 0; column < transmittanceWidth; column++) {
        final u = (column + 0.5) / transmittanceWidth;
        final d = shortest + u * (longest - shortest);
        final mu = (_toHorizon * _toHorizon - rho * rho - d * d) / (2 * r * d);
        table
          ..setAll(at, _transmittance(r, mu.clamp(-1, 1)).storage)
          ..[at + 3] = 1;
        at += 4;
      }
    }
    return table;
  }

  /// The light scattered more than once, over the cosine of the sun with up
  /// (columns) and the height (rows), as four floats a texel.
  static Float32List scatteringTable(Float32List transmittance) {
    const directions = 64;
    // Evenly over the sphere.
    final rays = [
      for (var i = 0; i < directions; i++)
        if (1 - 2 * (i + 0.5) / directions case final y)
          Vector3(
            _cosine(y) * math.cos(i * math.pi * (3 - math.sqrt(5))),
            y,
            _cosine(y) * math.sin(i * math.pi * (3 - math.sqrt(5))),
          ),
    ];
    final table = Float32List(scatteringSize * scatteringSize * 4);
    var at = 0;
    for (var row = 0; row < scatteringSize; row++) {
      final height = (row + 0.5) / scatteringSize * (topRadius - groundRadius);
      for (var column = 0; column < scatteringSize; column++) {
        final mu = (column + 0.5) / scatteringSize * 2 - 1;
        final sun = Vector3(_cosine(mu), mu, 0);
        final light = Vector3.zero(), again = Vector3.zero();
        for (final ray in rays) {
          _march(transmittance, height, ray, sun, light, again);
        }
        light.scale(1 / directions);
        again.scale(1 / directions);
        table
          ..[at] = light.x / (1 - again.x)
          ..[at + 1] = light.y / (1 - again.y)
          ..[at + 2] = light.z / (1 - again.z)
          ..[at + 3] = 1;
        at += 4;
      }
    }
    return table;
  }

  /// Adds the sunlight scattered into [ray] to [light], and what the air would
  /// scatter of light from everywhere to [again].
  static void _march(
    Float32List transmittance,
    double height,
    Vector3 ray,
    Vector3 sun,
    Vector3 light,
    Vector3 again,
  ) {
    const steps = 20, groundAlbedo = 0.3;
    final r = groundRadius + height;
    final hitsGround = _hitsGround(r, ray.y);
    final length = hitsGround ? _toGround(r, ray.y) : _toTop(r, ray.y);
    final dt = length / steps;
    final left = Vector3.all(1);
    for (var i = 0; i < steps; i++) {
      final p = Vector3(0, r, 0) + ray * ((i + 0.5) * dt);
      final radius = p.length;
      final h = radius - groundRadius;
      final extinction = _extinction(h), scattering = _scattering(h);
      final through = _exp(extinction * -dt);
      final scattered = Vector3(
        left.x * scattering.x * (1 - through.x) / extinction.x,
        left.y * scattering.y * (1 - through.y) / extinction.y,
        left.z * scattering.z * (1 - through.z) / extinction.z,
      );
      again.add(scattered);
      light.add(
        scattered
          ..multiply(_lookUp(transmittance, radius, p.dot(sun) / radius))
          ..scale(1 / (4 * math.pi)),
      );
      left.multiply(through);
    }
    if (!hitsGround) return;
    final mu = (Vector3(0, r, 0) + ray * length).normalized().dot(sun);
    light.add(
      left
        ..multiply(_lookUp(transmittance, groundRadius + 1e-3, mu))
        ..scale(math.max(0, mu) * groundAlbedo / math.pi),
    );
  }

  static Vector3 _lookUp(Float32List table, double r, double mu) {
    if (_hitsGround(r, mu)) return Vector3.zero();
    final rho = math.sqrt(math.max(0, r * r - groundRadius * groundRadius));
    final shortest = topRadius - r, longest = rho + _toHorizon;
    final u = (_toTop(r, mu) - shortest) / (longest - shortest);
    final x = (u * transmittanceWidth - 0.5).clamp(
      0.0,
      transmittanceWidth - 1.0,
    );
    final y = (rho / _toHorizon * transmittanceHeight - 0.5).clamp(
      0.0,
      transmittanceHeight - 1.0,
    );
    final sum = Vector3.zero();
    for (final (dx, dy) in const [(0, 0), (1, 0), (0, 1), (1, 1)]) {
      final column = math.min(x.floor() + dx, transmittanceWidth - 1);
      final row = math.min(y.floor() + dy, transmittanceHeight - 1);
      final tx = x - x.floor(), ty = y - y.floor();
      final at = (row * transmittanceWidth + column) * 4;
      sum.addScaled(
        Vector3(table[at], table[at + 1], table[at + 2]),
        (dx == 0 ? 1 - tx : tx) * (dy == 0 ? 1 - ty : ty),
      );
    }
    return sum;
  }
}
