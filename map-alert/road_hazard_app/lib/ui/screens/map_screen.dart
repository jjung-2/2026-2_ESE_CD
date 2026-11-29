import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'package:road_hazard_app/app.dart';
import 'package:road_hazard_app/core/config.dart';
import 'package:road_hazard_app/core/models/hazard.dart';
import 'package:road_hazard_app/data/hazard_repository.dart';
import 'package:road_hazard_app/ride/alert_engine.dart';
import 'package:road_hazard_app/ride/ride_controller.dart';
import 'package:road_hazard_app/ride/ride_track.dart';
import 'package:road_hazard_app/ui/map/campus.dart';
import 'package:road_hazard_app/ui/map/campus_zones.dart';
import 'package:road_hazard_app/ui/map/cluster.dart';
import 'package:road_hazard_app/ui/map/risk.dart';
import 'package:road_hazard_app/ui/widgets/hazard_marker.dart';
import 'package:road_hazard_app/ui/widgets/hazard_sheet.dart';
import 'package:road_hazard_app/ui/widgets/legend_dialog.dart';
import 'alert_log_screen.dart';
import 'report_screen.dart';
import 'settings_screen.dart';

/// 메인 지도 화면 (평소 지도 + 주행 모드)
class MapScreen extends StatefulWidget {
  const MapScreen({super.key, required this.services});

  final AppServices services;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _map = MapController();
  bool _mapReady = false;

  HazardRepository get _repo => widget.services.repo;
  RideController get _ride => widget.services.ride;

  // 필터
  final Set<HazardType> _types = HazardType.values.toSet();
  VehicleType? _vehicle; // null = 전체
  bool _onlyConfirmed = false;

  double _zoom = AppConfig.initialZoom;
  bool _northUp = false;
  bool _follow = true;
  LatLng? _me;

  // 지도 이동 범위 = 실제 캠퍼스 경계선 + 80m 여유 (ui/map/campus.dart)
  static final _campus = campusBounds;

  @override
  void initState() {
    super.initState();
    _ride.addListener(_onRideChanged);
    _repo.refresh(AppConfig.initialCenter);
    _repo.startAutoRefresh(
        () => _ride.rider?.position ?? (_mapReady ? _map.camera.center : AppConfig.initialCenter));
  }

  @override
  void dispose() {
    _ride.removeListener(_onRideChanged);
    _repo.stopAutoRefresh();
    super.dispose();
  }

  // ───────── 주행 ─────────

  void _onRideChanged() {
    final r = _ride.rider;
    if (_ride.riding && _follow && r != null && _mapReady) {
      _map.move(r.position, _map.camera.zoom);
    }
    final finished = _ride.takeFinished();
    if (finished != null) _askFeedback(finished);
  }

  Future<void> _openRideMenu() async {
    final assets = await RideTrack.listAssets().catchError((_) => <String>[]);
    if (!mounted) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (_) => _RideMenu(trackAssets: assets),
    );
    if (choice == null || !mounted) return;

