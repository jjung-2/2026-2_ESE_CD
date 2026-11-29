"""앱 연동 시험용 간단 서버 (계획서 9장 API와 같은 모양). 진짜 서버가 준비되기 전에 앱의 '실제 서버' 모드를 시험할 때 쓴다.

설치:  pip3 install fastapi uvicorn python-multipart
실행:  python3 tool/mock_server.py      → http://<노트북 IP>:8000
       (iOS 시뮬레이터는 http://127.0.0.1:8000, 안드로이드 에뮬레이터는 http://10.0.2.2:8000)

규칙 흉내: 같은 유형이 15m 안이면 하나로 합침, 2회 이상 감지되면 확정.
메모리에만 저장하므로 껐다 켜면 초기화된다.
"""
import math
import os
import uuid
from typing import List, Optional
from datetime import datetime, timezone, timedelta

from fastapi import FastAPI, File, Form, HTTPException, UploadFile
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel

KST = timezone(timedelta(hours=9))
PHOTO_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), '_photos')
os.makedirs(PHOTO_DIR, exist_ok=True)

app = FastAPI(title='노면 위험 지도 시험 서버')
app.mount('/photos', StaticFiles(directory=PHOTO_DIR), name='photos')

hazards: List[dict] = []
next_id = 1


def now() -> str:
    return datetime.now(KST).isoformat(timespec='seconds')


def dist_m(lat1, lng1, lat2, lng2) -> float:
    r = 6371000
    p1, p2 = math.radians(lat1), math.radians(lat2)
    a = math.sin((p2 - p1) / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(math.radians(lng2 - lng1) / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


def upsert(source, type_, lat, lng, severity, timestamp=None, photo_url=None, description=None):
    global next_id
    for h in hazards:
        if h['type'] == type_ and dist_m(h['lat'], h['lng'], lat, lng) <= 15:
            h['report_count'] += 1
            h['severity'] = max(h['severity'], severity)
            h['status'] = 'confirmed' if h['report_count'] >= 2 else h['status']
            h['updated_at'] = timestamp or now()
            if photo_url:
                h['photo_url'] = photo_url
            return h
    h = {
        'id': next_id, 'type': type_, 'lat': lat, 'lng': lng, 'severity': severity,
        'status': 'unconfirmed', 'report_count': 1, 'updated_at': timestamp or now(),
        'source': source, 'photo_url': photo_url, 'description': description,
    }
    next_id += 1
    hazards.append(h)
    return h


class DeviceEvent(BaseModel):
    source: str = 'imu'
    type: str = 'bump'
    lat: float
    lng: float
    timestamp: Optional[str] = None
    severity: float = 1.0
    device_id: Optional[str] = None


class Vote(BaseModel):
    still_there: bool


@app.get('/hazards')
def get_hazards(lat: float, lng: float, radius: float = 1000):
    return [h for h in hazards if dist_m(lat, lng, h['lat'], h['lng']) <= radius]


@app.post('/events')
def post_event(e: DeviceEvent):
    # 단말은 충격 크기(g)를 보냄 → 2g 이상이면 위험(2), 아니면 주의(1)
    return upsert(e.source, e.type, e.lat, e.lng, 2 if e.severity >= 2 else 1, e.timestamp)


@app.post('/reports')
async def post_report(
    type: str = Form(...), lat: float = Form(...), lng: float = Form(...),
    source: str = Form('report'), vehicle: str = Form('bike'), timestamp: Optional[str] = Form(None),
    description: Optional[str] = Form(None), severity: int = Form(0), photo: Optional[UploadFile] = File(None),
):
    photo_url = None
    if photo is not None:
        name = f'{uuid.uuid4().hex}.jpg'
        with open(os.path.join(PHOTO_DIR, name), 'wb') as f:
            f.write(await photo.read())
        photo_url = f'/photos/{name}'
    sev = severity or (2 if type in ('pothole', 'obstacle') else 1)
    return upsert(source, type, lat, lng, sev, timestamp, photo_url, description)


@app.post('/hazards/{hazard_id}/votes')
def post_vote(hazard_id: int, v: Vote):
    for h in hazards:
        if h['id'] == hazard_id:
            if v.still_there:
                h['report_count'] += 1
                h['status'] = 'confirmed'
                h['updated_at'] = now()
            else:
                h['status'] = 'unconfirmed'
            return h
    raise HTTPException(404, 'no hazard')


if __name__ == '__main__':
    import uvicorn
    # 처음 켤 때 캠퍼스에 예시 3곳
    upsert('imu', 'pothole', 37.3740, 126.6315, 2)
    upsert('imu', 'pothole', 37.3740, 126.6315, 2)
    upsert('camera', 'crack', 37.3750, 126.6360, 1)
    upsert('report', 'puddle', 37.3765, 126.6360, 1)
    uvicorn.run(app, host='0.0.0.0', port=8000)
