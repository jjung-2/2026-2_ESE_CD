import 'package:latlong2/latlong.dart';

import 'package:road_hazard_app/core/models/hazard.dart';

/// 지금 주행 상태 (위치, 진행 방향, 속도)
class RiderState {
  const RiderState({
    required this.position,
    required this.headingDeg,
    required this.speedMps,
  });

  final LatLng position;

  /// 북쪽 0도, 시계 방향 (동쪽 90도)
  final double headingDeg;
  final double speedMps;
}

enum AlertLevel {
  /// 100m 안쪽, 미리 알림 (나중에 음성 예고)
  ahead,

  /// 도착 5초 전, 진동·경고음
  imminent,
}

class HazardAlert {
  const HazardAlert({required this.hazard, required this.level, required this.distanceM});

  final Hazard hazard;
  final AlertLevel level;
  final double distanceM;
}

/// 계획서 6단계 알림 규칙을 그대로 옮긴 것.
/// - 진행 방향 ±45도 안의 위험만
/// - 100m 앞에서 예고, 도착 5초 전에 경고
/// - 같은 지점은 5분 동안 다시 알리지 않음
/// 화면·소리와 분리해 두어서 단위 테스트로 검증할 수 있다.
class AlertEngine {
  AlertEngine({
    this.aheadDistanceM = 100,
    this.coneHalfAngleDeg = 45,
    this.imminentSeconds = 5,
    this.cooldown = const Duration(minutes: 5),
    this.minSpeedMps = 1.0,
  });

  final double aheadDistanceM;
  final double coneHalfAngleDeg;
  final double imminentSeconds;
  final Duration cooldown;

  /// 이보다 느리면(거의 멈춤) 방향을 믿을 수 없어서 알리지 않음
  final double minSpeedMps;

  final Distance _dist = Distance();
  final Map<String, DateTime> _lastFired = {};

  /// 새 위치가 들어올 때마다 호출. 이번에 새로 울려야 할 알림만 돌려준다(가까운 순).
  List<HazardAlert> update(RiderState s, Iterable<Hazard> hazards, DateTime now) {
    final out = <HazardAlert>[];
    if (s.speedMps < minSpeedMps) return out;

    for (final h in hazards) {
      final d = _dist.distance(s.position, h.position);
      if (d > aheadDistanceM) continue;

      final bearing = _dist.bearing(s.position, h.position);
      if (angleDiff(bearing, s.headingDeg).abs() > coneHalfAngleDeg) continue;

      final eta = d / s.speedMps;
      final level = eta <= imminentSeconds ? AlertLevel.imminent : AlertLevel.ahead;
      final key = '${h.id}:${level.name}';
      final last = _lastFired[key];
      if (last != null && now.difference(last) < cooldown) continue;

      _lastFired[key] = now;
      // 바로 경고 단계로 들어왔으면, 그 뒤에 예고가 또 울리지 않게 함께 기록
      if (level == AlertLevel.imminent) _lastFired['${h.id}:${AlertLevel.ahead.name}'] = now;

      out.add(HazardAlert(hazard: h, level: level, distanceM: d));
    }

    out.sort((a, b) => a.distanceM.compareTo(b.distanceM));
    return out;
  }

  void reset() => _lastFired.clear();

  /// 두 방위각의 차이를 -180 ~ 180도로
  static double angleDiff(double a, double b) {
    var d = (a - b) % 360; // Dart의 %는 항상 0 이상
    if (d > 180) d -= 360;
    return d;
  }
}