    setState(() => _follow = true);
    if (choice == 'sim') {
      _ride.startSimulation();
      _moveTo(_ride.rider?.position, 17);
    } else if (choice == 'live') {
      final problem = await _ride.startLive();
      if (problem != null) _snack(problem);
    } else {
      try {
        final track = await RideTrack.loadAsset(choice);
        _ride.startReplay(track);
        _moveTo(_ride.rider?.position, 17);
      } catch (e) {
        _snack('주행 기록을 읽지 못했어요: $e');
      }
    }
  }

  void _stopRide() {
    final alerted = _ride.stop();
    _askFeedback(alerted);
  }

  /// 주행 후 "알림 울린 곳이 실제로 있었나요?" → 알림 성공률·오알림 통계가 된다
  void _askFeedback(List<Hazard> alerted) {
    if (alerted.isEmpty || !mounted) return;
    final rideId = _ride.rideId;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => RideFeedbackSheet(
        hazards: alerted,
        onVote: (h, still) async {
          try {
            await _ride.answer(rideId, h, still);
          } catch (e) {
            _snack('$e');
          }
        },
      ),
    );
  }

  // ───────── 위치·지도 조작 ─────────

  void _moveTo(LatLng? p, [double? zoom]) {
    if (p == null || !_mapReady) return;
    _map.move(p, zoom ?? _map.camera.zoom);
    if (zoom != null) setState(() => _zoom = zoom);
  }

  Future<void> _goToMyLocation() async {
    if (_ride.riding) {
      setState(() => _follow = true);
      _moveTo(_ride.rider?.position);
      return;
    }
    final problem = await RideController.checkLocationPermission();
    if (problem != null) {
      _snack(problem);
      return;
    }
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      final pos = LatLng(p.latitude, p.longitude);
      if (!mounted) return;
      setState(() => _me = pos);
      if (!_campus.contains(pos)) {
        _snack('지금 위치가 캠퍼스 지도 범위 밖이에요.');
        return;
      }
      _moveTo(pos, 17);
    } catch (_) {
      _snack('현재 위치를 찾지 못했어요.');
    }
  }

  void _toggleNorthUp() {
    final northUp = !_northUp;
    _map.rotate(northUp ? 0 : AppConfig.campusRotationDeg);
    setState(() => _northUp = northUp);
  }

  void _zoomBy(double delta) {
    final z = (_map.camera.zoom + delta).clamp(AppConfig.minZoom, AppConfig.maxZoom).toDouble();
    _map.move(_map.camera.center, z);
    setState(() => _zoom = z);
  }

  // ───────── 제보·확인 ─────────

  Future<void> _openReport([LatLng? at]) async {
    final pos = at ?? _ride.rider?.position ?? _me ?? _map.camera.center;
    final result = await Navigator.of(context).push<SubmitResult>(
      MaterialPageRoute(builder: (_) => ReportScreen(repo: _repo, position: pos)),
    );
    if (result == null) return;
    _snack(switch (result.outcome) {
      SubmitOutcome.created => '제보가 등록됐어요. 다른 사람이 확인하면 확정돼요.',
      SubmitOutcome.merged => '근처에 같은 위험이 있어서 하나로 합쳤어요.',
      SubmitOutcome.accepted => '제보를 보냈어요. 서버가 정리하면 지도에 나타나요.',
      SubmitOutcome.queued => '지금은 서버에 연결이 안 돼서 폰에 저장했어요. 연결되면 자동으로 보내요.',
    });
  }

  void _openHazard(Hazard h) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => HazardSheet(
        hazard: h,
        serverUrl: _repo.usingMock ? null : _repo.serverUrl,
        onVote: (still) => _vote(h, still),
      ),
    );
  }

  Future<void> _vote(Hazard h, bool stillThere) async {
    try {
      await _repo.vote(h, stillThere);
      _snack(stillThere ? '확인해 줘서 고마워요.' : '없어졌다고 기록했어요.');
    } catch (e) {
      _snack('응답을 보내지 못했어요. $e');
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  void _open(Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  // ───────── 지도에 그릴 것 ─────────

  List<Hazard> get _visible => _repo.hazards.where((h) {
        if (!_types.contains(h.type)) return false;
        if (_vehicle != null && !h.vehicles.contains(_vehicle)) return false;
        if (_onlyConfirmed && !h.confirmed) return false;
        return true;
      }).toList();

  bool get _clustered => _zoom < AppConfig.clusterBelowZoom;
  bool get _gridOn => _zoom < AppConfig.gridBelowZoom;

  /// 줌 18 미만: 캠퍼스를 넓이가 같은 12구역(경계선 모양대로)으로 나눠 위험도 색을 칠함.
  /// 구역 사이는 흰 선으로 갈라 타일처럼 보이게. 위험 없는 구역은 아주 옅은 흰색.
  /// 캠퍼스에서 먼 지점만 예전처럼 사각형 칸.
  List<Polygon> _areaPolygons(List<HazardCluster> cells) {
    final byZone = {for (final c in cells) if (c.shapes != null) c.center: c};
    return [
      for (final z in campusZones)
        for (final piece in z.pieces)
          Polygon(
            points: piece,
            color: byZone[z.center]?.areaLevel.color.withValues(alpha: 0.30) ??
                Colors.white.withValues(alpha: 0.12),
            borderColor: Colors.white,
            borderStrokeWidth: 2,
          ),
      for (final c in cells)
        if (c.shapes == null)
          Polygon(
            points: c.corners,
            color: c.areaLevel.color.withValues(alpha: 0.30),
            borderColor: Colors.white,
            borderStrokeWidth: 2,
          ),
    ];
  }

  List<HazardCluster> _zoneCells(List<Hazard> visible) {
    final g = groupByZone(visible);
    return [
      ...g.zones,
      ...clusterHazards(g.outside, _zoom, refLat: AppConfig.initialCenter.latitude),
    ];
  }

  List<Marker> _hazardMarkers(List<Hazard> visible, List<HazardCluster> cells) {
    final highlighted = _ride.activeAlert?.hazard.id;
    if (!_clustered) {
      return [
        for (final h in visible)
          Marker(
            point: h.position,
            width: 40,
            height: 40,
            child: GestureDetector(
              onTap: () => _openHazard(h),
              child: HazardMarkerIcon(hazard: h, highlighted: highlighted == h.id),
            ),
          ),
      ];
    }
    return [
      for (final c in cells)
        Marker(
          point: c.center,
          width: ClusterMarker.sizeFor(c.count),
          height: ClusterMarker.sizeFor(c.count),
          child: GestureDetector(
            onTap: () => c.count == 1
                ? _openHazard(c.hazards.first)
                : _moveTo(c.center, math.min(_zoom + 2, AppConfig.clusterBelowZoom + 0.5)),
            child: ClusterMarker(cluster: c),
          ),
        ),
    ];
  }

  // ───────── 화면 ─────────

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_repo, _ride, widget.services.settings]),
      builder: (context, _) => _buildScaffold(context),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    final visible = _visible;
    final cells = _gridOn ? _zoneCells(visible) : const <HazardCluster>[];
    final scheme = Theme.of(context).colorScheme;
    final riding = _ride.riding;
    final rider = _ride.rider;
    final riderPos = rider?.position ?? _me;
    final alert = _ride.activeAlert;

    return Scaffold(
      appBar: riding
          ? null
          : AppBar(
              title: const Text('노면 위험 지도'),
              actions: [
                IconButton(
                  tooltip: '새로고침',
                  onPressed: _repo.loading ? null : () => _repo.refresh(_map.camera.center),
                  icon: const Icon(Icons.refresh),
                ),
                IconButton(
                  tooltip: '알림 기록',
                  onPressed: () => _open(AlertLogScreen(services: widget.services)),
                  icon: const Icon(Icons.history),
                ),
                IconButton(
                  tooltip: '설정',
                  onPressed: () => _open(SettingsScreen(services: widget.services)),
                  icon: const Icon(Icons.settings_outlined),
                ),
                IconButton(
                  tooltip: '지도 보는 법',
                  onPressed: () => showLegendDialog(context),
                  icon: const Icon(Icons.info_outline),
                ),
              ],
            ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: AppConfig.initialCenter,
              initialZoom: AppConfig.initialZoom,
              initialRotation: AppConfig.campusRotationDeg,
              minZoom: AppConfig.minZoom,
              maxZoom: AppConfig.maxZoom,
              // 캠퍼스 + 주변 테두리 밖으로는 못 나가게
              cameraConstraint: CameraConstraint.containCenter(bounds: _campus),
              // 두 손가락 회전은 막음 (방향은 버튼으로만 바꿈)
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onMapReady: () => _mapReady = true,
              onLongPress: (_, point) => _openReport(point),
              onPositionChanged: (camera, hasGesture) {
                final stopFollow = hasGesture && _follow && riding;
                // 줌이 정수 단위로 바뀔 때만 다시 그림 (구역 다시 계산)
                final zoomChanged = camera.zoom.floor() != _zoom.floor();
                if (stopFollow || zoomChanged) {
                  setState(() {
                    if (stopFollow) _follow = false;
                    _zoom = camera.zoom;
                  });
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: AppConfig.userAgentPackageName,
              ),
              // 캠퍼스 밖은 살짝 어둡게
              PolygonLayer(
                polygons: [
                  Polygon(
                    points: campusMaskOuter,
                    holePointsList: campusOutlines,
                    color: Colors.black.withValues(alpha: 0.22),
                  ),
                ],
              ),
              if (_gridOn) PolygonLayer(polygons: _areaPolygons(cells)),
              // 캠퍼스 경계선은 구역 위에 한 번 더 진하게
              PolygonLayer(
                polygons: [
                  for (final ring in campusOutlines)
                    Polygon(
                      points: ring,
                      color: Colors.transparent,
                      borderColor: scheme.primary,
                      borderStrokeWidth: 3,
                    ),
                ],
              ),
              if (_ride.path.length >= 2)
                PolylineLayer(
                  polylines: [
                    Polyline(points: _ride.path, strokeWidth: 5, color: scheme.primary.withValues(alpha: 0.35)),
                  ],
                ),
              MarkerLayer(rotate: true, markers: _hazardMarkers(visible, cells)),
              if (riderPos != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: riderPos,
                      width: 40,
                      height: 40,
                      child: RiderMarker(headingDeg: rider?.headingDeg),
                    ),
                  ],
                ),
              SimpleAttributionWidget(source: const Text('OpenStreetMap contributors')),
            ],
          ),

          // 위쪽: 평소엔 필터, 주행 중엔 주행 정보
          Positioned(
            top: 8,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: riding
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: _RideHud(ride: _ride, onStop: _stopRide),
                    )
                  : _FilterBar(
                      types: _types,
                      vehicle: _vehicle,
                      onlyConfirmed: _onlyConfirmed,
                      onToggleType: (t) => setState(() => _types.contains(t) ? _types.remove(t) : _types.add(t)),
                      onVehicle: (v) => setState(() => _vehicle = v),
                      onOnlyConfirmed: (b) => setState(() => _onlyConfirmed = b),
                    ),
            ),
          ),

          // 확대·축소·방향 버튼
          Positioned(
            top: riding ? 150 : 60,
            right: 12,
            child: SafeArea(
              child: _ZoomButtons(
                northUp: _northUp,
                onZoomIn: () => _zoomBy(1),
                onZoomOut: () => _zoomBy(-1),
                onToggleNorth: _toggleNorthUp,
              ),
            ),
          ),

          // 알림 배너
          if (alert != null)
            Positioned(
              top: riding ? 150 : 60,
              left: 12,
              right: 64,
              child: SafeArea(child: _AlertBanner(alert: alert)),
            ),

          // 아래쪽 상태 표시
          Positioned(
            left: 12,
            bottom: 16,
            right: 120,
            child: SafeArea(
              top: false,
              child: _StatusPill(repo: _repo, visibleCount: visible.length, clustered: _clustered, riding: riding),
            ),
          ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.small(
            heroTag: 'me',
            tooltip: '내 위치',
            onPressed: _goToMyLocation,
            child: Icon(_follow && riding ? Icons.gps_fixed : Icons.my_location),
          ),
          const SizedBox(height: 10),
          if (!riding) ...[
            FloatingActionButton.small(
              heroTag: 'ride',
              tooltip: '주행 시작',
              onPressed: _openRideMenu,
              child: const Icon(Icons.pedal_bike),
            ),
            const SizedBox(height: 12),
          ],
          FloatingActionButton.extended(
            heroTag: 'report',
            onPressed: () => _openReport(),
            icon: const Icon(Icons.add_location_alt),
            label: Text(riding ? '여기 제보' : '제보'),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── 작은 위젯들 ─────────────────────────

class _RideMenu extends StatelessWidget {
  const _RideMenu({required this.trackAssets});

  final List<String> trackAssets;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 12),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('주행 시작', style: text.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
          ),
          ListTile(
            leading: const Icon(Icons.pedal_bike),
            title: const Text('실제 주행 (폰 GPS)'),
            subtitle: const Text('폰을 거치대에 달고 달리면 앞의 위험을 알려 줘요'),
            onTap: () => Navigator.pop(context, 'live'),
          ),
          ListTile(
            leading: const Icon(Icons.play_circle_outline),
            title: const Text('시뮬레이션'),
            subtitle: Text('예시 경로를 ${(AppConfig.simSpeedMps * 3.6).round()}km/h로 '
                '${AppConfig.simTimeScale.round()}배속 주행'),
            onTap: () => Navigator.pop(context, 'sim'),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
            child: Text('주행 기록 재생', style: text.titleSmall),
          ),
          if (trackAssets.isEmpty)
            const ListTile(
              dense: true,
              title: Text('assets/rides/ 에 CSV 기록을 넣으면 여기 나와요'),
            ),
          for (final a in trackAssets)
            ListTile(
              leading: const Icon(Icons.route),
              title: Text(a.split('/').last),
              onTap: () => Navigator.pop(context, a),
            ),
        ],
      ),
    );
  }
}

