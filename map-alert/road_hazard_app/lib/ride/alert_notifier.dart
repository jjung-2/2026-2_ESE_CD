import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'package:road_hazard_app/core/settings.dart';
import 'alert_engine.dart';

/// 알림을 소리·진동으로 내보내는 곳 (계획서 13~14주차).
/// - 예고(100m 앞): 음성 "100미터 앞 포트홀"
/// - 경고(5초 전): 진동 3번 + 경고음 + 짧은 음성
class AlertNotifier {
  AlertNotifier(this.settings);

  final AppSettings settings;
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;

  Future<void> _init() async {
    if (_ready) return;
    _ready = true;
    try {
      await _tts.setLanguage('ko-KR');
      await _tts.setSpeechRate(0.55);
      await _tts.setVolume(1.0);
      // iOS: 무음 스위치가 켜져 있어도 들리고, 음악은 잠깐 줄이기
      await _tts.setIosAudioCategory(
        IosTextToSpeechAudioCategory.playback,
        [
          IosTextToSpeechAudioCategoryOptions.mixWithOthers,
          IosTextToSpeechAudioCategoryOptions.duckOthers,
        ],
        IosTextToSpeechAudioMode.voicePrompt,
      );
    } catch (_) {
      // 음성 엔진이 없는 기기여도 진동·화면 알림은 계속 동작
    }
  }

  Future<void> notify(HazardAlert a) async {
    await _init();
    final label = a.hazard.type.label;
    if (a.level == AlertLevel.imminent) {
      unawaited(_buzz());
      SystemSound.play(SystemSoundType.alert);
      await _say('$label, 조심하세요');
    } else {
      HapticFeedback.mediumImpact();
      final m = (a.distanceM / 10).round() * 10;
      await _say('$m미터 앞 $label');
    }
  }

  Future<void> testVoice() async {
    await _init();
    await _say('100미터 앞 포트홀');
  }

  Future<void> _say(String text) async {
    if (!settings.voiceOn) return;
    try {
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<void> _buzz() async {
    for (var i = 0; i < 3; i++) {
      HapticFeedback.heavyImpact();
      await Future.delayed(const Duration(milliseconds: 220));
    }
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
