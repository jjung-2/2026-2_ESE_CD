import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'package:road_hazard_app/core/models/hazard.dart';
import 'campus.dart';
import 'cluster.dart';

/// 캠퍼스를 나눈 구역 하나. 캠퍼스 경계선 모양대로 잘려 있어서 네모가 아닐 수 있다.
class CampusZone {
  CampusZone({required this.number, required this.pieces, required this.center});

  /// 1부터. 북쪽 끝 줄부터 서→동 순서.
  final int number;

  /// 구역 모양 (보통 1개, 동쪽 별도 구역이 걸치면 2개)
  final List<List<LatLng>> pieces;

  /// 숫자 마커를 놓을 자리 (구역 안쪽)
  final LatLng center;

  bool contains(LatLng p) => pieces.any((r) => pointInRing(p, r));
}

/// 캠퍼스를 길쭉한 방향 4줄 × 짧은 방향 3칸 = 12구역으로 나눈 것
final List<CampusZone> campusZones = buildCampusZones(campusOutlines, longParts: 4, shortParts: 3);

/// 위험 지점들을 구역별로 묶는다.
/// 구역 안이거나 경계선에서 [campusMarginM] 안(옆 자전거도로)이면 가장 가까운 구역에 넣고,
/// 그보다 먼 지점은 [outside]로 따로 돌려준다 (예전처럼 사각형 칸으로 그림).
({List<HazardCluster> zones, List<Hazard> outside}) groupByZone(Iterable<Hazard> hazards) {
  final byZone = <int, List<Hazard>>{};
  final outside = <Hazard>[];
  for (final h in hazards) {
    final z = zoneIndexOf(h.position);
    if (z == null) {
      outside.add(h);
    } else {
      (byZone[z] ??= []).add(h);
    }
  }
  return (
    zones: [
      for (final e in byZone.entries) zoneCluster(campusZones[e.key], e.value),
    ],
    outside: outside,
  );
}

/// 점이 들어가는 구역 번호(0부터). 없으면 null.
int? zoneIndexOf(LatLng p, {double marginM = campusMarginM}) {
  for (var i = 0; i < campusZones.length; i++) {
    if (campusZones[i].contains(p)) return i;
  }
  final proj = _Proj(campusZones.first.center);
  final q = proj.to(p);
  int? best;
  var bestD = marginM;
  for (var i = 0; i < campusZones.length; i++) {
    for (final ring in campusZones[i].pieces) {
      final d = _distToRing(q, ring.map(proj.to).toList());
      if (d <= bestD) {
        bestD = d;
        best = i;
      }
    }
  }
  return best;
}

/// 구역 + 그 안 위험 지점 → 지도에 칠할 묶음
HazardCluster zoneCluster(CampusZone zone, List<Hazard> hazards) {
  final all = zone.pieces.expand((r) => r);
  return HazardCluster(
    hazards: hazards,
    south: all.map((p) => p.latitude).reduce(math.min),
    north: all.map((p) => p.latitude).reduce(math.max),
    west: all.map((p) => p.longitude).reduce(math.min),
    east: all.map((p) => p.longitude).reduce(math.max),
    shapes: zone.pieces,
    anchor: zone.center,
  );
}

/// 점이 다각형 안에 있는지 (반직선 교차 개수: 홀수 = 안)
bool pointInRing(LatLng p, List<LatLng> ring) {
  var inside = false;
  for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    final a = ring[i], b = ring[j];
    if ((a.latitude > p.latitude) != (b.latitude > p.latitude)) {
      final x = (b.longitude - a.longitude) * (p.latitude - a.latitude) / (b.latitude - a.latitude) +
          a.longitude;
      if (p.longitude < x) inside = !inside;
    }
  }
  return inside;
}

// ───────── 구역 나누기 계산 ─────────

