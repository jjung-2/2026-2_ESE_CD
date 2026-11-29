import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import 'package:road_hazard_app/core/config.dart';
import 'package:road_hazard_app/core/models/hazard.dart';
import 'package:road_hazard_app/core/settings.dart';
import 'hazard_api.dart';
import 'report_queue.dart';

/// 제보 결과
enum SubmitOutcome {
  /// 새 위험 지점으로 등록됨
  created,

  /// 근처 같은 위험과 합쳐짐 (서버 15m 규칙)
  merged,

  /// 서버가 받았지만 위험 지점을 돌려주지 않음 (서버가 묶는 중)
  accepted,

  /// 네트워크 문제로 폰에 저장, 나중에 자동으로 다시 보냄
  queued,
}

class SubmitResult {
  const SubmitResult(this.outcome, [this.hazard, this.error]);
  final SubmitOutcome outcome;
  final Hazard? hazard;
  final String? error;
}

/// 위험 지점 데이터의 단일 창구. 화면은 서버를 직접 부르지 않고 여기만 쓴다.
/// - 30초마다 자동 새로고침 (지도 가운데 또는 주행 위치 기준)
/// - 서버가 끊겨도 마지막으로 받은 목록은 그대로 보여 줌
/// - 실패한 제보는 대기열에 넣고 새로고침 때마다 다시 보냄
class HazardRepository extends ChangeNotifier {
  HazardRepository({required this.settings, required this.queue}) {
    _api = _makeApi();
    _apiKey = _currentApiKey;
    settings.addListener(_onSettingsChanged);
  }

  final AppSettings settings;
  final ReportQueue queue;
  final MockHazardApi _mock = MockHazardApi();
  late HazardApi _api;
  late String _apiKey;

  List<Hazard> _hazards = const [];
  bool _loading = false;
  String? _error;
  DateTime? _lastUpdated;
  LatLng _center = AppConfig.initialCenter;
  Timer? _timer;
  LatLng Function()? _centerOf;
  bool _flushing = false;

  List<Hazard> get hazards => _hazards;
  bool get loading => _loading;

  /// 마지막 새로고침이 실패했으면 이유, 성공했으면 null
  String? get error => _error;
  bool get offline => _error != null;
  DateTime? get lastUpdated => _lastUpdated;
  int get pendingReports => queue.length;
  bool get usingMock => settings.useMock;
  String get serverUrl => settings.serverUrl;

  String get _currentApiKey => settings.useMock ? 'mock' : settings.serverUrl;

  HazardApi _makeApi() => settings.useMock ? _mock : HttpHazardApi(settings.serverUrl);

  void _onSettingsChanged() {
    final key = _currentApiKey;
    if (key == _apiKey) return;
    _apiKey = key;
    _api = _makeApi();
    _hazards = const [];
    _error = null;
    notifyListeners();
    refresh();
  }

  /// [centerOf]가 돌려주는 위치 기준으로 30초마다 새로고침
  void startAutoRefresh(LatLng Function() centerOf) {
    _centerOf = centerOf;
    _timer?.cancel();
    _timer = Timer.periodic(AppConfig.refreshInterval, (_) => refresh());
  }

  void stopAutoRefresh() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> refresh([LatLng? center]) async {
    if (_loading) return;
    _center = center ?? _centerOf?.call() ?? _center;
    _loading = true;
    notifyListeners();
    final api = _api;
    try {
      final items = await api.fetchHazards(center: _center, radiusM: AppConfig.fetchRadiusM);
      if (!identical(api, _api)) return; // 그 사이 설정이 바뀜
      _hazards = items;
      _error = null;
      _lastUpdated = DateTime.now();
    } catch (e) {
      if (identical(api, _api)) _error = e is ApiException ? e.message : '위험 지점을 불러오지 못했어요.';
    } finally {
      _loading = false;
      notifyListeners();
    }
    if (_error == null && !queue.isEmpty) unawaited(flushQueue());
  }

  /// 제보 보내기. 실패하면 대기열에 넣고 queued를 돌려준다.
  Future<SubmitResult> submit(HazardReport r) async {
    try {
      final h = await _api.submitReport(r);
      if (h == null) {
        unawaited(refresh());
        return const SubmitResult(SubmitOutcome.accepted);
      }
      final existed = _hazards.any((x) => x.id == h.id);
      _upsert(h);
      return SubmitResult(existed || h.detectionCount > 1 ? SubmitOutcome.merged : SubmitOutcome.created, h);
    } catch (e) {
      await queue.add(r);
      notifyListeners();
      return SubmitResult(SubmitOutcome.queued, null, e is ApiException ? e.message : '$e');
    }
  }

  /// 대기 중인 제보를 다시 보낸다. 보낸 개수를 돌려줌.
  Future<int> flushQueue() async {
    if (_flushing || queue.isEmpty) return 0;
    _flushing = true;
    var sent = 0;
    try {
      for (final r in queue.items) {
        try {
          final h = await _api.submitReport(r);
          if (h != null) _upsert(h, notify: false);
          await queue.remove(r);
          sent++;
        } catch (_) {
          break; // 아직 연결 안 됨, 다음 새로고침 때 다시
        }
      }
    } finally {
      _flushing = false;
      notifyListeners();
    }
    return sent;
  }

  /// "아직 있어요(true) / 없어졌어요(false)". 실패하면 ApiException을 던진다 (화면에서 문구 표시).
  Future<void> vote(Hazard h, bool stillThere) async {
    final updated = await _api.vote(h.id, stillThere: stillThere);
    if (updated != null) _upsert(updated);
  }

  void _upsert(Hazard h, {bool notify = true}) {
    final i = _hazards.indexWhere((x) => x.id == h.id);
    _hazards = i >= 0 ? ([..._hazards]..[i] = h) : [..._hazards, h];
    if (notify) notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    settings.removeListener(_onSettingsChanged);
    super.dispose();
  }
}