/// 주행 중 위쪽 정보 (모드·속도·거리·알림 수·정지)
class _RideHud extends StatelessWidget {
  const _RideHud({required this.ride, required this.onStop});

  final RideController ride;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final r = ride.rider;
    final kmh = r == null ? 0 : (r.speedMps * 3.6).round();
    final text = Theme.of(context).textTheme;
    final showProgress = ride.mode != RideMode.live;
    Widget stat(String value, String label) => Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(value, style: text.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
              Text(label, style: text.bodySmall?.copyWith(color: Colors.black54)),
            ],
          ),
        );
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(14),
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(ride.mode == RideMode.live ? Icons.gps_fixed : Icons.play_circle_outline, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    ride.trackName == null ? ride.mode.label : '${ride.mode.label} · ${ride.trackName}',
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall,
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: onStop,
                  icon: const Icon(Icons.stop),
                  label: const Text('끝내기'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(children: [
              stat('$kmh', 'km/h'),
              stat((ride.distanceM / 1000).toStringAsFixed(2), 'km'),
              stat('${ride.alertCount}', '알림'),
            ]),
            if (showProgress) ...[
              const SizedBox(height: 6),
              LinearProgressIndicator(value: ride.progress, borderRadius: BorderRadius.circular(4)),
            ],
          ],
        ),
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.types,
    required this.vehicle,
    required this.onlyConfirmed,
    required this.onToggleType,
    required this.onVehicle,
    required this.onOnlyConfirmed,
  });

  final Set<HazardType> types;
  final VehicleType? vehicle;
  final bool onlyConfirmed;
  final void Function(HazardType) onToggleType;
  final void Function(VehicleType?) onVehicle;
  final void Function(bool) onOnlyConfirmed;

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[
      FilterChip(label: const Text('확정만'), selected: onlyConfirmed, onSelected: onOnlyConfirmed),
      const _Divider(),
      ChoiceChip(label: const Text('전체'), selected: vehicle == null, onSelected: (_) => onVehicle(null)),
      for (final v in VehicleType.values)
        ChoiceChip(label: Text(v.label), selected: vehicle == v, onSelected: (_) => onVehicle(v)),
      const _Divider(),
      for (final t in HazardType.values)
        FilterChip(
          avatar: Icon(t.icon, size: 16),
          label: Text(t.label),
          selected: types.contains(t),
          showCheckmark: false,
          onSelected: (_) => onToggleType(t),
        ),
    ];

    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        chipTheme: theme.chipTheme.copyWith(
          backgroundColor: theme.colorScheme.surface,
          elevation: 2,
          shadowColor: Colors.black26,
        ),
      ),
      child: SizedBox(
        height: 44,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          itemCount: chips.length,
          separatorBuilder: (_, __) => const SizedBox(width: 6),
          itemBuilder: (_, i) => chips[i],
        ),
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) =>
      const Center(child: SizedBox(height: 24, child: VerticalDivider(width: 8, thickness: 1)));
}

