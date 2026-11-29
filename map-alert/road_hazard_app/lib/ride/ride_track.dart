import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import 'alert_engine.dart';

/// 주행 기록의 한 줄 (GPS 한 점)
class TrackPoint {
  const TrackPoint({required this.time, required this.position, this.speedMps, this.headingDeg});

  final DateTime time;
  final LatLng position;
  final double? speedMps;
  final double? headingDeg;
}

/// 실제로 달린 기록(CSV)을 그대로 다시 재생하기 위한 주행 기록.
/// 단말 팀이 모은 로그나 폰 GPS 기록을 assets/rides/ 에 넣으면 앱에서 고를 수 있다.
///
/// CSV 형식 (첫 줄은 열 이름, 순서는 상관없음):
///   timestamp,lat,lng,speed_mps,heading_deg
///   2026-11-20T14:03:11+09:00,37.37400,126.63000,5.1,90
/// - 꼭 필요한 열: 시간(timestamp/time), lat, lng(lon)
/// - speed_mps, heading_deg가 없으면 앞뒤 점으로 계산
/// - 시간은 ISO 형식 또는 "시작부터 초"(t, 0.0, 1.0 ...) 둘 다 됨
class RideTrack {
  RideTrack(this.name, List<TrackPoint> points) : points = List.unmodifiable(points) {
    if (this.points.length < 2) throw const FormatException('점이 2개 이상 필요해요.');
  }

  final String name;
  final List<TrackPoint> points;

  static final Distance _dist = Distance();

  Duration get duration => points.last.time.difference(points.first.time);

  List<LatLng> get path => [for (final p in points) p.position];

  double get lengthM {
    var m = 0.0;
    for (var i = 1; i < points.length; i++) {
      m += _dist.distance(points[i - 1].position, points[i].position);
    }
    return m;
  }

  /// 시작부터 [elapsed] 지난 시점의 상태 (두 점 사이는 직선 보간)
  RiderState stateAt(Duration elapsed) {
    final t = points.first.time.add(elapsed);
    var i = 1;
    while (i < points.length - 1 && points[i].time.isBefore(t)) {
      i++;
    }
    final a = points[i - 1];
    final b = points[i];
    final span = b.time.difference(a.time).inMilliseconds;
    final double f =
        span <= 0 ? 1.0 : (t.difference(a.time).inMilliseconds / span).clamp(0.0, 1.0).toDouble();
    final pos = LatLng(
      a.position.latitude + (b.position.latitude - a.position.latitude) * f,
      a.position.longitude + (b.position.longitude - a.position.longitude) * f,
    );
    final segM = _dist.distance(a.position, b.position);
    final segS = span / 1000.0;
    final speed = b.speedMps ?? a.speedMps ?? (segS > 0 ? segM / segS : 0.0);
    final heading = b.headingDeg ?? (segM > 0.5 ? _dist.bearing(a.position, b.position) : (a.headingDeg ?? 0.0));
    return RiderState(position: pos, headingDeg: (heading + 360) % 360, speedMps: speed);
  }

  /// CSV 글자 → 주행 기록
  static RideTrack parseCsv(String name, String csv) {
    final lines = csv
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('#'))
        .toList();
    if (lines.length < 3) throw const FormatException('줄이 너무 적어요.');
    final head = lines.first.split(',').map((h) => h.trim().toLowerCase()).toList();
    int col(List<String> names) => head.indexWhere(names.contains);
    final iTime = col(['timestamp', 'time', 't', 'time_s']);
    final iLat = col(['lat', 'latitude']);
    final iLng = col(['lng', 'lon', 'long', 'longitude']);
    final iSpeed = col(['speed_mps', 'speed']);
    final iHead = col(['heading_deg', 'heading', 'course']);
    if (iTime < 0 || iLat < 0 || iLng < 0) {
      throw const FormatException('첫 줄에 timestamp, lat, lng 열이 있어야 해요.');
    }

    final base = DateTime(2000);
    final points = <TrackPoint>[];
    for (final line in lines.skip(1)) {
      final c = line.split(',').map((x) => x.trim()).toList();
      if (c.length <= [iTime, iLat, iLng].reduce((a, b) => a > b ? a : b)) continue;
      final lat = double.tryParse(c[iLat]);
      final lng = double.tryParse(c[iLng]);
      if (lat == null || lng == null || (lat == 0 && lng == 0)) continue; // GPS 못 잡은 줄
      final secs = double.tryParse(c[iTime]);
      final time = secs != null
          ? base.add(Duration(milliseconds: (secs * 1000).round()))
          : DateTime.tryParse(c[iTime]);
      if (time == null) continue;
      double? opt(int i) => i >= 0 && i < c.length ? double.tryParse(c[i]) : null;
      final heading = opt(iHead);
      points.add(TrackPoint(
        time: time,
        position: LatLng(lat, lng),
        speedMps: opt(iSpeed),
        headingDeg: heading != null && heading >= 0 ? heading : null,
      ));
    }
    points.sort((a, b) => a.time.compareTo(b.time));
    return RideTrack(name, points);
  }

  /// assets/rides/ 안의 CSV 파일 이름들
  static Future<List<String>> listAssets() async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    return manifest.listAssets().where((a) => a.startsWith('assets/rides/') && a.endsWith('.csv')).toList()
      ..sort();
  }

  static Future<RideTrack> loadAsset(String path) async {
    final text = await rootBundle.loadString(path);
    return parseCsv(path.split('/').last.replaceAll('.csv', ''), text);
  }
}
