import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import 'package:road_hazard_app/data/hazard_repository.dart';
import 'package:road_hazard_app/core/models/hazard.dart';

/// 위험 제보 화면: 유형 선택, 사진, 설명.
/// 네트워크가 안 되면 폰에 저장했다가 연결되면 자동으로 다시 보낸다.
/// 결과(SubmitResult)를 돌려주며 닫힌다.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.repo, required this.position});

  final HazardRepository repo;
  final LatLng position;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final _desc = TextEditingController();
  final _picker = ImagePicker();

  HazardType? _type;
  VehicleType _vehicle = VehicleType.bike;
  String? _photoPath;
  bool _sending = false;

  @override
  void dispose() {
    _desc.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final x = await _picker.pickImage(source: source, maxWidth: 1280, imageQuality: 80);
      if (x != null && mounted) setState(() => _photoPath = x.path);
    } catch (_) {
      _snack('사진을 가져오지 못했어요. 카메라 권한을 확인해 주세요.');
    }
  }

  Future<void> _submit() async {
    final type = _type;
    if (type == null) {
      _snack('위험 유형을 골라 주세요.');
      return;
    }
    setState(() => _sending = true);
    final result = await widget.repo.submit(HazardReport(
      type: type,
      position: widget.position,
      vehicle: _vehicle,
      description: _desc.text.trim(),
      photoPath: _photoPath,
    ));
    if (mounted) Navigator.pop(context, result);
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget title(String s) => Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 8),
          child: Text(s, style: text.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('위험 제보')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        children: [
          title('위치'),
          Row(children: [
            const Icon(Icons.place_outlined, size: 20),
            const SizedBox(width: 6),
            Text(
              '${widget.position.latitude.toStringAsFixed(5)}, ${widget.position.longitude.toStringAsFixed(5)}',
              style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
            ),
          ]),
          const SizedBox(height: 4),
          Text('지도를 길게 누른 곳, 또는 지금 지도 가운데 위치예요.',
              style: text.bodySmall?.copyWith(color: Colors.black54)),
          title('어떤 위험인가요?'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in HazardType.values)
                ChoiceChip(
                  avatar: Icon(t.icon, size: 18),
                  label: Text(t.label),
                  selected: _type == t,
                  onSelected: (_) => setState(() => _type = t),
                ),
            ],
          ),
          title('무엇을 타고 있었나요?'),
          SegmentedButton<VehicleType>(
            segments: [
              for (final v in VehicleType.values)
                ButtonSegment(
                  value: v,
                  label: Text(v.label),
                  icon: Icon(v == VehicleType.bike ? Icons.pedal_bike : Icons.electric_scooter),
                ),
            ],
            selected: {_vehicle},
            onSelectionChanged: (s) => setState(() => _vehicle = s.first),
          ),
          title('사진 (선택)'),
          if (_photoPath != null)
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(File(_photoPath!), height: 180, width: double.infinity, fit: BoxFit.cover),
                ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: IconButton.filled(
                    tooltip: '사진 빼기',
                    onPressed: () => setState(() => _photoPath = null),
                    icon: const Icon(Icons.close),
                  ),
                ),
              ],
            )
          else
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickPhoto(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('사진 찍기'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickPhoto(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('앨범에서'),
                ),
              ),
            ]),
          title('설명 (선택)'),
          TextField(
            controller: _desc,
            maxLength: 200,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: '예: 비 온 뒤 물이 차서 구멍이 잘 안 보여요',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: FilledButton(
            onPressed: _sending ? null : _submit,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            child: _sending
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                : const Text('제보하기'),
          ),
        ),
      ),
    );
  }
}