class _AlertBanner extends StatelessWidget {
  const _AlertBanner({required this.alert});

  final HazardAlert alert;

  @override
  Widget build(BuildContext context) {
    final imminent = alert.level == AlertLevel.imminent;
    final color = imminent ? HazardColors.imminent : HazardColors.ahead;
    final label = alert.hazard.type.label;
    return Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(12),
      color: color,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(alert.hazard.type.icon, color: Colors.white, size: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    imminent ? '곧 $label! 속도를 줄이세요' : '약 ${alert.distanceM.round()}m 앞 $label',
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    '위험도 ${RiskScore.level(alert.hazard).label} · '
                    '${alert.hazard.confirmed ? '확정' : '미확인'} 지점 · ${alert.hazard.source.label}',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.repo, required this.visibleCount, required this.clustered, required this.riding});

  final HazardRepository repo;
  final int visibleCount;
  final bool clustered;
  final bool riding;

  @override
  Widget build(BuildContext context) {
    final offline = repo.offline;
    final pending = repo.pendingReports;
    final parts = <String>[];
    if (offline) {
      final at = repo.lastUpdated;
      parts.add(at == null ? '서버 연결 안 됨' : '서버 연결 안 됨 · ${timeAgo(at)} 정보');
    } else if (clustered && !riding) {
      parts.add('위험 지점 $visibleCount곳 · 확대하면 하나씩 보여요');
    } else {
      parts.add('위험 지점 $visibleCount곳${repo.usingMock ? ' (예시 데이터)' : ''}');
    }
    if (pending > 0) parts.add('보낼 제보 $pending건');

    return Align(
      alignment: Alignment.centerLeft,
      child: Material(
        elevation: 3,
        borderRadius: BorderRadius.circular(20),
        color: offline ? const Color(0xFFFFEBEE) : Theme.of(context).colorScheme.surface,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          // 연결이 끊겼을 때 누르면 이유를 보여 줌
          onTap: offline
              ? () => ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(content: Text(repo.error ?? '')))
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (repo.loading) ...[
                  const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 8),
                ] else if (offline) ...[
                  const Icon(Icons.cloud_off, size: 16, color: HazardColors.imminent),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    parts.join(' · '),
                    style: TextStyle(color: offline ? HazardColors.imminent : null),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ZoomButtons extends StatelessWidget {
  const _ZoomButtons({
    required this.northUp,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onToggleNorth,
  });

  final bool northUp;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onToggleNorth;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(10),
      color: Theme.of(context).colorScheme.surface,
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(tooltip: '확대', onPressed: onZoomIn, icon: const Icon(Icons.add)),
          const SizedBox(width: 32, child: Divider(height: 1)),
          IconButton(tooltip: '축소', onPressed: onZoomOut, icon: const Icon(Icons.remove)),
          const SizedBox(width: 32, child: Divider(height: 1)),
          IconButton(
            tooltip: northUp ? '캠퍼스 방향으로 보기' : '북쪽 위로 보기',
            onPressed: onToggleNorth,
            icon: northUp ? const Icon(Icons.school_outlined) : const Icon(Icons.explore_outlined),
          ),
        ],
      ),
    );
  }
}
