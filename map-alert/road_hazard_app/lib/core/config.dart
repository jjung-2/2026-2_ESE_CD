import 'package:latlong2/latlong.dart';

/// 바뀌지 않는 앱 설정값. (서버 주소·알림 값처럼 앱 안에서 바꾸는 값은 settings.dart)
class AppConfig {
  AppConfig._();

  /// OpenStreetMap 타일 사용 규정상 앱 식별자를 보내야 한다.
  static const String userAgentPackageName = 'kr.ac.inu.capstone5.road_hazard_app';

  /// 처음 지도 중심: 인천대 송도캠퍼스
  static final LatLng initialCenter = LatLng(37.3755, 126.6330);

  // 지도를 움직일 수 있는 범위는 실제 캠퍼스 경계선으로 정함 → ui/map/campus.dart (campusBounds)

  static const double minZoom = 14;
  static const double maxZoom = 19;
  static const double initialZoom = 16;

  /// 캠퍼스를 반듯하게 보는 지도 회전 각도(도). 송도캠퍼스 긴 쪽이 북쪽에서 약 37.5도 기울어 있음.
  /// 이 값이면 캠퍼스 12구역 선이 화면 가로·세로와 나란해진다 (ui/map/campus_zones.dart).
  static const double campusRotationDeg = -37.5;

  /// 위험 지점을 받아 오는 반경 (m)
  static const double fetchRadiusM = 1000;

  /// 위험 지점 자동 새로고침 주기 (계획서 14주차: 30초)
  static const Duration refreshInterval = Duration(seconds: 30);

  /// 서버 응답 기다리는 시간
  static const Duration requestTimeout = Duration(seconds: 8);

  /// 이 줌보다 멀리서 보면 캠퍼스 12구역에 위험도 색을 칠함 (ui/map/campus_zones.dart).
  /// 18 = 건물 이름이 보일 만큼 확대해도 색이 보이고, 그보다 더 확대하면 마커만 남음.
  static const double gridBelowZoom = 18;

  /// 이 줌보다 멀리서 보면 개별 마커 대신 구역별 숫자만 표시
  static const double clusterBelowZoom = 15;

  /// 주행 시뮬레이션: 5 m/s = 18 km/h, 5배속
  static const double simSpeedMps = 5.0;
  static const double simTimeScale = 5.0;
}
