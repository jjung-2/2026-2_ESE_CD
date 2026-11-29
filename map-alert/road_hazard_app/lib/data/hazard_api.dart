import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'package:road_hazard_app/core/config.dart';
import 'package:road_hazard_app/core/models/hazard.dart';
import 'mock_data.dart';

/// 앱이 서버와 주고받는 기능 (계획서 9장). 가짜 서버와 진짜 서버가 같은 모양을 따른다.
///   GET  /hazards?lat=&lng=&radius=     위험 지점 목록
///   POST /reports                       사용자 제보 (사진 포함, multipart)
///   POST /hazards/{id}/votes            "아직 있어요 / 없어졌어요"
abstract class HazardApi {
  Future<List<Hazard>> fetchHazards({required LatLng center, double radiusM = 1000});

  /// 제보 보내기. 서버가 위험 지점을 돌려주면 그걸, 아니면 null.
  Future<Hazard?> submitReport(HazardReport report);

  /// 확인 투표. 서버가 갱신된 위험 지점을 돌려주면 그걸, 아니면 null.
  Future<Hazard?> vote(String hazardId, {required bool stillThere});
}

/// 서버 연결 실패를 화면에 보여 줄 말로 바꾼 것
class ApiException implements Exception {
  ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// 서버 없이 앱만으로 동작하게 하는 가짜 서버 (서버 규칙 흉내: 15m 안 같은 유형은 합치기)
class MockHazardApi implements HazardApi {
  MockHazardApi() : _items = seedHazards();

  final List<Hazard> _items;
  final Distance _dist = Distance();
  int _nextId = 100;

  Future<void> _delay() => Future.delayed(const Duration(milliseconds: 300));

  @override
  Future<List<Hazard>> fetchHazards({required LatLng center, double radiusM = 1000}) async {
    await _delay();
    return _items.where((h) => _dist.distance(center, h.position) <= radiusM).toList();
  }

  @override
  Future<Hazard?> submitReport(HazardReport r) async {
    await _delay();
    for (var i = 0; i < _items.length; i++) {
      final old = _items[i];
      if (old.type == r.type && _dist.distance(old.position, r.position) <= 15) {
        final c = math.min(1.0, old.confidence + 0.15);
        final merged = old.copyWith(
          detectionCount: old.detectionCount + 1,
          confidence: c,
          confirmed: old.confirmed || c >= 0.6,
          lastDetected: r.createdAt,
        );
        _items[i] = merged;
        return merged;
      }
    }
    final created = Hazard(
      id: 'r${_nextId++}',
      type: r.type,
      position: r.position,
      severity: r.type == HazardType.pothole || r.type == HazardType.obstacle ? 2 : 1,
      confirmed: false,
      detectionCount: 1,
      confidence: 0.4,
      lastDetected: r.createdAt,
      vehicles: {r.vehicle},
      source: HazardSource.report,
      description: r.description,
      photoUrl: r.photoPath,
    );
    _items.add(created);
    return created;
  }

  @override
  Future<Hazard?> vote(String hazardId, {required bool stillThere}) async {
    await _delay();
    final i = _items.indexWhere((h) => h.id == hazardId);
    if (i < 0) return null;
    final old = _items[i];
    final c = (old.confidence + (stillThere ? 0.1 : -0.2)).clamp(0.0, 1.0).toDouble();
    final updated = old.copyWith(
      confidence: c,
      confirmed: c >= 0.6,
      detectionCount: stillThere ? old.detectionCount + 1 : old.detectionCount,
      lastDetected: stillThere ? DateTime.now() : old.lastDetected,
    );
    _items[i] = updated;
    return updated;
  }
}

/// 서버 파트 FastAPI와 통신
class HttpHazardApi implements HazardApi {
  HttpHazardApi(this.baseUrl, {http.Client? client}) : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('$baseUrl$path').replace(queryParameters: query);

  /// 네트워크 오류를 사람이 읽을 말로 바꿔 던진다
  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run().timeout(AppConfig.requestTimeout);
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('서버가 ${AppConfig.requestTimeout.inSeconds}초 동안 답이 없어요 ($baseUrl).');
    } on SocketException {
      throw ApiException(_unreachable);
    } on http.ClientException {
      throw ApiException(_unreachable);
    } on FormatException {
      throw ApiException('서버 주소 또는 응답 형식이 잘못됐어요.');
    } on Exception catch (e) {
      throw ApiException('통신 오류: $e');
    }
  }

  String get _unreachable =>
      '서버에 연결할 수 없어요 ($baseUrl). 같은 와이파이·핫스팟인지, 서버가 켜져 있는지 확인해 주세요.';

  dynamic _decode(http.Response res) {
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final body = res.body.length > 120 ? '${res.body.substring(0, 120)}…' : res.body;
      throw ApiException('서버 오류 ${res.statusCode}: $body');
    }
    if (res.bodyBytes.isEmpty) return null;
    return jsonDecode(utf8.decode(res.bodyBytes));
  }

  /// 응답이 위험 지점 모양이면 Hazard로, 아니면 null ({"ok": true} 같은 응답도 허용)
  static Hazard? _maybeHazard(dynamic body) {
    if (body is Map<String, dynamic>) {
      final h = body['hazard'] ?? body;
      if (h is Map<String, dynamic> && h['id'] != null && h['lat'] != null && h['lng'] != null) {
        return Hazard.fromJson(h);
      }
    }
    return null;
  }

  @override
  Future<List<Hazard>> fetchHazards({required LatLng center, double radiusM = 1000}) => _guard(() async {
        final res = await _client.get(_uri('/hazards', {
          'lat': center.latitude.toStringAsFixed(6),
          'lng': center.longitude.toStringAsFixed(6),
          'radius': radiusM.round().toString(),
        }));
        final body = _decode(res);
        // [ {...}, ... ] 또는 {"hazards": [ ... ]} 둘 다 받는다
        final list = body is List ? body : (body is Map ? (body['hazards'] ?? body['items']) : null);
        if (list is! List) throw ApiException('GET /hazards 응답이 목록이 아니에요.');
        final out = <Hazard>[];
        for (final e in list) {
          try {
            out.add(Hazard.fromJson(e as Map<String, dynamic>));
          } catch (_) {
            // 한 건이 잘못돼도 나머지는 보여 준다
          }
        }
        return out;
      });

  @override
  Future<Hazard?> submitReport(HazardReport r) => _guard(() async {
        final req = http.MultipartRequest('POST', _uri('/reports'))
          ..fields['source'] = 'report'
          ..fields['type'] = r.type.code
          ..fields['lat'] = r.position.latitude.toStringAsFixed(6)
          ..fields['lng'] = r.position.longitude.toStringAsFixed(6)
          ..fields['vehicle'] = r.vehicle.code
          ..fields['timestamp'] = isoWithOffset(r.createdAt);
        final desc = r.description;
        if (desc != null && desc.isNotEmpty) req.fields['description'] = desc;
        final photo = r.photoPath;
        if (photo != null && File(photo).existsSync()) {
          req.files.add(await http.MultipartFile.fromPath('photo', photo));
        }
        final res = await http.Response.fromStream(await _client.send(req));
        return _maybeHazard(_decode(res));
      });

  @override
  Future<Hazard?> vote(String hazardId, {required bool stillThere}) => _guard(() async {
        final res = await _client.post(
          _uri('/hazards/$hazardId/votes'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'still_there': stillThere}),
        );
        return _maybeHazard(_decode(res));
      });
}
