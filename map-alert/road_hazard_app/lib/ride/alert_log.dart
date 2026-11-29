import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:road_hazard_app/core/models/hazard.dart';
import 'alert_engine.dart';

/// 알림 한 번의 기록. 15주차 "알림 성공률·오알림" 계산에 쓴다.
class AlertRecord {
  AlertRecord({
    required this.time,
    required this.rideId,
    required this.rideMode,
    required this.hazardId,
    required this.hazardType,
    required this.level,
    required this.distanceM,
    required this.speedMps,
    this.stillThere,
  });

  final DateTime time;

  /// 같은 주행에서 나온 알림끼리 묶는 값 (주행 시작 시각)
  final String rideId;

  /// simulation / replay / live
  final String rideMode;
  final String hazardId;
  final HazardType hazardType;
  final AlertLevel level;
  final double distanceM;
  final double speedMps;

  /// 주행 후 응답: true = 실제로 있었음(맞은 알림), false = 없었음(오알림), null = 응답 안 함
  bool? stillThere;

  Map<String, dynamic> toJson() => {
        'time': time.toIso8601String(),
        'ride': rideId,
        'mode': rideMode,
        'hazard': hazardId,
        'type': hazardType.code,
        'level': level.name,
        'dist': distanceM,
        'speed': speedMps,
        'still': stillThere,
      };

  factory AlertRecord.fromJson(Map<String, dynamic> j) => AlertRecord(
        time: DateTime.parse(j['time'] as String),
        rideId: j['ride'] as String,
        rideMode: j['mode'] as String? ?? 'live',
        hazardId: j['hazard'] as String,
        hazardType: HazardType.fromCode(j['type'] as String?),
        level: j['level'] == 'imminent' ? AlertLevel.imminent : AlertLevel.ahead,
        distanceM: (j['dist'] as num).toDouble(),
        speedMps: (j['speed'] as num).toDouble(),
        stillThere: j['still'] as bool?,
      );
}

/// 알림 통계 (계획서 15주차 평가 지표)
class AlertStats {
  const AlertStats({required this.total, required this.answered, required this.correct, required this.rides});

  final int total;
  final int answered;

  /// "아직 있어요"로 응답된 알림 = 맞은 알림
  final int correct;
  final int rides;

  int get falseAlarms => answered - correct;

  /// 응답한 것 중 맞은 비율 (응답이 없으면 null)
  double? get precision => answered == 0 ? null : correct / answered;
}

/// 알림 기록 저장소. 폰에 최근 500건까지 저장.
class AlertLog extends ChangeNotifier {
  AlertLog._(this._prefs) {
    for (final s in _prefs.getStringList(_key) ?? const <String>[]) {
      try {
        _records.add(AlertRecord.fromJson(jsonDecode(s) as Map<String, dynamic>));
      } catch (_) {}
    }
  }

  static const _key = 'alertLog';
  static const maxRecords = 500;

  final SharedPreferences _prefs;
  final List<AlertRecord> _records = [];

  static Future<AlertLog> load() async => AlertLog._(await SharedPreferences.getInstance());

  /// 최신 것이 앞
  List<AlertRecord> get records => _records.reversed.toList();

  void add(AlertRecord r) {
    _records.add(r);
    while (_records.length > maxRecords) {
      _records.removeAt(0);
    }
    _save();
  }

  /// 한 주행에서 같은 지점의 알림들(예고+경고)에 응답을 한꺼번에 기록
  void answer(String rideId, String hazardId, bool stillThere) {
    for (final r in _records) {
      if (r.rideId == rideId && r.hazardId == hazardId) r.stillThere = stillThere;
    }
    _save();
  }

  void clear() {
    _records.clear();
    _save();
  }

  /// 주행·지점 단위로 센다 (예고와 경고가 둘 다 울려도 1건)
  AlertStats stats({String? mode}) {
    final byKey = <String, AlertRecord>{};
    for (final r in _records) {
      if (mode != null && r.rideMode != mode) continue;
      byKey.putIfAbsent('${r.rideId}/${r.hazardId}', () => r);
    }
    final list = byKey.values;
    final answered = list.where((r) => r.stillThere != null).length;
    final correct = list.where((r) => r.stillThere == true).length;
    final rides = list.map((r) => r.rideId).toSet().length;
    return AlertStats(total: list.length, answered: answered, correct: correct, rides: rides);
  }

  /// 엑셀에 붙여 넣을 수 있는 CSV
  String toCsv() {
    final b = StringBuffer('time,ride,mode,hazard_id,type,level,distance_m,speed_kmh,still_there\n');
    for (final r in _records) {
      b.writeln([
        isoWithOffset(r.time),
        r.rideId,
        r.rideMode,
        r.hazardId,
        r.hazardType.code,
        r.level.name,
        r.distanceM.toStringAsFixed(1),
        (r.speedMps * 3.6).toStringAsFixed(1),
        r.stillThere == null ? '' : (r.stillThere! ? 'yes' : 'no'),
      ].join(','));
    }
    return b.toString();
  }

  void _save() {
    _prefs.setStringList(_key, [for (final r in _records) jsonEncode(r.toJson())]);
    notifyListeners();
  }
}
