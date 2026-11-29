# 서버 API (계획서 9장 기준)

주소 예: `http://<노트북 IP>:8000` — 앱 설정 화면에서 바꾼다. 모든 시간은 `+09:00`이 붙은 ISO 형식.
시험용 서버: `python3 tool/mock_server.py` (같은 모양으로 동작).

## GET /hazards?lat=37.3755&lng=126.6330&radius=1000
반경(m) 안의 위험 지점 목록. 앱이 30초마다, 그리고 주행 중 300m 이동할 때마다 부른다.
```json
[
  {"id": 12, "type": "pothole", "lat": 37.37521, "lng": 126.63311,
   "severity": 2, "status": "confirmed", "report_count": 4,
   "updated_at": "2026-11-20T14:05:00+09:00",
   "source": "imu", "photo_url": "/photos/12.jpg", "description": null}
]
```
| 필드 | 필수 | 설명 |
|---|---|---|
| id | ✔ | 숫자 또는 문자 |
| type | ✔ | pothole / shock(bump) / speed_bump / crack / step(paver) / puddle / obstacle |
| lat, lng | ✔ | 위도, 경도 |
| severity | | 1 주의, 2 위험. 충격 g값을 그대로 줘도 앱이 2 이상을 위험으로 읽음 |
| status | | "confirmed" / "unconfirmed" |
| report_count | | 묶인 감지·제보 수 (위험도 점수에 쓰임, 5회 만점) |
| updated_at | | 마지막 감지 시각 (최근일수록 위험도 높음, 30일 지나면 0) |
| source | | imu / camera / report — 카메라는 지도에 카메라 표시 |
| photo_url | | 전체 주소 또는 `/photos/...` (앱이 서버 주소를 앞에 붙임) |
| confidence, vehicles, description | | 있으면 표시 |

`{"hazards": [...]}` 처럼 감싸서 줘도 된다.

## POST /events  (단말 → 서버, 앱은 안 씀)
```json
{"source": "imu", "type": "bump", "lat": 37.37521, "lng": 126.63311,
 "timestamp": "2026-11-20T14:03:11+09:00", "severity": 2.4, "device_id": "bike-01"}
```

## POST /reports  (카메라 AI·앱 제보, multipart/form-data)
| 필드 | 예 |
|---|---|
| source | report (앱) / camera (카메라 AI) |
| type | pothole |
| lat, lng | 37.37410, 126.63160 |
| vehicle | bike / scooter |
| timestamp | 2026-11-20T14:00:00+09:00 (제보한 시각 — 대기열에 있다가 늦게 보내도 원래 시각) |
| description | 선택 |
| photo | 선택, jpg 파일 |

응답: 합쳐지거나 새로 생긴 위험 지점 하나(위 GET 항목 모양). `{"ok": true}`만 줘도 앱은 받아들이고 목록을 새로 불러온다.

## POST /hazards/{id}/votes
```json
{"still_there": true}
```
응답: 갱신된 위험 지점 (또는 `{"ok": true}`).

## 오류
2xx가 아니면 실패로 본다. 앱은 마지막 목록을 그대로 보여 주고 "서버 연결 안 됨"을 표시, 제보는 폰에 저장했다가 다시 보낸다.
