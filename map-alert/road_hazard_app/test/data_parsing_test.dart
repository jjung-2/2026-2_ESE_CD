import 'package:flutter_test/flutter_test.dart';
import 'package:road_hazard_app/core/models/hazard.dart';
import 'package:road_hazard_app/ride/ride_track.dart';

void main() {
  group('Hazard.fromJson (계획서 9장 형식)', () {
    test('계획서 예시 그대로 읽힘', () {
      final h = Hazard.fromJson({
        'id': 12,
        'type': 'pothole',
        'lat': 37.3752,
        'lng': 126.6331,
        'severity': 2,
        'status': 'confirmed',
        'report_count': 4,
        'updated_at': '2026-11-20T14:05:00+09:00',
      });
      expect(h.id, '12');
      expect(h.type, HazardType.pothole);
      expect(h.isDanger, isTrue);
      expect(h.confirmed, isTrue);
      expect(h.detectionCount, 4);
      expect(h.lastDetected.toUtc(), DateTime.utc(2026, 11, 20, 5, 5));
    });

    test('단말 이름(bump)·문자열 숫자·g값 severity도 받아 줌', () {
      final h = Hazard.fromJson({
        'id': 'a1',
        'type': 'bump',
        'lat': '37.37',
        'lng': '126.63',
        'severity': 1.4,
        'source': 'imu',
      });
      expect(h.type, HazardType.shock);
      expect(h.position.latitude, closeTo(37.37, 1e-9));
      expect(h.severity, 1);
      expect(h.confirmed, isFalse);
      expect(h.source, HazardSource.imu);
    });

    test('모르는 유형은 장애물로', () {
      final h = Hazard.fromJson({'id': 1, 'type': '??', 'lat': 0, 'lng': 0});
      expect(h.type, HazardType.obstacle);
    });
  });

  test('시간은 +09:00 형식으로 보냄', () {
    final s = isoWithOffset(DateTime(2026, 11, 20, 14, 3, 11));
    expect(s, startsWith('2026-11-20T14:03:11'));
    expect(RegExp(r'[+-]\d\d:\d\d$').hasMatch(s), isTrue);
  });

  test('제보 대기열 저장·복원', () {
    final r = HazardReport(
      type: HazardType.crack,
      position: Hazard.fromJson({'id': 1, 'type': 'crack', 'lat': 37.1, 'lng': 126.2}).position,
      vehicle: VehicleType.scooter,
      description: '테스트',
    );
    final back = HazardReport.fromJson(r.toJson());
    expect(back.type, HazardType.crack);
    expect(back.vehicle, VehicleType.scooter);
    expect(back.position.longitude, closeTo(126.2, 1e-9));
    expect(back.createdAt.difference(r.createdAt).inSeconds.abs(), lessThanOrEqualTo(1));
  });

  group('RideTrack CSV', () {
    const csv = '''
# 주석 줄은 무시
timestamp,lat,lng,speed_mps,heading_deg
2026-11-20T14:00:00+09:00,37.3740,126.6300,5,90
2026-11-20T14:00:01+09:00,0,0,5,90
2026-11-20T14:00:02+09:00,37.3740,126.6311,5,90
2026-11-20T14:00:04+09:00,37.3740,126.6333,5,90
''';

    test('읽기: 주석·GPS 못 잡은 줄(0,0)은 건너뜀', () {
      final t = RideTrack.parseCsv('x', csv);
      expect(t.points, hasLength(3));
      expect(t.duration, const Duration(seconds: 4));
    });

    test('중간 시점은 두 점 사이로 보간', () {
      final t = RideTrack.parseCsv('x', csv);
      final s = t.stateAt(const Duration(seconds: 1));
      expect(s.position.longitude, closeTo(126.63055, 1e-5));
      expect(s.headingDeg, closeTo(90, 1));
    });

    test('속도·방향 열이 없어도 계산', () {
      const bare = 't,lat,lng\n0,37.3740,126.6300\n1,37.3740,126.6301\n2,37.3740,126.6302\n';
      final t = RideTrack.parseCsv('bare', bare);
      final s = t.stateAt(const Duration(milliseconds: 1500));
      expect(s.speedMps, closeTo(8.85, 0.2)); // 경도 0.0001도 ≈ 8.85m (위도 37.37)
      expect(s.headingDeg, closeTo(90, 1));
    });

    test('필수 열이 없으면 오류', () {
      expect(() => RideTrack.parseCsv('bad', 'a,b\n1,2\n3,4\n5,6\n'), throwsFormatException);
    });
  });
}
