import 'package:latlong2/latlong.dart';

import 'package:road_hazard_app/core/models/hazard.dart';

/// 시뮬레이션 주행 경로: 송도캠퍼스 부근을 한 바퀴 도는 약 1.7km (예시)
final List<LatLng> demoRoute = [
  LatLng(37.3740, 126.6300),
  LatLng(37.3740, 126.6360),
  LatLng(37.3770, 126.6360),
  LatLng(37.3770, 126.6300),
  LatLng(37.3740, 126.6300),
];

/// 예시 위험 지점 11개. 7개는 경로 위, 4개는 경로 밖(알림이 안 울려야 정상).
List<Hazard> seedHazards() {
  final now = DateTime.now();
  Hazard h(
    String id,
    HazardType type,
    double lat,
    double lng, {
    int severity = 1,
    bool confirmed = true,
    int count = 3,
    double confidence = 0.8,
    Duration ago = const Duration(hours: 2),
    Set<VehicleType> vehicles = const {VehicleType.bike},
    HazardSource source = HazardSource.imu,
    String? description,
  }) {
    return Hazard(
      id: id,
      type: type,
      position: LatLng(lat, lng),
      severity: severity,
      confirmed: confirmed,
      detectionCount: count,
      confidence: confidence,
      lastDetected: now.subtract(ago),
      vehicles: vehicles,
      source: source,
      description: description,
    );
  }

  return [
    // 경로 위
    h('h1', HazardType.pothole, 37.3740, 126.6315,
        severity: 2, count: 7, confidence: 0.92,
        vehicles: {VehicleType.bike, VehicleType.scooter},
        description: '지름 약 30cm, 비 온 뒤 물이 차서 잘 안 보임'),
    h('h2', HazardType.shock, 37.3740, 126.6345, count: 12, confidence: 0.95),
    h('h3', HazardType.crack, 37.3750, 126.6360,
        severity: 2, count: 4, confidence: 0.74, source: HazardSource.camera),
    h('h4', HazardType.puddle, 37.3765, 126.6360,
        confirmed: false, count: 1, confidence: 0.4,
        ago: const Duration(minutes: 25), source: HazardSource.report),
    h('h5', HazardType.step, 37.3770, 126.6330, count: 5, confidence: 0.81),
    h('h6', HazardType.obstacle, 37.3770, 126.6310,
        confirmed: false, count: 1, confidence: 0.35,
        ago: const Duration(minutes: 10), source: HazardSource.report,
        description: '공사 자재가 자전거도로에 놓여 있음'),
    h('h7', HazardType.pothole, 37.3755, 126.6300,
        severity: 2, count: 3, confidence: 0.7,
        vehicles: {VehicleType.scooter}, ago: const Duration(days: 1)),
    // 경로 밖
    h('h8', HazardType.crack, 37.3755, 126.6330,
        confirmed: false, count: 2, confidence: 0.5, source: HazardSource.camera),
    h('h9', HazardType.speedBump, 37.3730, 126.6330, count: 9, confidence: 0.9),
    h('h10', HazardType.pothole, 37.3785, 126.6345,
        severity: 2, count: 2, confidence: 0.6, ago: const Duration(days: 3)),
    h('h11', HazardType.step, 37.3728, 126.6310,
        count: 1, confidence: 0.5, ago: const Duration(days: 20)),
  ];
}
