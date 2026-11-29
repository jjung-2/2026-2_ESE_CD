import 'package:latlong2/latlong.dart';

import 'alert_engine.dart';

/// 단말·GPS 없이 알림을 시험하기 위한 가짜 주행. 경로를 일정 속도로 따라간다.
class RideSimulator {
  RideSimulator({required List<LatLng> route, required this.speedMps})
      : assert(route.length >= 2),
        _route = List.unmodifiable(route) {
    for (var i = 1; i < _route.length; i++) {
      _cum.add(_cum.last + _dist.distance(_route[i - 1], _route[i]));
    }
  }

  static final Distance _dist = Distance();

  final List<LatLng> _route;
  final double speedMps;

  /// 출발점부터 각 꼭짓점까지 누적 거리(m)
  final List<double> _cum = [0.0];
  double _traveled = 0;

  double get totalM => _cum.last;
  double get traveledM => _traveled;
  bool get finished => _traveled >= totalM;
  RiderState get state => _stateAt(_traveled);

  /// dtSeconds만큼 앞으로 이동하고 새 상태를 돌려준다.
  RiderState advance(double dtSeconds) {
    _traveled = (_traveled + speedMps * dtSeconds).clamp(0.0, totalM).toDouble();
    return state;
  }

  RiderState _stateAt(double d) {
    var i = 1;
    while (i < _cum.length - 1 && _cum[i] < d) {
      i++;
    }
    final a = _route[i - 1];
    final b = _route[i];
    final segLen = _cum[i] - _cum[i - 1];
    final double t = segLen == 0 ? 0.0 : ((d - _cum[i - 1]) / segLen).clamp(0.0, 1.0).toDouble();
    final pos = LatLng(
      a.latitude + (b.latitude - a.latitude) * t,
      a.longitude + (b.longitude - a.longitude) * t,
    );
    return RiderState(
      position: pos,
      headingDeg: _dist.bearing(a, b),
      speedMps: finished ? 0 : speedMps,
    );
  }
}
