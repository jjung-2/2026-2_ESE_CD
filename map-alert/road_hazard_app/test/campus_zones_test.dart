import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:road_hazard_app/core/config.dart';
import 'package:road_hazard_app/core/models/hazard.dart';
import 'package:road_hazard_app/ui/map/campus.dart';
import 'package:road_hazard_app/ui/map/campus_zones.dart';
import 'package:road_hazard_app/ui/map/risk.dart';

Hazard _h(String id, double lat, double lng) => Hazard(
      id: id,
      type: HazardType.pothole,
      position: LatLng(lat, lng),
      severity: 1,
      confirmed: true,
      detectionCount: 1,
      confidence: 0.8,
      lastDetected: DateTime.now().subtract(const Duration(days: 20)),
      vehicles: const {VehicleType.bike},
      source: HazardSource.imu,
    );

// 다각형 넓이 (㎡, 좁은 범위 평면 근사)
double _areaM2(List<LatLng> r) {
  final kx = 111320 * math.cos(r.first.latitude * math.pi / 180);
  var s = 0.0;
  for (var i = 0, j = r.length - 1; i < r.length; j = i++) {
    s += (r[j].longitude * kx) * (r[i].latitude * 111320) - (r[i].longitude * kx) * (r[j].latitude * 111320);
  }
  return s.abs() / 2;
}

void main() {
  group('캠퍼스 12구역', () {
    test('구역은 12개 안팎이고 번호가 1부터 차례로', () {
      expect(campusZones.length, 12);
      expect(campusZones.map((z) => z.number), [for (var i = 1; i <= campusZones.length; i++) i]);
    });

    test('구역 넓이를 다 더하면 캠퍼스 넓이와 같음 (빈틈·겹침 없음)', () {
      final campus = campusOutlines.map(_areaM2).reduce((a, b) => a + b);
      final zones = campusZones.expand((z) => z.pieces).map(_areaM2).reduce((a, b) => a + b);
      expect(zones, closeTo(campus, campus * 0.02));
    });

    test('12구역 넓이가 모두 같음 (1% 안쪽 차이)', () {
      final areas = [for (final z in campusZones) z.pieces.map(_areaM2).reduce((a, b) => a + b)];
      final avg = areas.reduce((a, b) => a + b) / areas.length;
      for (final a in areas) {
        expect(a, closeTo(avg, avg * 0.01));
      }
    });

    test('구역 숫자 자리는 그 구역 안', () {
      for (final z in campusZones) {
        expect(z.contains(z.center), isTrue, reason: '${z.number}구역');
      }
    });

    test('캠퍼스 안 점은 정확히 한 구역에 들어감', () {
      for (final p in [AppConfig.initialCenter, LatLng(37.3780, 126.6325), LatLng(37.3725, 126.6320)]) {
        expect(isOnCampus(p), isTrue);
        expect(campusZones.where((z) => z.contains(p)), hasLength(1));
      }
    });

    test('경계선 바로 밖(옆 자전거도로)은 가까운 구역, 멀면 구역 없음', () {
      // 서쪽 경계선(37.3741, 126.6270)에서 약 30m 서쪽
      expect(zoneIndexOf(LatLng(37.3741, 126.6267)), isNotNull);
      expect(zoneIndexOf(LatLng(37.3925, 126.6390)), isNull);
    });

    test('같은 구역 3곳이면 구역 색은 빨강, 먼 지점은 outside로', () {
      final z = campusZones[4].center;
      final g = groupByZone([
        _h('a', z.latitude, z.longitude),
        _h('b', z.latitude + 0.00002, z.longitude),
        _h('c', z.latitude, z.longitude + 0.00002),
        _h('far', 37.3925, 126.6390),
      ]);
      expect(g.zones.single.count, 3);
      expect(g.zones.single.areaLevel, RiskLevel.danger);
      expect(g.zones.single.shapes, isNotNull);
      expect(g.outside.single.id, 'far');
    });

    test('미리보기용 구역 좌표 저장', () {
      final out = Platform.environment['ZONES_DUMP'];
      if (out == null) return;
      File(out).writeAsStringSync(jsonEncode({
        'campus': [for (final r in campusOutlines) [for (final p in r) [p.latitude, p.longitude]]],
        'zones': [
          for (final z in campusZones)
            {
              'n': z.number,
              'c': [z.center.latitude, z.center.longitude],
              'pieces': [for (final r in z.pieces) [for (final p in r) [p.latitude, p.longitude]]],
            }
        ],
      }));
    });
  });
}

