import 'dart:async';
import 'dart:io';

import 'package:geolocator/geolocator.dart';

import 'digi_api.dart';

class VehicleLocationReporter {
  VehicleLocationReporter({this.interval = const Duration(seconds: 30)});

  final Duration interval;
  Timer? _timer;
  bool _sending = false;

  void start() {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    report();
    _timer ??= Timer.periodic(interval, (_) => report());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> report() async {
    if (_sending || Platform.environment.containsKey('FLUTTER_TEST')) return;
    _sending = true;
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      final api = await DigiApi.fromStore();
      if (!api.isLoggedIn) return;
      await api.reportLocation(
        latitude: position.latitude,
        longitude: position.longitude,
        accuracy: position.accuracy,
      );
    } catch (_) {
      // The next interval tries again. A missing fix should not stop the driver.
    } finally {
      _sending = false;
    }
  }
}
