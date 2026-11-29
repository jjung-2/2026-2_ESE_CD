import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

/// 위험 유형. code는 서버와 주고받는 값, label은 화면 표시용.
/// aliases: 단말·카메라 AI가 다른 이름으로 보내도 같은 유형으로 읽기 위한 별칭.
enum HazardType {
  pothole('pothole', '포트홀', Icons.trip_origin),
  shock('shock', '충격 구간', Icons.vibration, ['bump', 'impact']),
  speedBump('speed_bump', '과속방지턱', Icons.speed, ['speedbump', 'speed-bump']),
  crack('crack', '노면 크랙', Icons.texture),
  step('step', '단차·들뜸', Icons.stairs, ['paver', 'curb']),
  puddle('puddle', '물웅덩이', Icons.water_drop, ['water']),
  obstacle('obstacle', '장애물', Icons.warning_amber);

  const HazardType(this.code, this.label, this.icon, [this.aliases = const []]);
  final String code;
  final String label;
  final IconData icon;
  final List<String> aliases;

  static HazardType fromCode(String? code) {
    final c = (code ?? '').trim().toLowerCase();
    for (final t in HazardType.values) {
      if (t.code == c || t.aliases.contains(c)) return t;
    }
    return HazardType.obstacle;
  }
}

enum VehicleType {
  bike('bike', '자전거'),
  scooter('scooter', '킥보드');

  const VehicleType(this.code, this.label);
  final String code;
  final String label;

  static VehicleType fromCode(String? code) => VehicleType.values
      .firstWhere((v) => v.code == code, orElse: () => VehicleType.bike);
}

/// 어떻게 발견된 위험인지
enum HazardSource {
  imu('imu', '충격 감지'),
  camera('camera', '카메라 인식'),
  report('report', '사용자 제보');

  const HazardSource(this.code, this.label);
  final String code;
  final String label;

  static HazardSource fromCode(String? code) => switch ((code ?? '').toLowerCase()) {
        'imu' || 'device' || 'sensor' => HazardSource.imu,
        'camera' || 'ai' || 'yolo' => HazardSource.camera,
        _ => HazardSource.report,
      };
}

/// 서버가 같은 지점의 감지 기록들을 묶어 만든 "위험 지점" 하나.
class Hazard {
  const Hazard({
    required this.id,
    required this.type,
    required this.position,
    required this.severity,
    required this.confirmed,
    required this.detectionCount,
    required this.confidence,
    required this.lastDetected,
    required this.vehicles,
    required this.source,
    this.description,
    this.photoUrl,
  });

  final String id;
  final HazardType type;
  final LatLng position;

  /// 1 = 주의, 2 = 위험
  final int severity;

  /// 여러 번 감지·확인되어 확정된 지점인지 (서버가 판단)
  final bool confirmed;
  final int detectionCount;

  /// 0.0 ~ 1.0
  final double confidence;
  final DateTime lastDetected;
  final Set<VehicleType> vehicles;
  final HazardSource source;
  final String? description;

  /// 서버 사진 주소 또는 (가짜 서버일 때) 폰 안의 파일 경로
  final String? photoUrl;

  bool get isDanger => severity >= 2;

  Hazard copyWith({
    bool? confirmed,
    int? detectionCount,
    double? confidence,
    DateTime? lastDetected,
  }) {
    return Hazard(
      id: id,
      type: type,
      position: position,
      severity: severity,
      confirmed: confirmed ?? this.confirmed,
      detectionCount: detectionCount ?? this.detectionCount,
      confidence: confidence ?? this.confidence,
      lastDetected: lastDetected ?? this.lastDetected,
      vehicles: vehicles,
      source: source,
      description: description,
      photoUrl: photoUrl,
    );
  }

