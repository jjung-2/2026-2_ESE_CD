import 'dart:io';

import 'package:flutter/material.dart';

import 'package:road_hazard_app/ui/map/risk.dart';
import 'package:road_hazard_app/core/models/hazard.dart';
import 'hazard_marker.dart';

String timeAgo(DateTime t, [DateTime? now]) {
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inMinutes < 1) return '방금';
  if (d.inHours < 1) return '${d.inMinutes}분 전';
  if (d.inDays < 1) return '${d.inHours}시간 전';
  return '${d.inDays}일 전';
}

/// 위험 지점을 눌렀을 때 아래에서 올라오는 정보창
class HazardSheet extends StatelessWidget {
  const HazardSheet({super.key, required this.hazard, required this.onVote, this.serverUrl});

  final Hazard hazard;
  final void Function(bool stillThere) onVote;

  /// 서버가 사진 주소를 "/photos/1.jpg"처럼 줄 때 앞에 붙일 서버 주소
  final String? serverUrl;

  Widget _photo(String url) {
    Widget broken(BuildContext _, Object __, StackTrace? ___) => Container(
          height: 80,
          color: Colors.black12,
          alignment: Alignment.center,
          child: const Text('사진을 불러오지 못했어요'),
        );
    if (url.startsWith('http')) {
      return Image.network(url, height: 180, width: double.infinity, fit: BoxFit.cover, errorBuilder: broken);
    }
    if (url.startsWith('/') && serverUrl != null && !File(url).existsSync()) {
      return Image.network('$serverUrl$url',
          height: 180, width: double.infinity, fit: BoxFit.cover, errorBuilder: broken);
    }
    return Image.file(File(url), height: 180, width: double.infinity, fit: BoxFit.cover, errorBuilder: broken);
  }

  @override
  Widget build(BuildContext context) {
    final h = hazard;
    final score = RiskScore.of(h);
    final level = RiskScore.levelOf(score);
    final color = level.color;
    final text = Theme.of(context).textTheme;

    Widget row(String label, Widget value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 88, child: Text(label, style: text.bodyMedium?.copyWith(color: Colors.black54))),
              Expanded(child: value),
            ],
          ),
        );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                SizedBox(width: 40, height: 40, child: HazardMarkerIcon(hazard: h)),
                const SizedBox(width: 12),
                Expanded(child: Text(h.type.label, style: text.titleLarge?.copyWith(fontWeight: FontWeight.bold))),
                _StatusChip(confirmed: h.confirmed),
              ],
            ),
            const SizedBox(height: 12),
            row('위험도', Text('${level.label} (${(score * 100).round()}점)',
                style: TextStyle(color: level == RiskLevel.moderate ? const Color(0xFF8D6E00) : color,
                    fontWeight: FontWeight.bold))),
            row('충격 크기', Text(h.isDanger ? '큼' : '보통')),
            row('감지 횟수', Text('${h.detectionCount}회')),
            row('신뢰도', Row(children: [
              Expanded(
                child: LinearProgressIndicator(
                  value: h.confidence,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(4),
                  color: color,
                  backgroundColor: color.withValues(alpha: 0.15),
                ),
              ),
              const SizedBox(width: 8),
              Text('${(h.confidence * 100).round()}%'),
            ])),
            row('마지막 감지', Text(timeAgo(h.lastDetected))),
            row('차종', Text(h.vehicles.map((v) => v.label).join(', '))),
            row('발견 방식', Row(children: [
              Icon(switch (h.source) {
                HazardSource.imu => Icons.sensors,
                HazardSource.camera => Icons.photo_camera,
                HazardSource.report => Icons.person_pin_circle_outlined,
              }, size: 18, color: Colors.black54),
              const SizedBox(width: 6),
              Text(h.source.label),
            ])),
            if (h.description != null && h.description!.isNotEmpty)
              row('설명', Text(h.description!)),
            row('위치', Text(
              '${h.position.latitude.toStringAsFixed(5)}, ${h.position.longitude.toStringAsFixed(5)}',
              style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
            )),
            if (h.photoUrl != null) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: _photo(h.photoUrl!),
              ),
            ],
            const SizedBox(height: 16),
            Text('지금도 이 위험이 있나요?', style: text.titleSmall),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      onVote(true);
                    },
                    icon: const Icon(Icons.check),
                    label: const Text('아직 있어요'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      onVote(false);
                    },
                    icon: const Icon(Icons.close),
                    label: const Text('없어졌어요'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.confirmed});

  final bool confirmed;

  @override
  Widget build(BuildContext context) {
    final c = confirmed ? const Color(0xFF2E7D32) : Colors.black54;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(confirmed ? '확정' : '미확인', style: TextStyle(color: c, fontWeight: FontWeight.w600)),
    );
  }
}

/// 주행이 끝난 뒤, 알림이 울렸던 지점마다 "아직 있어요/없어졌어요"를 묻는 창 (계획서 6단계 6번)
class RideFeedbackSheet extends StatefulWidget {
  const RideFeedbackSheet({super.key, required this.hazards, required this.onVote});

  final List<Hazard> hazards;
  final Future<void> Function(Hazard hazard, bool stillThere) onVote;

  @override
  State<RideFeedbackSheet> createState() => _RideFeedbackSheetState();
}

class _RideFeedbackSheetState extends State<RideFeedbackSheet> {
  final Map<String, bool> _answers = {};

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('지나온 위험 지점 확인', style: text.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('알림이 울린 곳에 위험이 실제로 있었나요? 응답은 알림 정확도 통계와 지점 신뢰도에 반영돼요.', style: text.bodyMedium?.copyWith(color: Colors.black54)),
            const SizedBox(height: 8),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final h in widget.hazards)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: SizedBox(width: 36, height: 36, child: HazardMarkerIcon(hazard: h)),
                      title: Text(h.type.label),
                      subtitle: Text('위험도 ${RiskScore.level(h).label}'),
                      trailing: _answers.containsKey(h.id)
                          ? Text(_answers[h.id]! ? '있음' : '없음',
                              style: const TextStyle(fontWeight: FontWeight.w600))
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton.filledTonal(
                                  tooltip: '아직 있어요',
                                  onPressed: () => _answer(h, true),
                                  icon: const Icon(Icons.check),
                                ),
                                IconButton.outlined(
                                  tooltip: '없어졌어요',
                                  onPressed: () => _answer(h, false),
                                  icon: const Icon(Icons.close),
                                ),
                              ],
                            ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: () => Navigator.pop(context), child: const Text('닫기')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _answer(Hazard h, bool stillThere) async {
    setState(() => _answers[h.id] = stillThere);
    await widget.onVote(h, stillThere);
  }
}
