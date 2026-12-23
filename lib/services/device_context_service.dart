import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

class DeviceLocationInfo {
  final double latitude;
  final double longitude;
  final double accuracy;
  final String provider;
  final DateTime timestamp;
  final String? address;

  const DeviceLocationInfo({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.provider,
    required this.timestamp,
    this.address,
  });

  String get coordinatesText =>
      '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';

  String get displayLabel {
    final cleanAddr = address?.trim();
    if (cleanAddr != null && cleanAddr.isNotEmpty) {
      return '$cleanAddr ($coordinatesText)';
    }
    return coordinatesText;
  }

  factory DeviceLocationInfo.fromJson(Map<String, dynamic> json) {
    final rawAddr = (json['address'] as String?)?.trim();
    return DeviceLocationInfo(
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      accuracy: (json['accuracy'] as num?)?.toDouble() ?? 999.0,
      provider: json['provider'] as String? ?? 'unknown',
      timestamp: json['timestamp'] != null
          ? DateTime.fromMillisecondsSinceEpoch(json['timestamp'] as int)
          : DateTime.now(),
      address: (rawAddr != null && rawAddr.isNotEmpty) ? rawAddr : null,
    );
  }
}

class DeviceContextService {
  DeviceContextService._();

  static final DeviceContextService instance = DeviceContextService._();

  static const MethodChannel _channel = MethodChannel(
    'com.example.demo_app_diem_danh/device_context',
  );

  Future<bool> ensureLocationPermission() async {
    var status = await Permission.locationWhenInUse.status;
    if (!status.isGranted) {
      status = await Permission.locationWhenInUse.request();
    }
    return status.isGranted;
  }

  Future<DeviceLocationInfo> getCurrentLocation() async {
    final granted = await ensureLocationPermission();
    if (!granted) {
      throw const DeviceContextException(
        'Vui lòng cấp quyền Vị trí (GPS) để ghi nhận tọa độ điểm danh.',
      );
    }

    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'getCurrentLocation',
      );
      if (raw == null) {
        throw const DeviceContextException(
          'Không lấy được tọa độ GPS từ thiết bị.',
        );
      }
      return DeviceLocationInfo.fromJson(Map<String, dynamic>.from(raw));
    } on PlatformException catch (e) {
      throw DeviceContextException(
        e.message ?? 'Không thể lấy vị trí GPS (${e.code}).',
      );
    }
  }

  /// Lấy vị trí GPS hiện tại để hiển thị (trả về null nếu chưa bật GPS hoặc từ chối quyền).
  Future<DeviceLocationInfo?> tryGetCurrentLocation() async {
    try {
      return await getCurrentLocation();
    } catch (_) {
      return null;
    }
  }
}

class DeviceContextException implements Exception {
  final String message;

  const DeviceContextException(this.message);

  @override
  String toString() => message;
}
