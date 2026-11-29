import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:road_hazard_app/core/models/hazard.dart';

/// 보내지 못한 제보를 폰에 저장해 두고 나중에 다시 보내는 대기열.
/// (주행 중 핫스팟이 끊겨도 제보가 사라지지 않게)
class ReportQueue {
  ReportQueue._(this._prefs) {
    final raw = _prefs.getStringList(_key) ?? const [];
    for (final s in raw) {
      try {
        _items.add(HazardReport.fromJson(jsonDecode(s) as Map<String, dynamic>));
      } catch (_) {
        // 깨진 항목은 버린다
      }
    }
  }

  static const _key = 'pendingReports';
  static const maxItems = 50;

  final SharedPreferences _prefs;
  final List<HazardReport> _items = [];

  static Future<ReportQueue> load() async => ReportQueue._(await SharedPreferences.getInstance());

  List<HazardReport> get items => List.unmodifiable(_items);
  int get length => _items.length;
  bool get isEmpty => _items.isEmpty;

  Future<void> add(HazardReport r) async {
    _items.add(r);
    while (_items.length > maxItems) {
      _items.removeAt(0);
    }
    await _save();
  }

  Future<void> remove(HazardReport r) async {
    _items.remove(r);
    await _save();
  }

  Future<void> clear() async {
    _items.clear();
    await _save();
  }

  Future<void> _save() =>
      _prefs.setStringList(_key, [for (final r in _items) jsonEncode(r.toJson())]);
}
