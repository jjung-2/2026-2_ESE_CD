import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'package:road_hazard_app/core/models/hazard.dart';
import 'risk.dart';

/// 지도를 바둑판(사각형 칸)으로 나눴을 때의 한 칸과 그 안의 위험 지점들
class HazardCluster {
  HazardCluster({
    required this.hazards,
    required this.south,
    required this.west,
    required this.north,
    required this.east,
    this.shapes,
    this.anchor,
  });

  final List<Hazard> hazards;
  final double south, west, north, east;

  /// 캠퍼스 구역처럼 네모가 아닌 모양이면 그 모양 (없으면 [corners] 사각형)
  final List<List<LatLng>>? shapes;

  /// 숫자 마커 자리 (없으면 사각형 가운데)
  final LatLng? anchor;

  LatLng get center => anchor ?? LatLng((south + north) / 2, (west + east) / 2);

  /// 사각형 꼭짓점 4개 (지도에 칠할 때 씀)
  List<LatLng> get corners => [
        LatLng(south, west),
        LatLng(north, west),
        LatLng(north, east),
        LatLng(south, east),
      ];

  int get count => hazards.length;

  /// 칸 안에서 가장 높은 위험도
  RiskLevel get level =>
      hazards.map((h) => RiskScore.level(h)).reduce((a, b) => a.index >= b.index ? a : b);

  /// 구역 위험도: 가장 위험한 지점 점수와 "지점이 몇 개 몰려 있나" 중 큰 쪽.
  /// 1곳 = 그 지점 색, 2곳 = 최소 주의(주황), 3곳 이상 = 위험(빨강)
  RiskLevel get areaLevel {
    final maxScore = hazards.map((h) => RiskScore.of(h)).reduce((a, b) => math.max(a, b));
    final densityScore = count <= 1 ? 0.0 : 0.35 + 0.15 * count;
    return RiskScore.levelOf(math.max(maxScore, densityScore));
  }
}

/// 지도를 화면 기준 약 [cellPx] 픽셀 크기의 사각형 칸으로 나누고, 위험 지점이 있는 칸만 돌려준다.
/// 줌을 한 단계 줄이면 칸 한 변이 2배가 된다 (줌 16 ≈ 120m, 15 ≈ 240m, 14 ≈ 490m).
/// [refLat]: 칸이 정사각형이 되게 맞추는 기준 위도. 지도를 옮겨도 칸이 흔들리지 않게 고정값을 넣는다.
List<HazardCluster> clusterHazards(
  Iterable<Hazard> hazards,
  double zoom, {
  double cellPx = 64,
  double? refLat,
}) {
  if (hazards.isEmpty) return const [];
  final z = zoom.floorToDouble(); // 같은 줌 단계 안에서는 칸이 그대로
  final lngCell = 360 / math.pow(2, z) * cellPx / 256;
  final lat0 = refLat ?? hazards.first.position.latitude;
  final latCell = lngCell * math.cos(lat0 * math.pi / 180);

  final cells = <(int, int), List<Hazard>>{};
  for (final h in hazards) {
    final key = (
      (h.position.latitude / latCell).floor(),
      (h.position.longitude / lngCell).floor(),
    );
    (cells[key] ??= []).add(h);
  }
  return [
    for (final e in cells.entries)
      HazardCluster(
        hazards: e.value,
        south: e.key.$1 * latCell,
        north: (e.key.$1 + 1) * latCell,
        west: e.key.$2 * lngCell,
        east: (e.key.$2 + 1) * lngCell,
      ),
  ];
}
