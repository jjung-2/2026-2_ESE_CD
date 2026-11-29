import 'package:flutter/material.dart';

import 'package:road_hazard_app/core/models/hazard.dart';

/// 지도 색의 유일한 의미 = 위험도. (종류는 아이콘·필터, 확정 여부는 테두리·투명도)
enum RiskLevel {
  low('낮음', Color(0xFF2E7D32), Colors.white),
  moderate('보통', Color(0xFFFBC02D), Color(0xFF3E2C00)),
  caution('주의', Color(0xFFF57C00), Colors.white),
  danger('위험', Color(0xFFD32F2F), Colors.white);

  const RiskLevel(this.label, this.color, this.onColor);
  final String label;

  /// 마커 바탕색
  final Color color;

  /// 바탕 위 아이콘·글자색 (노랑 위엔 어두운 색)
  final Color onColor;
}

/// 위험도 = 충격 크기 50% + 감지·제보 수 30% + 최근성 20%  (0.0 ~ 1.0)
class RiskScore {
  RiskScore._();

  /// 감지 5회 이상이면 "제보 수" 점수 만점
  static const int countForFull = 5;

  /// 30일 지나면 "최근성" 점수 0
  static const int daysToStale = 30;

  static double of(Hazard h, [DateTime? now]) {
    // 충격 크기: 지금은 서버의 severity(1 주의, 2 위험)를 씀.
    // 나중에 서버가 충격 최댓값(g)을 주면 여기만 바꾸면 된다.
    final impact = h.severity >= 2 ? 1.0 : 0.4;
    final reports = (h.detectionCount / countForFull).clamp(0.0, 1.0).toDouble();
    final days = (now ?? DateTime.now()).difference(h.lastDetected).inHours / 24.0;
    final recency = (1 - days / daysToStale).clamp(0.0, 1.0).toDouble();
    return 0.5 * impact + 0.3 * reports + 0.2 * recency;
  }

  static RiskLevel levelOf(double score) {
    if (score >= 0.75) return RiskLevel.danger;
    if (score >= 0.55) return RiskLevel.caution;
    if (score >= 0.35) return RiskLevel.moderate;
    return RiskLevel.low;
  }

  static RiskLevel level(Hazard h, [DateTime? now]) => levelOf(of(h, now));
}
