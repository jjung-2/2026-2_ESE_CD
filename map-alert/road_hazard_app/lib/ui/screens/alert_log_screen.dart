import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:road_hazard_app/app.dart';
import 'package:road_hazard_app/ride/alert_engine.dart';
import 'package:road_hazard_app/ride/alert_log.dart';
import 'package:road_hazard_app/ui/widgets/hazard_marker.dart';
import 'package:road_hazard_app/ui/widgets/hazard_sheet.dart';

/// 알림 기록 + 통계 (계획서 15주차: 알림 성공률·오알림 수 측정)
class AlertLogScreen extends StatefulWidget {
  const AlertLogScreen({super.key, required this.services});

  final AppServices services;

  @override
  State<AlertLogScreen> createState() => _AlertLogScreenState();
}

class _AlertLogScreenState extends State<AlertLogScreen> {
  /// null = 전체, 'live' / 'replay' / 'simulation'
  String? _mode;

  AlertLog get _log => widget.services.log;

  Future<void> _answer(AlertRecord r, bool stillThere) async {
    _log.answer(r.rideId, r.hazardId, stillThere);
    final repo = widget.services.repo;
    final matches = repo.hazards.where((h) => h.id == r.hazardId);
    if (matches.isEmpty) return; // 지금 목록에 없는 지점이면 기록만 남김
    try {
      await repo.vote(matches.first, stillThere);
    } catch (_) {
      // 서버 투표는 실패해도 통계용 기록은 남아 있음
    }
  }

  Future<void> _copyCsv() async {
    await Clipboard.setData(ClipboardData(text: _log.toCsv()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('CSV를 복사했어요. 엑셀·구글 시트에 붙여 넣으면 돼요.')),
    );
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('알림 기록 지우기'),
        content: const Text('폰에 저장된 알림 기록과 응답이 모두 지워져요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('지우기')),
        ],
      ),
    );
    if (ok == true) _log.clear();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _log,
      builder: (context, _) {
        final records = _log.records.where((r) => _mode == null || r.rideMode == _mode).toList();
        final stats = _log.stats(mode: _mode);
        return Scaffold(
          appBar: AppBar(
            title: const Text('알림 기록'),
            actions: [
              IconButton(tooltip: 'CSV 복사', onPressed: _copyCsv, icon: const Icon(Icons.copy_all_outlined)),
              IconButton(tooltip: '기록 지우기', onPressed: _clear, icon: const Icon(Icons.delete_outline)),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(children: [
                  for (final m in const <(String?, String)>[(null, '전체'), ('live', '실제 주행'), ('replay', '기록 재생'), ('simulation', '시뮬레이션')])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(m.$2),
                        selected: _mode == m.$1,
                        onSelected: (_) => setState(() => _mode = m.$1),
                      ),
                    ),
                ]),
              ),
              _StatsCard(stats: stats),
              if (records.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: Text('아직 알림 기록이 없어요.\n주행(시뮬레이션 포함)을 하면 쌓여요.', textAlign: TextAlign.center)),
                ),
              for (final r in records) _RecordTile(record: r, onAnswer: (v) => _answer(r, v)),
            ],
          ),
        );
      },
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.stats});

  final AlertStats stats;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final p = stats.precision;
    Widget cell(String value, String label, [Color? color]) => Expanded(
          child: Column(children: [
            Text(value, style: text.headlineSmall?.copyWith(fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 2),
            Text(label, style: text.bodySmall?.copyWith(color: Colors.black54), textAlign: TextAlign.center),
          ]),
        );
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        child: Column(
          children: [
            Row(children: [
              cell('${stats.rides}', '주행'),
              cell('${stats.total}', '알림 지점'),
              cell('${stats.answered}', '응답'),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              cell('${stats.correct}', '맞은 알림', Colors.green.shade700),
              cell('${stats.falseAlarms}', '오알림', HazardColors.imminent),
              cell(p == null ? '-' : '${(p * 100).round()}%', '정확도\n(맞은 ÷ 응답)'),
            ]),
          ],
        ),
      ),
    );
  }
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({required this.record, required this.onAnswer});

  final AlertRecord record;
  final ValueChanged<bool> onAnswer;

  @override
  Widget build(BuildContext context) {
    final r = record;
    final imminent = r.level == AlertLevel.imminent;
    final answer = r.stillThere;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: (imminent ? HazardColors.imminent : HazardColors.ahead).withValues(alpha: 0.15),
        child: Icon(r.hazardType.icon, color: imminent ? HazardColors.imminent : HazardColors.ahead),
      ),
      title: Text('${r.hazardType.label} · ${imminent ? '경고' : '예고'}'),
      subtitle: Text('${r.distanceM.round()}m 앞 · ${(r.speedMps * 3.6).round()}km/h · ${timeAgo(r.time)}'),
      trailing: answer != null
          ? Text(answer ? '있었음' : '오알림',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: answer ? Colors.green.shade700 : HazardColors.imminent,
              ))
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(tooltip: '실제로 있었어요', onPressed: () => onAnswer(true), icon: const Icon(Icons.check)),
                IconButton(tooltip: '없었어요 (오알림)', onPressed: () => onAnswer(false), icon: const Icon(Icons.close)),
              ],
            ),
    );
  }
}
