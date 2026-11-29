import 'package:flutter_test/flutter_test.dart';
import 'package:road_hazard_app/core/models/hazard.dart';
import 'package:road_hazard_app/ride/alert_engine.dart';
import 'package:road_hazard_app/ride/alert_log.dart';
import 'package:shared_preferences/shared_preferences.dart';

AlertRecord _rec(String ride, String hazard, AlertLevel level, {String mode = 'live'}) => AlertRecord(
      time: DateTime(2026, 11, 20, 14),
      rideId: ride,
      rideMode: mode,
      hazardId: hazard,
      hazardType: HazardType.pothole,
      level: level,
      distanceM: 80,
      speedMps: 5,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('예고+경고가 둘 다 울려도 지점 1건으로 셈, 응답으로 정확도 계산', () async {
    final log = await AlertLog.load();
    log.add(_rec('r1', 'h1', AlertLevel.ahead));
    log.add(_rec('r1', 'h1', AlertLevel.imminent));
    log.add(_rec('r1', 'h2', AlertLevel.ahead));
    log.add(_rec('r2', 'h1', AlertLevel.ahead));
    log.answer('r1', 'h1', true);
    log.answer('r1', 'h2', false);

    final s = log.stats();
    expect(s.rides, 2);
    expect(s.total, 3);
    expect(s.answered, 2);
    expect(s.correct, 1);
    expect(s.falseAlarms, 1);
    expect(s.precision, 0.5);
  });

  test('모드별로 나눠 보기', () async {
    final log = await AlertLog.load();
    log.add(_rec('r1', 'h1', AlertLevel.ahead, mode: 'simulation'));
    log.add(_rec('r2', 'h1', AlertLevel.ahead, mode: 'live'));
    expect(log.stats(mode: 'live').total, 1);
    expect(log.stats().total, 2);
  });

  test('폰에 저장됐다가 다시 열어도 남아 있음, CSV 내보내기', () async {
    final log = await AlertLog.load();
    log.add(_rec('r1', 'h1', AlertLevel.ahead));
    log.answer('r1', 'h1', false);
    await Future<void>.delayed(Duration.zero);
    final again = await AlertLog.load();
    expect(again.records, hasLength(1));
    expect(again.records.first.stillThere, isFalse);
    expect(again.toCsv().split('\n')[1], endsWith(',no'));
  });
}
