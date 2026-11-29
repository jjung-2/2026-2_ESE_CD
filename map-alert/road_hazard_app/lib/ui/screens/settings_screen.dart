import 'package:flutter/material.dart';

import 'package:road_hazard_app/app.dart';
import 'package:road_hazard_app/core/config.dart';
import 'package:road_hazard_app/data/hazard_api.dart';

/// 설정: 서버 주소(코드 수정 없이), 연결 테스트, 알림 값, 음성, 대기 중 제보
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.services});

  final AppServices services;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _url;
  bool _testing = false;
  String? _testResult;
  bool _testOk = false;

  @override
  void initState() {
    super.initState();
    _url = TextEditingController(text: widget.services.settings.serverUrl);
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _testConnection() async {
    FocusScope.of(context).unfocus();
    final s = widget.services.settings;
    s.serverUrl = _url.text;
    _url.text = s.serverUrl;
    setState(() {
      _testing = true;
      _testResult = null;
    });
    try {
      final list = await HttpHazardApi(s.serverUrl)
          .fetchHazards(center: AppConfig.initialCenter, radiusM: AppConfig.fetchRadiusM);
      _testOk = true;
      _testResult = '연결됨 · 캠퍼스 주변 위험 지점 ${list.length}곳';
    } catch (e) {
      _testOk = false;
      _testResult = '$e';
    }
    if (mounted) setState(() => _testing = false);
  }

  void _snack(String msg) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));

  @override
  Widget build(BuildContext context) {
    final sv = widget.services;
    return ListenableBuilder(
      listenable: Listenable.merge([sv.settings, sv.repo]),
      builder: (context, _) {
        final s = sv.settings;
        final text = Theme.of(context).textTheme;
        Widget header(String t) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
              child: Text(t, style: text.titleSmall?.copyWith(color: Theme.of(context).colorScheme.primary)),
            );

        Widget slider({
          required String label,
          required double value,
          required double min,
          required double max,
          required double step,
          required String unit,
          required ValueChanged<double> onChanged,
        }) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(child: Text(label)),
                  Text('${value.round()}$unit', style: const TextStyle(fontWeight: FontWeight.bold)),
                ]),
                Slider(
                  value: value.clamp(min, max).toDouble(),
                  min: min,
                  max: max,
                  divisions: ((max - min) / step).round(),
                  onChanged: onChanged,
                ),
              ],
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(title: const Text('설정')),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              header('서버'),
              SwitchListTile(
                title: const Text('예시 데이터 사용 (가짜 서버)'),
                subtitle: Text(s.useMock ? '서버 없이 앱 안의 예시 위험 지점을 써요' : '아래 주소의 실제 서버를 써요'),
                value: s.useMock,
                onChanged: (v) => s.useMock = v,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: TextField(
                  controller: _url,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: '서버 주소',
                    hintText: 'http://192.168.43.10:8000',
                    helperText: '핫스팟에 연결된 노트북 IP:8000 (안드로이드 에뮬레이터는 10.0.2.2:8000)',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (v) {
                    s.serverUrl = v;
                    _url.text = s.serverUrl;
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(children: [
                  FilledButton.tonalIcon(
                    onPressed: _testing ? null : _testConnection,
                    icon: _testing
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.wifi_tethering),
                    label: const Text('저장하고 연결 테스트'),
                  ),
                ]),
              ),
              if (_testResult != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(_testOk ? Icons.check_circle : Icons.error_outline,
                          size: 20, color: _testOk ? Colors.green : Colors.red),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_testResult!)),
                    ],
                  ),
                ),
              if (_testOk && s.useMock)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Text('실제 서버를 쓰려면 위 "예시 데이터 사용"을 꺼 주세요.', style: text.bodySmall),
                ),

              header('보내지 못한 제보'),
              ListTile(
                leading: const Icon(Icons.outbox_outlined),
                title: Text('대기 중 ${sv.repo.pendingReports}건'),
                subtitle: const Text('서버에 연결되면 자동으로 다시 보내요'),
                trailing: sv.repo.pendingReports == 0
                    ? null
                    : TextButton(
                        onPressed: () async {
                          final n = await sv.repo.flushQueue();
                          if (mounted) _snack(n > 0 ? '$n건 보냈어요' : '아직 서버에 연결이 안 돼요');
                        },
                        child: const Text('지금 보내기'),
                      ),
              ),

              header('주행 알림 (다음 주행부터 적용)'),
              slider(
                label: '음성 예고 거리',
                value: s.aheadDistanceM,
                min: 30,
                max: 200,
                step: 10,
                unit: 'm',
                onChanged: (v) => s.aheadDistanceM = v,
              ),
              slider(
                label: '진동·경고음 (도착 몇 초 전)',
                value: s.imminentSeconds,
                min: 2,
                max: 10,
                step: 1,
                unit: '초',
                onChanged: (v) => s.imminentSeconds = v,
              ),
              slider(
                label: '진행 방향 ± 각도',
                value: s.coneHalfAngleDeg,
                min: 15,
                max: 90,
                step: 5,
                unit: '°',
                onChanged: (v) => s.coneHalfAngleDeg = v,
              ),
              slider(
                label: '같은 곳 다시 알리지 않는 시간',
                value: s.cooldownMinutes,
                min: 1,
                max: 15,
                step: 1,
                unit: '분',
                onChanged: (v) => s.cooldownMinutes = v,
              ),
              SwitchListTile(
                title: const Text('음성 안내'),
                subtitle: const Text('"100미터 앞 포트홀"처럼 말로 알려 줘요'),
                value: s.voiceOn,
                onChanged: (v) => s.voiceOn = v,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  OutlinedButton.icon(
                    onPressed: s.voiceOn ? () => sv.ride.notifier.testVoice() : null,
                    icon: const Icon(Icons.volume_up_outlined),
                    label: const Text('음성 들어보기'),
                  ),
                  const SizedBox(width: 8),
                  TextButton(onPressed: s.resetAlertValues, child: const Text('기본값으로')),
                ]),
              ),

              header('정보'),
              const ListTile(
                title: Text('노면 위험 지도'),
                subtitle: Text('캡스톤디자인 5조 · 인천대 임베디드시스템공학과\n지도 © OpenStreetMap contributors'),
                isThreeLine: true,
              ),
            ],
          ),
        );
      },
    );
  }
}
