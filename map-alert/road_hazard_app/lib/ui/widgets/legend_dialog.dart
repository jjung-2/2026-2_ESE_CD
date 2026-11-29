import 'package:flutter/material.dart';

import 'package:road_hazard_app/core/config.dart';
import 'package:road_hazard_app/ui/map/risk.dart';
import 'package:road_hazard_app/core/models/hazard.dart';
import 'hazard_marker.dart';

void showLegendDialog(BuildContext context) {
  const bold = TextStyle(fontWeight: FontWeight.bold);

  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('지도 보는 법'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('색 = 위험도', style: bold),
            const SizedBox(height: 4),
            const Text('충격 크기, 감지·제보 수, 최근성을 합쳐 계산해요.',
                style: TextStyle(color: Colors.black54, fontSize: 13)),
            const SizedBox(height: 8),
            for (final l in RiskLevel.values.reversed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  SizedBox(width: 24, height: 24, child: RiskDot(level: l, confirmed: true)),
                  const SizedBox(width: 10),
                  Text(l.label),
                ]),
              ),
            const SizedBox(height: 16),
            const Text('테두리 = 확정 여부', style: bold),
            const SizedBox(height: 8),
            const Row(children: [
              SizedBox(width: 24, height: 24, child: RiskDot(level: RiskLevel.caution, confirmed: true)),
              SizedBox(width: 10),
              Text('실선, 진한 색: 확정'),
            ]),
            const SizedBox(height: 6),
            const Row(children: [
              SizedBox(width: 24, height: 24, child: RiskDot(level: RiskLevel.caution, confirmed: false)),
              SizedBox(width: 10),
              Expanded(child: Text('점선, 옅은 색: 아직 확인 안 됨')),
            ]),
            const SizedBox(height: 16),
            const Text('아이콘 = 종류 (가까이 확대했을 때)', style: bold),
            const SizedBox(height: 8),
            for (final t in HazardType.values)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [Icon(t.icon, size: 22), const SizedBox(width: 10), Text(t.label)]),
              ),
            const SizedBox(height: 8),
            const Row(children: [
              Icon(Icons.photo_camera, size: 18),
              SizedBox(width: 10),
              Expanded(child: Text('마커 옆 작은 카메라 = 카메라 AI가 찾은 지점')),
            ]),
            const SizedBox(height: 16),
            Text(
              '조금만 축소해도(줌 ${AppConfig.gridBelowZoom.toInt()} 미만) 캠퍼스가 12구역으로 나뉘어 위험도 색이 칠해져요. '
              '위험 지점이 3곳 이상 몰린 구역은 빨강, 2곳이면 최소 주황이에요. '
              '더 축소하면(줌 ${AppConfig.clusterBelowZoom.toInt()} 미만) 마커 대신 구역별 지점 수가 보이고, 누르면 확대돼요.',
            ),
            const SizedBox(height: 8),
            const Text('보고 싶은 종류만 위쪽 필터로 켜고 끌 수 있어요. '
                '지도를 길게 누르면 그 자리에 위험을 제보할 수 있어요.'),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('확인'))],
    ),
  );
}
