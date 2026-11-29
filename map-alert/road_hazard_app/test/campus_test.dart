import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:road_hazard_app/core/config.dart';
import 'package:road_hazard_app/ui/map/campus.dart';

void main() {
  group('캠퍼스 경계선', () {
    test('처음 지도 중심은 캠퍼스 안', () {
      expect(isOnCampus(AppConfig.initialCenter), isTrue);
    });

    test('하모니로 건너편 작은 별도 구역은 경계선에서 뺐음', () {
      expect(isOnCampus(LatLng(37.37485, 126.63730)), isFalse);
    });

    test('경계 상자 안이어도 모양 밖(북동쪽 모서리)은 캠퍼스 아님', () {
      final corner = LatLng(37.3790, 126.6370);
      expect(campusBounds.contains(corner), isTrue);
      expect(isOnCampus(corner), isFalse);
    });

    test('센트럴파크 쪽은 캠퍼스 밖', () {
      expect(isOnCampus(LatLng(37.3925, 126.6390)), isFalse);
    });

    test('이동 범위는 캠퍼스에 딱 맞음 (가로·세로 1.5km 이하)', () {
      const d = Distance();
      final ns = d(LatLng(campusBounds.south, campusBounds.west),
          LatLng(campusBounds.north, campusBounds.west));
      final ew = d(LatLng(campusBounds.south, campusBounds.west),
          LatLng(campusBounds.south, campusBounds.east));
      expect(ns, lessThan(1500));
      expect(ew, lessThan(1500));
      for (final ring in campusOutlines) {
        for (final p in ring) {
          expect(campusBounds.contains(p), isTrue);
        }
      }
    });
  });
}