/// 캠퍼스를 넓이가 똑같은 longParts × shortParts 구역으로 나눈다.
/// 1) 경계선을 감싸는 가장 작은 (기울어진) 직사각형을 찾아 긴 쪽/짧은 쪽 방향을 정하고
/// 2) 긴 쪽 방향으로 넓이가 같은 longParts줄로 자르고
/// 3) 줄마다 짧은 쪽 방향으로 넓이가 같은 shortParts칸으로 자른다.
/// 그래서 모든 구역 넓이가 같다 (캠퍼스 46만㎡ ÷ 12 ≈ 3.8만㎡).
List<CampusZone> buildCampusZones(
  List<List<LatLng>> outlines, {
  int longParts = 4,
  int shortParts = 3,
}) {
  final all = outlines.expand((r) => r).toList();
  final origin = LatLng(
    all.map((p) => p.latitude).reduce((a, b) => a + b) / all.length,
    all.map((p) => p.longitude).reduce((a, b) => a + b) / all.length,
  );
  final proj = _Proj(origin);
  final rings = [for (final r in outlines) r.map(proj.to).toList()];
  final pts = rings.expand((r) => r).toList();

  // 가장 작은 감싸는 직사각형의 기울기 (0.5도 간격으로 찾기)
  var bestTheta = 0.0, bestArea = double.infinity;
  for (var deg = 0.0; deg < 90; deg += 0.5) {
    final t = deg * math.pi / 180;
    final b = _bbox(pts.map((p) => _rot(p, -t)));
    final area = (b.$3 - b.$1) * (b.$4 - b.$2);
    if (area < bestArea) {
      bestArea = area;
      bestTheta = t;
    }
  }
  // u = 긴 쪽 축이 되도록 맞춤
  var b = _bbox(pts.map((p) => _rot(p, -bestTheta)));
  if (b.$3 - b.$1 < b.$4 - b.$2) {
    bestTheta += math.pi / 2;
    b = _bbox(pts.map((p) => _rot(p, -bestTheta)));
  }
  final theta = bestTheta;
  final uv = [for (final r in rings) r.map((p) => _rot(p, -theta)).toList()];
  const pad = 1.0; // 칼질 상자가 경계선을 확실히 덮도록 1m 여유
  final (u0, v0, u1, v1) = (b.$1 - pad, b.$2 - pad, b.$3 + pad, b.$4 + pad);

  double areaIn(double ua, double va, double ub, double vb) =>
      uv.fold(0.0, (s, r) => s + _area(_clipRect(r, ua, va, ub, vb)));

  // [lo, x] 넓이가 target이 되는 x 찾기 (반씩 줄여 가며)
  double cut(double lo, double hi, double target, double Function(double x) areaTo) {
    var a = lo, z = hi;
    for (var k = 0; k < 50; k++) {
      final m = (a + z) / 2;
      if (areaTo(m) < target) {
        a = m;
      } else {
        z = m;
      }
    }
    return (a + z) / 2;
  }

  // 긴 쪽: 넓이가 같은 줄로 자르기
  final total = areaIn(u0, v0, u1, v1);
  final uCuts = [
    u0,
    for (var k = 1; k < longParts; k++)
      cut(u0, u1, total * k / longParts, (x) => areaIn(u0, v0, x, v1)),
    u1,
  ];

  // 번호를 북쪽 줄부터, 서쪽 칸부터 매기기 위한 방향
  final uPointsNorth = math.sin(theta) > 0; // u가 커지면 북쪽
  final vPointsEast = -math.sin(theta) > 0; // v가 커지면 동쪽

  final zones = <CampusZone>[];
  for (var r = 0; r < longParts; r++) {
    final i = uPointsNorth ? longParts - 1 - r : r;
    final ua = uCuts[i], ub = uCuts[i + 1];
    // 짧은 쪽: 이 줄 안에서 넓이가 같은 칸으로 자르기
    final rowArea = areaIn(ua, v0, ub, v1);
    final vCuts = [
      v0,
      for (var k = 1; k < shortParts; k++)
        cut(v0, v1, rowArea * k / shortParts, (y) => areaIn(ua, v0, ub, y)),
      v1,
    ];
    for (var c = 0; c < shortParts; c++) {
      final j = vPointsEast ? c : shortParts - 1 - c;
      final pieces = [
        for (final ring in uv) _clipRect(ring, ua, vCuts[j], ub, vCuts[j + 1]),
      ].where((p) => p.length >= 3 && _area(p) > 1).toList()
        ..sort((a, b) => _area(b).compareTo(_area(a)));
      if (pieces.isEmpty) continue;
      zones.add(CampusZone(
        number: zones.length + 1,
        pieces: [
          for (final p in pieces) [for (final q in p) proj.from(_rot(q, theta))],
        ],
        center: proj.from(_rot(_centroid(pieces.first), theta)),
      ));
    }
  }
  return zones;
}

