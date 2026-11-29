import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:road_hazard_app/ui/map/cluster.dart';
import 'package:road_hazard_app/ui/map/risk.dart';
import 'package:road_hazard_app/core/models/hazard.dart';

class HazardColors {
  HazardColors._();
  static const rider = Color(0xFF1565C0); // 나
  static const imminent = Color(0xFFD32F2F); // 알림: 경고
  static const ahead = Color(0xFFF57C00); // 알림: 예고
}

/// 가까이서 볼 때의 개별 마커.
/// 색 = 위험도, 아이콘 = 종류,
/// 확정 = 실선 테두리 + 진한 색 / 미확인 = 점선 테두리 + 옅은 색
class HazardMarkerIcon extends StatelessWidget {
  const HazardMarkerIcon({super.key, required this.hazard, this.highlighted = false});

  final Hazard hazard;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final level = RiskScore.level(hazard);
    return AnimatedScale(
      scale: highlighted ? 1.35 : 1.0,
      duration: const Duration(milliseconds: 200),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: RiskDot(level: level, confirmed: hazard.confirmed, icon: hazard.type.icon)),
          // 카메라 AI가 찾은 지점은 오른쪽 아래에 작은 카메라 표시
          if (hazard.source == HazardSource.camera)
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: const Color(0xFF37474F),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: const Icon(Icons.photo_camera, size: 10, color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }
}

/// 위험도 원 하나 (마커, 범례, 목록에서 같이 씀)
class RiskDot extends StatelessWidget {
  const RiskDot({super.key, required this.level, required this.confirmed, this.icon, this.iconSize = 18});

  final RiskLevel level;
  final bool confirmed;
  final IconData? icon;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final fill = confirmed ? level.color : level.color.withValues(alpha: 0.45);
    final iconColor = confirmed ? level.onColor : const Color(0xFF212121);
    return CustomPaint(
      painter: _RingPainter(color: confirmed ? Colors.white : level.color, dashed: !confirmed),
      child: Container(
        margin: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: fill,
          boxShadow: confirmed
              ? const [BoxShadow(color: Color(0x55000000), blurRadius: 4, offset: Offset(0, 1))]
              : null,
        ),
        alignment: Alignment.center,
        child: icon == null ? null : Icon(icon, size: iconSize, color: iconColor),
      ),
    );
  }
}

/// 원 테두리: 실선 또는 점선
class _RingPainter extends CustomPainter {
  _RingPainter({required this.color, required this.dashed});

  final Color color;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = 2.5;
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    if (!dashed) {
      canvas.drawOval(rect, paint);
      return;
    }
    const dashes = 10;
    const sweep = 2 * math.pi / dashes;
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(rect, i * sweep, sweep * 0.55, false, paint);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.color != color || old.dashed != dashed;
}

/// 멀리서 볼 때 구역 가운데 숫자: 지점 수 (색 = 구역 위험도)
class ClusterMarker extends StatelessWidget {
  const ClusterMarker({super.key, required this.cluster});

  final HazardCluster cluster;

  static double sizeFor(int count) => (26 + 4 * math.sqrt(count)).clamp(26, 42).toDouble();

  @override
  Widget build(BuildContext context) {
    final level = cluster.areaLevel;
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: level.color,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 4)],
      ),
      alignment: Alignment.center,
      child: Text(
        '${cluster.count}',
        style: TextStyle(color: level.onColor, fontWeight: FontWeight.bold, fontSize: 13),
      ),
    );
  }
}

/// 내 위치(또는 시뮬레이션 주행자). 방향을 알면 화살표, 모르면 점.
class RiderMarker extends StatelessWidget {
  const RiderMarker({super.key, this.headingDeg});

  final double? headingDeg;

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: HazardColors.rider,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 4)],
      ),
      alignment: Alignment.center,
      child: headingDeg == null
          ? null
          : const Icon(Icons.navigation, size: 20, color: Colors.white),
    );
    if (headingDeg == null) return dot;
    return Transform.rotate(angle: headingDeg! * math.pi / 180, child: dot);
  }
}
