import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:road_hazard_app/ride/alert_engine.dart';
import 'package:road_hazard_app/ride/ride_simulator.dart';
import 'package:road_hazard_app/core/models/hazard.dart';

// 위도 1도 ≈ 111,320m
const _mPerDegLat = 111320.0;

Hazard _hazardAt(LatLng p, {String id = 'x'}) => Hazard(
      id: id,
      type: HazardType.pothole,
      position: p,
      severity: 2,
      confirmed: true,
      detectionCount: 3,
      confidence: 0.8,
      lastDetected: DateTime(2026, 1, 1),
      vehicles: const {VehicleType.bike},
      source: HazardSource.imu,
    );

void main() {
  final origin = LatLng(37.3740, 126.6300);
  LatLng north(double m) => LatLng(origin.latitude + m / _mPerDegLat, origin.longitude);
  final t0 = DateTime(2026, 11, 2, 12);

  group('AlertEngine', () {
    test('진행 방향 50m 앞이면 예고 알림', () {
      final e = AlertEngine();
      final s = RiderState(position: origin, headingDeg: 0, speedMps: 5);
      final a = e.update(s, [_hazardAt(north(50))], t0);
      expect(a, hasLength(1));
      expect(a.first.level, AlertLevel.ahead);
    });

    test('등 뒤에 있는 위험은 알리지 않음', () {
      final e = AlertEngine();
      final s = RiderState(position: origin, headingDeg: 180, speedMps: 5);
      expect(e.update(s, [_hazardAt(north(50))], t0), isEmpty);
    });

    test('100m보다 멀면 알리지 않음', () {
      final e = AlertEngine();
      final s = RiderState(position: origin, headingDeg: 0, speedMps: 5);
      expect(e.update(s, [_hazardAt(north(150))], t0), isEmpty);
    });

    test('도착 5초 안이면 경고 알림 (20m, 5m/s → 4초)', () {
      final e = AlertEngine();
      final s = RiderState(position: origin, headingDeg: 0, speedMps: 5);
      final a = e.update(s, [_hazardAt(north(20))], t0);
      expect(a.single.level, AlertLevel.imminent);
    });

    test('같은 지점은 5분 동안 다시 알리지 않음', () {
      final e = AlertEngine();
      final s = RiderState(position: origin, headingDeg: 0, speedMps: 5);
      final h = [_hazardAt(north(50))];
      expect(e.update(s, h, t0), hasLength(1));
      expect(e.update(s, h, t0.add(const Duration(minutes: 1))), isEmpty);
      expect(e.update(s, h, t0.add(const Duration(minutes: 6))), hasLength(1));
    });

    test('거의 멈춰 있으면 알리지 않음', () {
      final e = AlertEngine();
      final s = RiderState(position: origin, headingDeg: 0, speedMps: 0.3);
      expect(e.update(s, [_hazardAt(north(20))], t0), isEmpty);
    });

    test('각도 차이 계산', () {
      expect(AlertEngine.angleDiff(10, 350), closeTo(20, 1e-9));
      expect(AlertEngine.angleDiff(350, 10), closeTo(-20, 1e-9));
      expect(AlertEngine.angleDiff(-170, 170), closeTo(20, 1e-9));
    });
  });

  group('RideSimulator', () {
    test('경로를 따라 이동하고 끝에서 멈춤', () {
      final sim = RideSimulator(route: [origin, north(100)], speedMps: 10);
      expect(sim.totalM, closeTo(100, 1));
      sim.advance(5);
      expect(sim.traveledM, closeTo(50, 0.5));
      expect(sim.state.headingDeg.abs(), lessThan(1)); // 북쪽
      sim.advance(10);
      expect(sim.finished, isTrue);
      expect(sim.state.speedMps, 0);
    });
  });
}