/// 위도·경도 ↔ 기준점에서의 동쪽/북쪽 m (좁은 범위라 평면으로 봐도 충분)
class _Proj {
  _Proj(this.o) : kx = 111320 * math.cos(o.latitude * math.pi / 180);
  final LatLng o;
  final double kx;
  static const ky = 111320.0;
  math.Point<double> to(LatLng p) =>
      math.Point((p.longitude - o.longitude) * kx, (p.latitude - o.latitude) * ky);
  LatLng from(math.Point<double> p) => LatLng(o.latitude + p.y / ky, o.longitude + p.x / kx);
}

math.Point<double> _rot(math.Point<double> p, double t) =>
    math.Point(p.x * math.cos(t) - p.y * math.sin(t), p.x * math.sin(t) + p.y * math.cos(t));

(double, double, double, double) _bbox(Iterable<math.Point<double>> ps) {
  var x0 = double.infinity, y0 = double.infinity, x1 = -double.infinity, y1 = -double.infinity;
  for (final p in ps) {
    x0 = math.min(x0, p.x);
    y0 = math.min(y0, p.y);
    x1 = math.max(x1, p.x);
    y1 = math.max(y1, p.y);
  }
  return (x0, y0, x1, y1);
}

double _signedArea(List<math.Point<double>> r) {
  var s = 0.0;
  for (var i = 0, j = r.length - 1; i < r.length; j = i++) {
    s += r[j].x * r[i].y - r[i].x * r[j].y;
  }
  return s / 2;
}

double _area(List<math.Point<double>> r) => _signedArea(r).abs();

math.Point<double> _centroid(List<math.Point<double>> r) {
  final a = _signedArea(r);
  if (a.abs() < 1e-9) return r.first;
  var cx = 0.0, cy = 0.0;
  for (var i = 0, j = r.length - 1; i < r.length; j = i++) {
    final f = r[j].x * r[i].y - r[i].x * r[j].y;
    cx += (r[j].x + r[i].x) * f;
    cy += (r[j].y + r[i].y) * f;
  }
  return math.Point(cx / (6 * a), cy / (6 * a));
}

/// 다각형을 직사각형 [x0,x1]×[y0,y1] 안쪽만 남기기 (Sutherland–Hodgman)
List<math.Point<double>> _clipRect(List<math.Point<double>> poly, double x0, double y0, double x1, double y1) {
  var out = poly;
  math.Point<double> atX(math.Point<double> a, math.Point<double> b, double x) =>
      math.Point(x, a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x));
  math.Point<double> atY(math.Point<double> a, math.Point<double> b, double y) =>
      math.Point(a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y), y);
  out = _clipEdge(out, (p) => p.x >= x0, (a, b) => atX(a, b, x0));
  out = _clipEdge(out, (p) => p.x <= x1, (a, b) => atX(a, b, x1));
  out = _clipEdge(out, (p) => p.y >= y0, (a, b) => atY(a, b, y0));
  out = _clipEdge(out, (p) => p.y <= y1, (a, b) => atY(a, b, y1));
  return out;
}

List<math.Point<double>> _clipEdge(
  List<math.Point<double>> poly,
  bool Function(math.Point<double>) inside,
  math.Point<double> Function(math.Point<double>, math.Point<double>) cut,
) {
  if (poly.isEmpty) return poly;
  final out = <math.Point<double>>[];
  var prev = poly.last;
  for (final cur in poly) {
    final ci = inside(cur), pi = inside(prev);
    if (ci) {
      if (!pi) out.add(cut(prev, cur));
      out.add(cur);
    } else if (pi) {
      out.add(cut(prev, cur));
    }
    prev = cur;
  }
  return out;
}

double _distToRing(math.Point<double> p, List<math.Point<double>> r) {
  var best = double.infinity;
  for (var i = 0, j = r.length - 1; i < r.length; j = i++) {
    final a = r[j], b = r[i];
    final dx = b.x - a.x, dy = b.y - a.y;
    final len2 = dx * dx + dy * dy;
    final t = len2 == 0 ? 0.0 : (((p.x - a.x) * dx + (p.y - a.y) * dy) / len2).clamp(0.0, 1.0);
    final q = math.Point(a.x + t * dx, a.y + t * dy);
    best = math.min(best, p.distanceTo(q));
  }
  return best;
}
