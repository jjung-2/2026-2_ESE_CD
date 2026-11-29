import 'package:flutter/material.dart';

import 'core/settings.dart';
import 'data/hazard_repository.dart';
import 'data/report_queue.dart';
import 'ride/alert_log.dart';
import 'ride/alert_notifier.dart';
import 'ride/ride_controller.dart';
import 'ui/screens/map_screen.dart';

/// 앱 전체에서 같이 쓰는 것들을 한 번에 만들어 화면에 넘긴다.
class AppServices {
  AppServices._({required this.settings, required this.repo, required this.log, required this.ride});

  final AppSettings settings;
  final HazardRepository repo;
  final AlertLog log;
  final RideController ride;

  static Future<AppServices> create() async {
    final settings = await AppSettings.load();
    final repo = HazardRepository(settings: settings, queue: await ReportQueue.load());
    final log = await AlertLog.load();
    final ride = RideController(repo: repo, settings: settings, log: log, notifier: AlertNotifier(settings));
    return AppServices._(settings: settings, repo: repo, log: log, ride: ride);
  }
}

class RoadHazardApp extends StatelessWidget {
  const RoadHazardApp({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '노면 위험 지도',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF1F3864),
        useMaterial3: true,
      ),
      home: MapScreen(services: services),
    );
  }
}
