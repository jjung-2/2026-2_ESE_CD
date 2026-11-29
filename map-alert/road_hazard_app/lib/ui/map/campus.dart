import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'campus_zones.dart' show pointInRing;

/// 인천대 송도캠퍼스 실제 경계선.
/// 출처: OpenStreetMap relation 19249532 "인천대학교 송도캠퍼스" (© OpenStreetMap contributors, ODbL).
/// 본 캠퍼스(약 46만㎡)만 쓴다. OSM에 있는 하모니로 건너편 작은 별도 구역(약 1만㎡)은
/// 지도에서 튀어나와 보여서 뺐다 (그쪽 위험 지점은 경계선 80m 안이라 가까운 구역에 들어감).
/// 경계가 바뀌면 https://www.openstreetmap.org/relation/19249532 에서 다시 받아 넣는다.
final List<List<LatLng>> campusOutlines = [
  [
    LatLng(37.379211, 126.632570), LatLng(37.379209, 126.632498), LatLng(37.379207, 126.632449),
    LatLng(37.379035, 126.632262), LatLng(37.377962, 126.631098), LatLng(37.375324, 126.628234),
    LatLng(37.375277, 126.628183), LatLng(37.375012, 126.627896), LatLng(37.374703, 126.627560),
    LatLng(37.374299, 126.627106), LatLng(37.374204, 126.627034), LatLng(37.374124, 126.627000),
    LatLng(37.374018, 126.627001), LatLng(37.373941, 126.627022), LatLng(37.373879, 126.627076),
    LatLng(37.372986, 126.628088), LatLng(37.372688, 126.628547), LatLng(37.372555, 126.628823),
    LatLng(37.371309, 126.631409), LatLng(37.371175, 126.631685), LatLng(37.371037, 126.632057),
    LatLng(37.370880, 126.632378), LatLng(37.370941, 126.632723), LatLng(37.371316, 126.633126),
    LatLng(37.371648, 126.633446), LatLng(37.371677, 126.633464), LatLng(37.371709, 126.633470),
    LatLng(37.371741, 126.633465), LatLng(37.371769, 126.633474), LatLng(37.371992, 126.633708),
    LatLng(37.376092, 126.637525), LatLng(37.376213, 126.637500), LatLng(37.376244, 126.637444),
    LatLng(37.376282, 126.637374), LatLng(37.376323, 126.637299), LatLng(37.376337, 126.637273),
    LatLng(37.376396, 126.637167), LatLng(37.376513, 126.637034), LatLng(37.377577, 126.635283),
    LatLng(37.377633, 126.635120), LatLng(37.378134, 126.634298), LatLng(37.378214, 126.634221),
    LatLng(37.378544, 126.633676), LatLng(37.378591, 126.633599), LatLng(37.378638, 126.633521),
    LatLng(37.378722, 126.633382), LatLng(37.378791, 126.633210), LatLng(37.378977, 126.632912),
    LatLng(37.379042, 126.632839), LatLng(37.379075, 126.632802),
  ],
];

/// 경계선 바깥으로 남겨 두는 여유 (m). 캠퍼스 바로 옆 자전거도로까지 보이게.
const double campusMarginM = 80;

/// 지도를 움직일 수 있는 범위: 캠퍼스 경계선에 [campusMarginM]만큼 여유를 둔 상자.
final LatLngBounds campusBounds = _boundsWithMargin(campusOutlines, campusMarginM);

LatLngBounds _boundsWithMargin(List<List<LatLng>> rings, double marginM) {
  final all = rings.expand((r) => r);
  var s = 90.0, n = -90.0, w = 180.0, e = -180.0;
  for (final p in all) {
    s = math.min(s, p.latitude);
    n = math.max(n, p.latitude);
    w = math.min(w, p.longitude);
    e = math.max(e, p.longitude);
  }
  const mPerDegLat = 111320.0;
  final dLat = marginM / mPerDegLat;
  final dLng = marginM / (mPerDegLat * math.cos((s + n) / 2 * math.pi / 180));
  return LatLngBounds(LatLng(s - dLat, w - dLng), LatLng(n + dLat, e + dLng));
}

/// 점이 캠퍼스 경계선 안에 있는지 (선 위는 어느 쪽이든 될 수 있음)
bool isOnCampus(LatLng p) => campusOutlines.any((ring) => pointInRing(p, ring));

/// 캠퍼스 바깥을 살짝 어둡게 덮는 판 (캠퍼스 모양으로 구멍이 뚫려 있음).
/// 화면 회전·여유 테두리까지 덮도록 이동 범위보다 넉넉하게 잡는다.
List<LatLng> get campusMaskOuter {
  const pad = 0.05; // 약 5km
  return [
    LatLng(campusBounds.south - pad, campusBounds.west - pad),
    LatLng(campusBounds.north + pad, campusBounds.west - pad),
    LatLng(campusBounds.north + pad, campusBounds.east + pad),
    LatLng(campusBounds.south - pad, campusBounds.east + pad),
  ];
}
