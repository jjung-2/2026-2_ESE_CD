# 노면 위험 지도 앱 — 팀 작업 규칙 (사람·AI 공통)

캡스톤디자인 5조. 자전거·전동킥보드 노면 위험(포트홀·충격 구간 등)을 지도에 보여 주고, 주행 중 미리 알려 주는 Flutter 앱.
범위: 인천대 송도캠퍼스 교내 + 바로 옆 자전거도로. AI(Claude 등)에게 작업을 시킬 때 이 파일을 먼저 읽게 한다.

## 전체 흐름
```
자전거 단말(ESP32+IMU+GPS) ──POST /events──┐
카메라 AI(YOLO) ─────────────POST /reports──┤→ 서버(FastAPI+DB, 15m 안 같은 지점 합치기)
앱 제보 ─────────────────────POST /reports──┘          │
앱 ←──────────────GET /hazards (30초마다)───────────────┘
앱 ──POST /hazards/{id}/votes ("아직 있어요/없어졌어요")──→ 서버
```
앱은 단말과 직접 통신하지 않는다 (단말 → 폰 핫스팟 와이파이 → 서버). API 상세는 `docs/API.md`.

## 폴더와 담당 — 자기 폴더만 고친다
| 폴더 | 내용 | 담당 |
|---|---|---|
| `lib/core/` | 데이터 모양(Hazard), 고정 설정(config), 앱 설정(settings) | **공통 — 고치기 전에 단톡에 먼저 말하기** |
| `lib/data/` | 서버 통신(hazard_api), 데이터 창구(hazard_repository), 제보 재전송(report_queue), 예시 데이터 | 데이터·서버 연동 담당 |
| `lib/ride/` | 알림 규칙(alert_engine), 주행 관리(ride_controller), 음성·진동(alert_notifier), 알림 기록(alert_log), 주행 기록 재생(ride_track), 시뮬레이터 | 주행·알림 담당 |
| `lib/ui/` | 화면(screens), 지도 색·구역 계산(map), 마커·시트(widgets) | 화면 담당 |
| `test/` | 각자 자기 폴더 테스트 | 각자 |
| `assets/rides/` | 주행 기록 CSV (재생용) | 누구나 추가 가능 |
| `tool/` | 권한 설정 스크립트, 시험용 서버 | 공통 |

의존 방향: `ui → ride → data → core`. 거꾸로 import 금지 (예: data가 ui를 import하면 안 됨).
화면은 서버를 직접 부르지 않고 `HazardRepository`만 쓴다.

## 바꾸면 안 되는 약속
- 서버 JSON 필드 이름 (`docs/API.md`). 바꾸려면 서버 담당과 합의 후 `Hazard.fromJson`과 API 문서를 같이 고친다.
- 위험 유형 코드: `pothole, shock(=bump), speed_bump, crack, step(=paver), puddle, obstacle`. 새 유형은 `core/models/hazard.dart`의 `HazardType`에 추가 (별칭은 aliases에).
- 시간 형식: `2026-11-20T14:03:11+09:00` (`isoWithOffset()` 사용).
- 알림 규칙 기본값: 진행 방향 ±45°, 100m 앞 음성 예고, 도착 5초 전 진동·경고음, 같은 곳 5분 재알림 금지. 값은 앱 설정 화면에서 바꾸고, 코드 기본값은 `core/settings.dart`.
- 지도 색 = 위험도만 (초록/노랑/주황/빨강). 점수 = 0.5 충격 + 0.3 감지 수(5회 만점) + 0.2 최근성(30일). `ui/map/risk.dart`.
- 확정 = 실선·진한 색, 미확인 = 점선·옅은 색. 줌 18 미만은 캠퍼스 12구역(경계선 모양, `ui/map/campus_zones.dart`) 색칠 — 캠퍼스에서 먼 지점만 사각형 칸, 15 미만은 숫자만.

## 작업 방법
1. 고치기 전에 `git pull`, 자기 브랜치에서 작업.
2. 고친 뒤 꼭 `flutter analyze` 와 `flutter test` 통과 확인.
3. 새 패키지 추가는 팀에 먼저 말하기 (pubspec.yaml은 공통 파일).
4. 주석·화면 문구는 한국어, 쉬운 말로.
5. 서버가 없어도 앱이 돌아가야 한다: 설정 → "예시 데이터 사용"이 켜져 있으면 `MockHazardApi`.

## AI에게 시킬 때 덧붙일 말
- "CLAUDE.md 규칙대로, `lib/<내 폴더>/` 안에서만 고쳐 줘. 다른 폴더를 꼭 고쳐야 하면 먼저 알려 줘."
- "고친 뒤 `flutter test`가 통과하는 테스트도 같이 써 줘."
- 오류가 나면 터미널 오류 전문을 그대로 붙여 넣는다.
