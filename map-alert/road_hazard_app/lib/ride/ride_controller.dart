import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'package:road_hazard_app/core/config.dart';
import 'package:road_hazard_app/core/models/hazard.dart';
import 'package:road_hazard_app/core/settings.dart';
import 'package:road_hazard_app/data/hazard_repository.dart';
import 'package:road_hazard_app/data/mock_data.dart';
import 'alert_engine.dart';
import 'alert_log.dart';
import 'alert_notifier.dart';
import 'ride_simulator.dart';
import 'ride_track.dart';

enum RideMode {
  none('', ''),
  simulation('simulation', '시뮬레이션'),
  replay('replay', '기록 재생'),
  live('live', '실제 주행');

  const RideMode(this.code, this.label);
  final String code;
  final String label;
}

/// 주행 모드 전체를 맡는 곳: 위치 받기 → 알림 판단 → 소리·진동 → 기록.
/// 화면(map_screen)은 이 상태를 그리기만 한다.
class RideController extends ChangeNotifier {
  RideController({required this.repo, required this.settings, required this.log, required this.notifier});

  final HazardRepository repo;
  final AppSettings settings;
  final AlertLog log;
  final AlertNotifier notifier;

  static final Distance _dist = Distance();

  RideMode _mode = RideMode.none;
  RiderState? _rider;
  HazardAlert? _activeAlert;
  String _rideId = '';
  String? _trackName;
  List<LatLng> _path = const [];
  double _progress = 0;
  int _alertCount = 0;
  final List<Hazard> _alerted = [];
  DateTime? _startedAt;
  double _distanceM = 0;

  AlertEngine _engine = AlertEngine();
  Timer? _tick;
  Timer? _bannerTimer;
  StreamSubscription<Position>? _gps;
  LatLng? _lastFetchPos;

  RideMode get mode => _mode;
  bool get riding => _mode != RideMode.none;
  RiderState? get rider => _rider;
  HazardAlert? get activeAlert => _activeAlert;
  String get rideId => _rideId;
  String? get trackName => _trackName;

  /// 시뮬레이션·재생 경로 (지도에 옅게 그림)
  List<LatLng> get path => _path;

  /// 시뮬레이션·재생 진행률 0~1
  double get progress => _progress;
  int get alertCount => _alertCount;
  Duration get elapsed => _startedAt == null ? Duration.zero : DateTime.now().difference(_startedAt!);
  double get distanceM => _distanceM;

  // ───────── 시작 ─────────

  void startSimulation() {
    final sim = RideSimulator(route: demoRoute, speedMps: AppConfig.simSpeedMps);
    _begin(RideMode.simulation, path: demoRoute, trackName: '예시 경로 (캠퍼스 한 바퀴)');
    var clock = DateTime.now();
    _update(sim.state, clock);
    _tick = Timer.periodic(_simTick, (_) {
      clock = clock.add(const Duration(seconds: 1));
      final s = sim.advance(1.0);
      _progress = sim.totalM == 0 ? 1.0 : sim.traveledM / sim.totalM;
      _update(s, clock);
      if (sim.finished) _finishAuto();
    });
  }

  /// 실제로 달린 CSV 기록을 다시 재생 (같은 기록으로 알림 값을 바꿔 가며 비교할 때)
  void startReplay(RideTrack track) {
    _begin(RideMode.replay, path: track.path, trackName: track.name);
    var elapsed = Duration.zero;
    final total = track.duration;
    final start = DateTime.now();
    _update(track.stateAt(Duration.zero), start);
    _tick = Timer.periodic(_simTick, (_) {
      elapsed += const Duration(seconds: 1);
      final done = elapsed >= total;
      final s = track.stateAt(done ? total : elapsed);
      _progress = total.inMilliseconds == 0
          ? 1.0
          : (elapsed.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0).toDouble();
      _update(s, start.add(elapsed));
      if (done) _finishAuto();
    });
  }

