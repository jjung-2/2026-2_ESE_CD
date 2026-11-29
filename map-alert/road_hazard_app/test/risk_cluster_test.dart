import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:road_hazard_app/ui/map/cluster.dart';
import 'package:road_hazard_app/ui/map/risk.dart';
import 'package:road_hazard_app/core/models/hazard.dart';

final _now = DateTime(2026, 11, 12, 12);

Hazard _h(String id, {int severity = 1, int count = 1, int daysAgo = 0, double lat = 37.3740, double lng = 126.6300}) =>
    Hazard(
      id: id,
      type: HazardType.pothole,
      position: LatLng(lat, lng),
      severity: severity,
      confirmed: true,
      detectionCount: count,
      confidence: 0.8,
      lastDetected: _now.subtract(Duration(days: daysAgo)),
      vehicles: const {VehicleType.bike},
      source: HazardSource.imu,
    );

void main() {
  group('위험도', () {
    test('큰 충격 + 많이 감지 + 최근 = 위험(빨강)', () {
      expect(RiskScore.level(_h('a', severity: 2, count: 7), _now), RiskLevel.danger);
    });
    test('작은 충격 + 1번 + 20일 전 = 낮음(초록)', () {
      expect(RiskScore.level(_h('b', count: 1, daysAgo: 20), _now), RiskLevel.low);
    });
    test('작은 충격 + 1번 + 오늘 = 보통(노랑)', () {
      expect(RiskScore.level(_h('c', count: 1), _now), RiskLevel.moderate);
    });
    test('점수는 0~1 사이', () {
      final s = RiskScore.of(_h('d', severity: 2, count: 100), _now);
      expect(s, inInclusiveRange(0.0, 1.0));
    });
  });

  group('묶음', () {
    final near1 = _h('n1', severity: 2, count: 7);
    final near2 = _h('n2', count: 1, lat: 37.37401, lng: 126.63001); // 약 1m 옆
    final far = _h('f', lat: 37.3800, lng: 126.6400); // 약 1km 떨어짐

    test('멀리서 보면 가까운 지점끼리 묶임', () {
      final cs = clusterHazards([near1, near2, far], 13);
      expect(cs.map((c) => c.count).toList()..sort(), [1, 2]);
    });
    test('묶음 색은 안에서 가장 높은 위험도', () {
      final c = clusterHazards([near1, near2], 13).single;
      expect(c.level, RiskLevel.danger);
    });
    test('낮은 위험이라도 3곳 이상 몰리면 구역은 빨강', () {
      final lows = [
        for (var i = 0; i < 3; i++) _h('l$i', count: 1, daysAgo: 20, lat: 37.3740 + i * 0.00001),
      ];
      final c = clusterHazards(lows, 13).single;
      expect(c.level, RiskLevel.low);
      expect(c.areaLevel, RiskLevel.danger);
    });
    test('1곳만 있으면 구역 색 = 그 지점 색', () {
      final c = clusterHazards([_h('one', count: 1, daysAgo: 20)], 13).single;
      expect(c.areaLevel, RiskLevel.low);
    });
  });
}
