import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/attendance_config.dart';
import '../models/attendance_record.dart';
import '../models/user_account.dart';
import 'pin_auth_service.dart';

class AuthStorageService {
  static const String _keyLoggedInUser = 'logged_in_username';
  static const String _keyUserPrefix = 'user_profile_';
  static const String _keyCustomAccounts = 'custom_user_accounts';
  static const String _keyAttendanceList = 'attendance_records';
  static const String _keyAttendanceConfig = 'attendance_system_config';

  /// Mã PIN mặc định cho từng tài khoản mẫu (dùng để khởi tạo hash SHA-256).
  static const Map<String, String> defaultDemoPins = {
    'quanly': '2468',
    'admin': '1111',
    'nv005': '2026',
    'sv001': '1234',
    'sv002': '1234',
  };

  /// Danh sách tài khoản mẫu tích hợp sẵn (bao gồm tài khoản Quản lý).
  static List<UserAccount> get demoAccounts => [
        UserAccount(
          username: 'quanly',
          password: '123456',
          fullName: 'Phạm Quốc Bảo',
          studentCode: 'QL001',
          role: 'Quản lý',
          department: 'Ban Quản trị Hệ thống',
          pinHash: PinAuthService.hashPin('quanly', defaultDemoPins['quanly']!),
        ),
        UserAccount(
          username: 'admin',
          password: '123456',
          fullName: 'Lê Minh Tuấn',
          studentCode: 'GV001',
          role: 'Giảng viên',
          department: 'Khoa CNTT',
          pinHash: PinAuthService.hashPin('admin', defaultDemoPins['admin']!),
        ),
        UserAccount(
          username: 'nv005',
          password: '123456',
          fullName: 'Hoàng Minh Đức',
          studentCode: 'NV2026_05',
          role: 'Nhân viên',
          department: 'Phòng Kỹ thuật',
          pinHash: PinAuthService.hashPin('nv005', defaultDemoPins['nv005']!),
        ),
        UserAccount(
          username: 'sv001',
          password: '123456',
          fullName: 'Nguyễn Văn An',
          studentCode: 'SV2026001',
          role: 'Sinh viên',
          department: 'Lớp Lập trình Di động',
          pinHash: PinAuthService.hashPin('sv001', defaultDemoPins['sv001']!),
        ),
        UserAccount(
          username: 'sv002',
          password: '123456',
          fullName: 'Trần Thị Bình',
          studentCode: 'SV2026002',
          role: 'Sinh viên',
          department: 'Lớp Lập trình Di động',
          pinHash: PinAuthService.hashPin('sv002', defaultDemoPins['sv002']!),
        ),
      ];

  static bool isBuiltInAccount(String username) {
    final lower = username.trim().toLowerCase();
    return demoAccounts.any((u) => u.username.toLowerCase() == lower);
  }

  /// Trả về toàn bộ danh sách tài khoản (mặc định + do Quản lý tạo thêm), đã gộp thông tin cập nhật cục bộ.
  Future<List<UserAccount>> getAllAccounts() async {
    final prefs = await SharedPreferences.getInstance();
    final customAccounts = _readCustomAccounts(prefs);

    final map = <String, UserAccount>{};
    for (final base in demoAccounts) {
      map[base.username.toLowerCase()] = await _mergeSavedProfile(prefs, base);
    }
    for (final custom in customAccounts) {
      map[custom.username.toLowerCase()] =
          await _mergeSavedProfile(prefs, custom);
    }
    return map.values.toList();
  }

