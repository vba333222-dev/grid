import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

/// Service responsible for fetching high-accuracy GPS coordinates.
///
/// Handles runtime permission requests via [permission_handler]
/// and falls back gracefully when denied.
class LocationService {
  /// Request location permissions and return the current position.
  ///
  /// Returns `null` if permissions are denied or the service is disabled.
  Future<Position?> getCurrentPosition() async {
    // Check if location services are enabled at the OS level.
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return null;

    // Request permission via permission_handler for a unified API.
    final status = await Permission.locationWhenInUse.request();
    if (!status.isGranted) return null;

    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
    } catch (_) {
      return null;
    }
  }
}
