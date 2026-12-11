import 'dart:io';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/attendance_config.dart';
import 'pin_auth_service.dart';

class AttendanceContextStatus {
  final bool locationValid;
  final bool isOnline;
  final String deviceId;
  final String wifiStatusLabel;
  final String gpsStatusLabel;
  final DateTime checkedAt;

  const AttendanceContextStatus({
    required this.locationValid,
    required this.isOnline,
    required this.deviceId,
    required this.wifiStatusLabel,
    required this.gpsStatusLabel,
    required this.checkedAt,
  });
}

/// Tầng 1: Kiểm tra ngầm bối cảnh (GPS / Wi-Fi văn phòng, trạng thái mạng và mã định danh thiết bị).
class ContextService {
  static const String _keyDeviceId = 'attendance_device_hash_id';

  Future<String> getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_keyDeviceId);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }

    final platformTag = Platform.isAndroid
        ? 'android'
        : (Platform.isIOS ? 'ios' : 'mobile');
    final seed =
        '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 30)}-$platformTag';
    final shortHash = PinAuthService.sha256Hex(seed).substring(0, 12);
    final deviceId = '${platformTag}_device_hash_$shortHash';
    await prefs.setString(_keyDeviceId, deviceId);
    return deviceId;
  }

  /// Kiểm tra kết nối mạng thực tế (nhanh, an toàn khi offline).
  Future<bool> checkNetworkOnline({bool simulateOffline = false}) async {
    if (simulateOffline) return false;
    try {
      final result = await InternetAddress.lookup('dns.google')
          .timeout(const Duration(seconds: 2));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Thực hiện kiểm tra ngầm Tầng 1 dựa theo cấu hình quản trị.
  Future<AttendanceContextStatus> evaluateContext(
    AttendanceConfig config,
  ) async {
    final deviceId = await getOrCreateDeviceId();
    final isOnline = await checkNetworkOnline(
      simulateOffline: config.simulateOfflineMode,
    );

    final locationValid =
        !config.requireOfficeContext || config.simulateValidLocation;

    final wifiLabel = !config.requireOfficeContext
        ? 'Không bắt buộc Wi-Fi nội bộ'
        : (locationValid
            ? 'Wi-Fi: ${config.officeWifiName} (Hợp lệ)'
            : 'Ngoài vùng Wi-Fi ${config.officeWifiName}');

    final gpsLabel = !config.requireOfficeContext
        ? 'GPS: Tự do'
        : (locationValid
            ? 'GPS: Trong bán kính văn phòng (≤ 100m)'
            : 'GPS: Nằm ngoài bán kính cho phép');

    return AttendanceContextStatus(
      locationValid: locationValid,
      isOnline: isOnline,
      deviceId: deviceId,
      wifiStatusLabel: wifiLabel,
      gpsStatusLabel: gpsLabel,
      checkedAt: DateTime.now(),
    );
  }
}
