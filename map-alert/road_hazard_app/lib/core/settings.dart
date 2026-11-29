import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 앱 안 "설정" 화면에서 바꾸고 폰에 저장되는 값.
/// 핫스팟을 바꾸면 노트북 IP가 바뀌니까 서버 주소를 코드 수정 없이 바꿀 수 있게 했다.
class AppSettings extends ChangeNotifier {
  AppSettings._(this._prefs);

  final SharedPreferences _prefs;

  static Future<AppSettings> load() async => AppSettings._(await SharedPreferences.getInstance());

  // ── 서버 ──
  /// true: 앱 안 가짜 서버 / false: 실제 서버(FastAPI)
  bool get useMock => _prefs.getBool('useMock') ?? true;
  set useMock(bool v) => _set(() => _prefs.setBool('useMock', v));

  /// 예: http://192.168.43.10:8000 (노트북 IP). 안드로이드 에뮬레이터는 http://10.0.2.2:8000
  String get serverUrl => _prefs.getString('serverUrl') ?? 'http://192.168.0.10:8000';
  set serverUrl(String v) => _set(() => _prefs.setString('serverUrl', _normalizeUrl(v)));

  // ── 알림 (계획서 13~15주차 값, 15주차에 조정) ──
  /// 이 거리 안에 들어오면 음성 예고 (m)
  double get aheadDistanceM => _prefs.getDouble('aheadDistanceM') ?? 100;
  set aheadDistanceM(double v) => _set(() => _prefs.setDouble('aheadDistanceM', v));

  /// 도착 몇 초 전에 진동·경고음
  double get imminentSeconds => _prefs.getDouble('imminentSeconds') ?? 5;
  set imminentSeconds(double v) => _set(() => _prefs.setDouble('imminentSeconds', v));

  /// 진행 방향 ± 몇 도 안의 위험만
  double get coneHalfAngleDeg => _prefs.getDouble('coneHalfAngleDeg') ?? 45;
  set coneHalfAngleDeg(double v) => _set(() => _prefs.setDouble('coneHalfAngleDeg', v));

  /// 같은 지점 다시 알리지 않는 시간 (분)
  double get cooldownMinutes => _prefs.getDouble('cooldownMinutes') ?? 5;
  set cooldownMinutes(double v) => _set(() => _prefs.setDouble('cooldownMinutes', v));

  bool get voiceOn => _prefs.getBool('voiceOn') ?? true;
  set voiceOn(bool v) => _set(() => _prefs.setBool('voiceOn', v));

  void resetAlertValues() {
    for (final k in ['aheadDistanceM', 'imminentSeconds', 'coneHalfAngleDeg', 'cooldownMinutes']) {
      _prefs.remove(k);
    }
    notifyListeners();
  }

  void _set(Future<bool> Function() write) {
    write();
    notifyListeners();
  }

  static String _normalizeUrl(String v) {
    var s = v.trim();
    if (s.isEmpty) return s;
    if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'http://$s';
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }
}