  List<UserAccount> _readCustomAccounts(SharedPreferences prefs) {
    final raw = prefs.getString(_keyCustomAccounts);
    if (raw == null) return [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((e) => UserAccount.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeCustomAccounts(
    SharedPreferences prefs,
    List<UserAccount> accounts,
  ) async {
    await prefs.setString(
      _keyCustomAccounts,
      jsonEncode(accounts.map((e) => e.toJson()).toList()),
    );
  }

  Future<UserAccount> _mergeSavedProfile(
    SharedPreferences prefs,
    UserAccount base,
  ) async {
    final raw = prefs.getString('$_keyUserPrefix${base.username}');
    if (raw == null) return base;

    try {
      final saved =
          UserAccount.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      final pathExists = saved.faceImagePath != null &&
          await File(saved.faceImagePath!).exists();

      return base.copyWith(
        password: saved.password,
        fullName: saved.fullName,
        studentCode: saved.studentCode,
        role: saved.role,
        department: saved.department,
        faceImagePath: pathExists ? saved.faceImagePath : null,
        clearFaceImage: !pathExists,
        faceSignature: pathExists ? saved.faceSignature : null,
        clearFaceSignature: !pathExists,
        pinHash: saved.pinHash ?? base.pinHash,
        requireDualFactor: saved.requireDualFactor,
      );
    } catch (_) {
      return base;
    }
  }

  Future<UserAccount?> login(String username, String password) async {
    final normalized = username.trim().toLowerCase();
    final allAccounts = await getAllAccounts();
    final match = allAccounts.where(
      (u) => u.username.toLowerCase() == normalized && u.password == password,
    );
    if (match.isEmpty) return null;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLoggedInUser, match.first.username);
    return match.first;
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyLoggedInUser);
  }

  Future<UserAccount?> getCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final username = prefs.getString(_keyLoggedInUser);
    if (username == null) return null;
    return getUserProfile(username);
  }

  Future<UserAccount?> getUserProfile(String username) async {
    final normalized = username.trim().toLowerCase();
    final all = await getAllAccounts();
    for (final acc in all) {
      if (acc.username.toLowerCase() == normalized) {
        return acc;
      }
    }
    return null;
  }

  /// Điểm nối 1: Tra cứu nhanh nhân viên/sinh viên từ Local Cache theo mã thẻ (NV2026_05, SV2026001) hoặc username.
  Future<UserAccount?> findUserByCodeOrUsername(String query) async {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    final all = await getAllAccounts();
    for (final acc in all) {
      if (acc.studentCode.toLowerCase() == normalized ||
          acc.username.toLowerCase() == normalized) {
        return acc;
      }
    }
    return null;
  }

  /// Tạo tài khoản mới (dành cho Quản lý).
  Future<UserAccount> createAccount({
    required String username,
    required String password,
    required String fullName,
    required String studentCode,
    required String role,
    required String department,
    required String pin4Digits,
    bool requireDualFactor = false,
  }) async {
    final cleanUsername = username.trim().toLowerCase();
    final all = await getAllAccounts();
    if (all.any((u) => u.username.toLowerCase() == cleanUsername)) {
      throw Exception('Tên đăng nhập "$cleanUsername" đã tồn tại!');
    }
    if (all.any(
      (u) => u.studentCode.toLowerCase() == studentCode.trim().toLowerCase(),
    )) {
      throw Exception('Mã nhân sự "$studentCode" đã được sử dụng!');
    }
    if (!PinAuthService.isValidPinFormat(pin4Digits)) {
      throw Exception('Mã PIN phải gồm đúng 4 chữ số.');
    }

    final account = UserAccount(
      username: cleanUsername,
      password: password.trim(),
      fullName: fullName.trim(),
      studentCode: studentCode.trim().toUpperCase(),
      role: role,
      department: department.trim().isEmpty ? 'Phòng Nhân sự' : department.trim(),
      pinHash: PinAuthService.hashPin(cleanUsername, pin4Digits),
      requireDualFactor: requireDualFactor,
    );

    final prefs = await SharedPreferences.getInstance();
    final custom = _readCustomAccounts(prefs);
    custom.add(account);
    await _writeCustomAccounts(prefs, custom);
    await prefs.setString(
      '$_keyUserPrefix${account.username}',
      jsonEncode(account.toJson()),
    );
    return account;
  }