  /// 서버 JSON → Hazard. 계획서 9장 형식을 기본으로 읽고, 다른 이름도 받아 준다.
  ///   필수: id, type, lat, lng
  ///   권장: severity(1 주의 / 2 위험), status("confirmed"/"unconfirmed"),
  ///         report_count, updated_at, source("imu"/"camera"/"report")
  factory Hazard.fromJson(Map<String, dynamic> j) {
    num? n(String k) => j[k] is num ? j[k] as num : num.tryParse('${j[k] ?? ''}');
    final status = (j['status'] ?? '').toString().toLowerCase();
    final confirmed = j['confirmed'] is bool ? j['confirmed'] as bool : status == 'confirmed';
    final count = (n('report_count') ?? n('detection_count') ?? 1).toInt();
    final timeText = (j['updated_at'] ?? j['last_detected'] ?? j['timestamp'])?.toString();
    final time = timeText == null ? null : DateTime.tryParse(timeText);
    final sev = (n('severity') ?? 1).toDouble();
    return Hazard(
      id: j['id'].toString(),
      type: HazardType.fromCode(j['type']?.toString()),
      position: LatLng(n('lat')!.toDouble(), n('lng')!.toDouble()),
      // 서버가 충격 크기(g)를 그대로 줘도 1·2 등급으로 맞춘다 (2 이상 = 위험)
      severity: sev >= 2 ? 2 : 1,
      confirmed: confirmed,
      detectionCount: count,
      confidence: (n('confidence') ?? (confirmed ? 0.8 : 0.4)).toDouble(),
      lastDetected: (time ?? DateTime.now()).toLocal(),
      vehicles: ((j['vehicles'] as List?) ?? const ['bike'])
          .map((v) => VehicleType.fromCode(v?.toString()))
          .toSet(),
      source: HazardSource.fromCode(j['source']?.toString()),
      description: j['description']?.toString(),
      photoUrl: (j['photo_url'] ?? j['image_url'])?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.code,
        'lat': position.latitude,
        'lng': position.longitude,
        'severity': severity,
        'status': confirmed ? 'confirmed' : 'unconfirmed',
        'report_count': detectionCount,
        'confidence': confidence,
        'updated_at': isoWithOffset(lastDetected),
        'vehicles': vehicles.map((v) => v.code).toList(),
        'source': source.code,
        'description': description,
        'photo_url': photoUrl,
      };
}

/// 사용자가 앱에서 보내는 제보 한 건
class HazardReport {
  HazardReport({
    required this.type,
    required this.position,
    required this.vehicle,
    this.description,
    this.photoPath,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final HazardType type;
  final LatLng position;
  final VehicleType vehicle;
  final String? description;
  final String? photoPath;

  /// 제보한 시각 (네트워크가 끊겨 나중에 보내도 원래 시각을 보낸다)
  final DateTime createdAt;

  HazardReport withoutPhoto() => HazardReport(
        type: type,
        position: position,
        vehicle: vehicle,
        description: description,
        createdAt: createdAt,
      );

  /// 재전송 대기열 저장용
  Map<String, dynamic> toJson() => {
        'type': type.code,
        'lat': position.latitude,
        'lng': position.longitude,
        'vehicle': vehicle.code,
        'description': description,
        'photo_path': photoPath,
        'timestamp': isoWithOffset(createdAt),
      };

  factory HazardReport.fromJson(Map<String, dynamic> j) => HazardReport(
        type: HazardType.fromCode(j['type'] as String?),
        position: LatLng((j['lat'] as num).toDouble(), (j['lng'] as num).toDouble()),
        vehicle: VehicleType.fromCode(j['vehicle'] as String?),
        description: j['description'] as String?,
        photoPath: j['photo_path'] as String?,
        createdAt: DateTime.tryParse('${j['timestamp']}')?.toLocal(),
      );
}

/// 계획서 9장 시간 형식: 2026-11-20T14:03:11+09:00 (폰의 시간대를 붙인다)
String isoWithOffset(DateTime t) {
  final local = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  final off = local.timeZoneOffset;
  final sign = off.isNegative ? '-' : '+';
  final oh = two(off.inHours.abs());
  final om = two(off.inMinutes.abs() % 60);
  return '${local.year.toString().padLeft(4, '0')}-${two(local.month)}-${two(local.day)}'
      'T${two(local.hour)}:${two(local.minute)}:${two(local.second)}$sign$oh:$om';
}
