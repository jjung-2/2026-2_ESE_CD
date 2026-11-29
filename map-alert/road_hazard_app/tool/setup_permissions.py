#!/usr/bin/env python3
"""iOS·안드로이드 권한/설정을 한 번에 넣는 스크립트 (여러 번 실행해도 안전).

프로젝트 폴더에서:  python3 tool/setup_permissions.py

- 위치(주행 알림), 카메라·사진(제보), 로컬 네트워크(핫스팟 서버) 권한 문구
- http:// 서버 주소 허용 (노트북 FastAPI는 https가 아니라서)
- 안드로이드 11+ 음성(TTS) 엔진 조회 허용
"""
import os
import plistlib
import sys

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
done = []

# ── iOS ──
plist_path = os.path.join(root, 'ios', 'Runner', 'Info.plist')
if os.path.exists(plist_path):
    with open(plist_path, 'rb') as f:
        p = plistlib.load(f)
    texts = {
        'NSLocationWhenInUseUsageDescription': '주행 중 앞에 있는 노면 위험을 알려 주려고 위치를 사용해요.',
        'NSCameraUsageDescription': '노면 위험을 제보할 때 사진을 찍어요.',
        'NSPhotoLibraryUsageDescription': '노면 위험을 제보할 때 앨범의 사진을 첨부해요.',
        'NSLocalNetworkUsageDescription': '같은 와이파이·핫스팟에 있는 위험 지도 서버에 연결해요.',
    }
    for k, v in texts.items():
        p.setdefault(k, v)
    ats = p.setdefault('NSAppTransportSecurity', {})
    ats['NSAllowsArbitraryLoads'] = True
    with open(plist_path, 'wb') as f:
        plistlib.dump(p, f)
    done.append('iOS Info.plist')
else:
    print('ios/Runner/Info.plist 가 없어요 (iOS 폴더가 없으면 건너뜀)')

# ── Android ──
man_path = os.path.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml')
if os.path.exists(man_path):
    s = open(man_path, encoding='utf-8').read()
    perms = [
        'android.permission.INTERNET',
        'android.permission.ACCESS_FINE_LOCATION',
        'android.permission.ACCESS_COARSE_LOCATION',
    ]
    add = ''.join(f'    <uses-permission android:name="{x}"/>\n' for x in perms if x not in s)
    if add:
        i = s.rfind('\n', 0, s.index('<application')) + 1  # <application 줄의 맨 앞
        s = s[:i] + add + s[i:]
    if 'usesCleartextTraffic' not in s:
        s = s.replace('<application', '<application\n        android:usesCleartextTraffic="true"', 1)
    if 'android.intent.action.TTS_SERVICE' not in s:
        q = ('    <queries>\n        <intent>\n'
             '            <action android:name="android.intent.action.TTS_SERVICE"/>\n'
             '        </intent>\n    </queries>\n')
        s = s.replace('</manifest>', q + '</manifest>', 1)
    open(man_path, 'w', encoding='utf-8').write(s)
    done.append('AndroidManifest.xml')
else:
    print('android/app/src/main/AndroidManifest.xml 이 없어요 (안드로이드 폴더가 없으면 건너뜀)')

print('완료:', ', '.join(done) if done else '바꾼 파일 없음')
sys.exit(0)