  /// Xóa tài khoản tự tạo (không xóa các tài khoản mặc định hệ thống).
  Future<bool> deleteCustomAccount(String username) async {
    if (isBuiltInAccount(username)) return false;
    final prefs = await SharedPreferences.getInstance();
    final custom = _readCustomAccounts(prefs);
    final beforeLen = custom.length;
    custom.removeWhere(
      (u) => u.username.toLowerCase() == username.trim().toLowerCase(),
    );
    if (custom.length == beforeLen) return false;
    await _writeCustomAccounts(prefs, custom);
    await prefs.remove('$_keyUserPrefix$username');
    return true;
  }

  Future<UserAccount> saveUserProfile(UserAccount updated) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_keyUserPrefix${updated.username}',
      jsonEncode(updated.toJson()),
    );

    if (!isBuiltInAccount(updated.username)) {
      final custom = _readCustomAccounts(prefs);
      final idx = custom.indexWhere(
        (u) => u.username.toLowerCase() == updated.username.toLowerCase(),
      );
      if (idx >= 0) {
        custom[idx] = updated;
        await _writeCustomAccounts(prefs, custom);
      }
    }
    return updated;
  }

  Future<UserAccount> updateUserPin({
    required UserAccount user,
    required String newPin,
  }) async {
    if (!PinAuthService.isValidPinFormat(newPin)) {
      throw Exception('Mã PIN phải gồm đúng 4 chữ số.');
    }
    final updated = user.copyWith(
      pinHash: PinAuthService.hashPin(user.username, newPin),
    );
    return saveUserProfile(updated);
  }

  Future<UserAccount> setUserDualFactor({
    required UserAccount user,
    required bool requireDualFactor,
  }) async {
    final updated = user.copyWith(requireDualFactor: requireDualFactor);
    return saveUserProfile(updated);
  }

  Future<UserAccount> saveUserFacePhoto({
    required UserAccount user,
    required File sourceFile,
    List<double>? faceSignature,
  }) async {
    final appDir = await getApplicationDocumentsDirectory();
    final facesDir = Directory('${appDir.path}/faces');
    if (!await facesDir.exists()) {
      await facesDir.create(recursive: true);
    }

    final destPath =
        '${facesDir.path}/${user.username}_face_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await sourceFile.copy(destPath);

    final updated = user.copyWith(
      faceImagePath: destPath,
      faceSignature: faceSignature,
    );

    return saveUserProfile(updated);
  }

  Future<String> saveCheckInPhoto(String username, File sourceFile) async {
    final appDir = await getApplicationDocumentsDirectory();
    final checkinsDir = Directory('${appDir.path}/checkins');
    if (!await checkinsDir.exists()) {
      await checkinsDir.create(recursive: true);
    }

    final destPath =
        '${checkinsDir.path}/${username}_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await sourceFile.copy(destPath);
    return destPath;
  }

  Future<void> addAttendanceRecord(AttendanceRecord record) async {
    final list = await getAttendanceRecords();
    list.insert(0, record);
    await saveAttendanceRecords(list);
  }

  Future<void> saveAttendanceRecords(List<AttendanceRecord> records) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyAttendanceList,
      jsonEncode(records.map((e) => e.toJson()).toList()),
    );
  }

  Future<List<AttendanceRecord>> getAttendanceRecords({String? username}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyAttendanceList);
    if (raw == null) return [];

    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final all = decoded
          .map((e) => AttendanceRecord.fromJson(e as Map<String, dynamic>))
          .toList();
      if (username == null) return all;
      return all.where((r) => r.username == username).toList();
    } catch (_) {
      return [];
    }
  }

  Future<bool> hasCheckedInSession(String username, String sessionId) async {
    final records = await getAttendanceRecords(username: username);
    return records.any((r) => r.sessionId == sessionId);
  }

  Future<AttendanceConfig> getConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyAttendanceConfig);
    if (raw == null) return const AttendanceConfig();
    try {
      return AttendanceConfig.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return const AttendanceConfig();
    }
  }

  Future<void> saveConfig(AttendanceConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAttendanceConfig, jsonEncode(config.toJson()));
  }
}