  /// 폰 GPS로 실제 주행. 문제가 있으면 이유 문구를 돌려준다.
  Future<String?> startLive() async {
    final problem = await checkLocationPermission();
    if (problem != null) return problem;
    _begin(RideMode.live, path: const [], trackName: null);
    _gps = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.bestForNavigation, distanceFilter: 2),
    ).listen(
      (p) {
        final pos = LatLng(p.latitude, p.longitude);
        // 거의 멈춰 있으면 GPS 방향이 엉뚱해서 직전 방향을 유지
        final heading = (p.heading >= 0 && p.speed >= 1) ? p.heading : (_rider?.headingDeg ?? 0);
        _update(RiderState(position: pos, headingDeg: heading, speedMps: p.speed < 0 ? 0 : p.speed),
            DateTime.now());
        // 300m 넘게 움직이면 그 자리 기준으로 다시 받기 (30초 자동 새로고침과 별개)
        final last = _lastFetchPos;
        if (last == null || _dist.distance(last, pos) > 300) {
          _lastFetchPos = pos;
          repo.refresh(pos);
        }
      },
      onError: (_) {},
    );
    return null;
  }

  static Future<String?> checkLocationPermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) return '폰의 위치 서비스를 켜 주세요.';
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
      return '위치 권한이 필요해요. 설정 앱에서 허용해 주세요.';
    }
    return null;
  }

  Duration get _simTick => Duration(milliseconds: (1000 / AppConfig.simTimeScale).round());

  void _begin(RideMode mode, {required List<LatLng> path, required String? trackName}) {
    _cancelSources();
    _engine = AlertEngine(
      aheadDistanceM: settings.aheadDistanceM,
      imminentSeconds: settings.imminentSeconds,
      coneHalfAngleDeg: settings.coneHalfAngleDeg,
      cooldown: Duration(seconds: (settings.cooldownMinutes * 60).round()),
    );
    _mode = mode;
    _path = path;
    _trackName = trackName;
    _rider = null;
    _activeAlert = null;
    _progress = 0;
    _alertCount = 0;
    _alerted.clear();
    _startedAt = DateTime.now();
    _rideId = isoWithOffset(_startedAt!);
    _distanceM = 0;
    _lastFetchPos = null;
    WakelockPlus.enable().catchError((_) {}); // 주행 중 화면 꺼짐 방지
    notifyListeners();
  }

  // ───────── 위치 들어올 때마다 ─────────

  void _update(RiderState s, DateTime now) {
    final prev = _rider;
    if (prev != null) _distanceM += _dist.distance(prev.position, s.position);
    _rider = s;

    final alerts = _engine.update(s, repo.hazards, now);
    for (final a in alerts) {
      if (!_alerted.any((h) => h.id == a.hazard.id)) _alerted.add(a.hazard);
      log.add(AlertRecord(
        time: now,
        rideId: _rideId,
        rideMode: _mode.code,
        hazardId: a.hazard.id,
        hazardType: a.hazard.type,
        level: a.level,
        distanceM: a.distanceM,
        speedMps: s.speedMps,
      ));
    }
    if (alerts.isNotEmpty) {
      _alertCount += alerts.length;
      _show(alerts.first);
    }
    notifyListeners();
  }

  void _show(HazardAlert a) {
    _bannerTimer?.cancel();
    _activeAlert = a;
    notifier.notify(a);
    _bannerTimer = Timer(const Duration(seconds: 4), () {
      _activeAlert = null;
      notifyListeners();
    });
  }

  // ───────── 끝 ─────────

  /// 시뮬레이션·재생이 끝까지 가면 자동 종료. 화면이 피드백 창을 띄우도록 알려 준다.
  void _finishAuto() {
    final list = stop();
    _finishedWith = list;
    notifyListeners();
  }

  List<Hazard>? _finishedWith;

  /// 자동 종료된 주행의 알림 지점들 (화면이 한 번 가져가면 비워짐)
  List<Hazard>? takeFinished() {
    final l = _finishedWith;
    _finishedWith = null;
    return l;
  }

  /// 주행을 멈추고, 이번 주행에서 알림이 울린 지점들을 돌려준다 (주행 후 확인 질문용)
  List<Hazard> stop() {
    if (!riding) return const [];
    _cancelSources();
    final list = List<Hazard>.of(_alerted);
    _mode = RideMode.none;
    _activeAlert = null;
    _rider = null;
    _path = const [];
    WakelockPlus.disable().catchError((_) {});
    notifier.stop();
    notifyListeners();
    return list;
  }

  /// 주행 후 "아직 있어요 / 없어졌어요" 응답 → 서버 투표 + 알림 기록
  Future<void> answer(String rideId, Hazard h, bool stillThere) async {
    log.answer(rideId, h.id, stillThere);
    await repo.vote(h, stillThere);
  }

  void _cancelSources() {
    _tick?.cancel();
    _tick = null;
    _gps?.cancel();
    _gps = null;
    _bannerTimer?.cancel();
  }

  @override
  void dispose() {
    _cancelSources();
    super.dispose();
  }
}
