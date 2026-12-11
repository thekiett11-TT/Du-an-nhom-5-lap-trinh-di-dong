import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/attendance_config.dart';
import '../models/attendance_record.dart';
import '../models/user_account.dart';
import 'pin_auth_service.dart';

class LoginResult {
  final UserAccount? user;
  final String? errorMessage;

  const LoginResult({this.user, this.errorMessage});

  bool get isSuccess => user != null;
}

class AuthStorageService {
  static const String _keyLoggedInUser = 'logged_in_username';
  static const String _keyUserPrefix = 'user_profile_';
  static const String _keyCustomAccounts = 'custom_user_accounts';
  static const String _keyDeletedBuiltIns = 'deleted_builtin_accounts';
  static const String _keyAttendanceList = 'attendance_records';
  static const String _keyAttendanceConfig = 'attendance_system_config';

  /// Mã 4 số mặc định cho từng tài khoản mẫu (tự động hiển thị trên tài khoản Quản lý).
  static const Map<String, String> defaultDemoPins = {
    'admin': '1111',
    'quanly': '2468',
    'nv005': '2026',
    'cn001': '4821',
    'hs001': '7395',
    'sv001': '1234',
  };

  /// Danh sách tài khoản mẫu đầy đủ 3 nhóm quyền: Admin, Quản lý, Nhân viên / Công nhân / Học sinh / Sinh viên.
  static List<UserAccount> get demoAccounts => [
        UserAccount(
          username: 'admin',
          password: '123456',
          fullName: 'Lê Minh Tuấn',
          studentCode: 'AD001',
          role: UserAccount.roleAdmin,
          department: 'Quản trị Hệ thống',
          pinHash: PinAuthService.hashPin('admin', defaultDemoPins['admin']!),
          managedPinCode: defaultDemoPins['admin'],
        ),
        UserAccount(
          username: 'quanly',
          password: '123456',
          fullName: 'Phạm Quốc Bảo',
          studentCode: 'QL001',
          role: UserAccount.roleManager,
          department: 'Ban Quản lý Chấm công',
          pinHash: PinAuthService.hashPin('quanly', defaultDemoPins['quanly']!),
          managedPinCode: defaultDemoPins['quanly'],
        ),
        UserAccount(
          username: 'nv005',
          password: '123456',
          fullName: 'Hoàng Minh Đức',
          studentCode: 'NV2026_05',
          role: UserAccount.roleEmployee,
          department: 'Phòng Kỹ thuật',
          pinHash: PinAuthService.hashPin('nv005', defaultDemoPins['nv005']!),
          managedPinCode: defaultDemoPins['nv005'],
        ),
        UserAccount(
          username: 'cn001',
          password: '123456',
          fullName: 'Nguyễn Văn Hùng',
          studentCode: 'CN2026_01',
          role: UserAccount.roleWorker,
          department: 'Xưởng Sản xuất A',
          pinHash: PinAuthService.hashPin('cn001', defaultDemoPins['cn001']!),
          managedPinCode: defaultDemoPins['cn001'],
        ),
        UserAccount(
          username: 'hs001',
          password: '123456',
          fullName: 'Trần Thị Bình',
          studentCode: 'HS2026_01',
          role: UserAccount.roleStudent,
          department: 'Lớp 12A1',
          pinHash: PinAuthService.hashPin('hs001', defaultDemoPins['hs001']!),
          managedPinCode: defaultDemoPins['hs001'],
        ),
        UserAccount(
          username: 'sv001',
          password: '123456',
          fullName: 'Nguyễn Văn An',
          studentCode: 'SV2026001',
          role: UserAccount.roleUniversityStudent,
          department: 'Lớp Lập trình Di động',
          pinHash: PinAuthService.hashPin('sv001', defaultDemoPins['sv001']!),
          managedPinCode: defaultDemoPins['sv001'],
        ),
      ];

  static bool isBuiltInAccount(String username) {
    final lower = username.trim().toLowerCase();
    return demoAccounts.any((u) => u.username.toLowerCase() == lower);
  }

  static bool isProtectedRootAdmin(String username) {
    return username.trim().toLowerCase() == 'admin';
  }

  /// Trả về toàn bộ danh sách tài khoản hiện có (trừ tài khoản đã bị Admin xóa).
  Future<List<UserAccount>> getAllAccounts() async {
    final prefs = await SharedPreferences.getInstance();
    final deletedBuiltIns = _readDeletedBuiltIns(prefs);
    final customAccounts = _readCustomAccounts(prefs);

    final map = <String, UserAccount>{};
    for (final base in demoAccounts) {
      final key = base.username.toLowerCase();
      if (deletedBuiltIns.contains(key)) continue;
      map[key] = await _mergeSavedProfile(prefs, base);
    }
    for (final custom in customAccounts) {
      final key = custom.username.toLowerCase();
      map[key] = await _mergeSavedProfile(prefs, custom);
    }
    return map.values.toList();
  }

  Set<String> _readDeletedBuiltIns(SharedPreferences prefs) {
    final list = prefs.getStringList(_keyDeletedBuiltIns) ?? [];
    return list.map((e) => e.toLowerCase()).toSet();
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
        managedPinCode: saved.managedPinCode ?? base.managedPinCode,
        requireDualFactor: saved.requireDualFactor,
        isLocked: saved.isLocked,
      );
    } catch (_) {
      return base;
    }
  }

  /// Đăng nhập chi tiết (kiểm tra cả trạng thái tài khoản bị Admin khóa).
  Future<LoginResult> loginDetailed(String username, String password) async {
    final normalized = username.trim().toLowerCase();
    final allAccounts = await getAllAccounts();
    final match = allAccounts.where(
      (u) => u.username.toLowerCase() == normalized && u.password == password,
    );
    if (match.isEmpty) {
      return const LoginResult(
        errorMessage: 'Sai tên đăng nhập hoặc mật khẩu!',
      );
    }

    final user = match.first;
    if (user.isLocked) {
      return const LoginResult(
        errorMessage:
            'Tài khoản này đang bị Admin khóa! Vui lòng liên hệ Admin để mở khóa.',
      );
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLoggedInUser, user.username);
    return LoginResult(user: user);
  }

  Future<UserAccount?> login(String username, String password) async {
    final result = await loginDetailed(username, password);
    return result.user;
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyLoggedInUser);
  }

  Future<UserAccount?> getCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final username = prefs.getString(_keyLoggedInUser);
    if (username == null) return null;
    final user = await getUserProfile(username);
    if (user == null || user.isLocked) {
      await logout();
      return null;
    }
    return user;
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

  /// Điểm nối 1: Tra cứu nhanh nhân viên/công nhân/học sinh theo mã thẻ hoặc username.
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

  /// Tạo mã 4 số ngẫu nhiên (1000–9999) tự động hiển thị trên tài khoản Quản lý.
  static String generateRandomPin4Digits() {
    final code = 1000 + Random.secure().nextInt(9000);
    return code.toString();
  }

  /// Admin thêm tài khoản mới (tự sinh mã 4 số nếu không nhập).
  Future<UserAccount> createAccount({
    required String username,
    required String password,
    required String fullName,
    required String studentCode,
    required String role,
    required String department,
    String? pin4Digits,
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

    final resolvedPin = (pin4Digits == null || pin4Digits.trim().isEmpty)
        ? generateRandomPin4Digits()
        : pin4Digits.trim();

    if (!PinAuthService.isValidPinFormat(resolvedPin)) {
      throw Exception('Mã PIN phải gồm đúng 4 chữ số.');
    }

    final account = UserAccount(
      username: cleanUsername,
      password: password.trim(),
      fullName: fullName.trim(),
      studentCode: studentCode.trim().toUpperCase(),
      role: role,
      department: department.trim().isEmpty ? 'Phòng Nhân sự' : department.trim(),
      pinHash: PinAuthService.hashPin(cleanUsername, resolvedPin),
      managedPinCode: resolvedPin,
      requireDualFactor: requireDualFactor,
      isLocked: false,
    );

    final prefs = await SharedPreferences.getInstance();
    // Nếu trước đó username này là tài khoản mẫu từng bị xóa thì gỡ khỏi danh sách xóa
    final deleted = _readDeletedBuiltIns(prefs);
    if (deleted.remove(cleanUsername)) {
      await prefs.setStringList(_keyDeletedBuiltIns, deleted.toList());
    }

    if (!isBuiltInAccount(cleanUsername)) {
      final custom = _readCustomAccounts(prefs);
      custom.add(account);
      await _writeCustomAccounts(prefs, custom);
    }
    await prefs.setString(
      '$_keyUserPrefix${account.username}',
      jsonEncode(account.toJson()),
    );
    return account;
  }

  /// Admin chỉnh sửa thông tin bất kỳ tài khoản nào.
  Future<UserAccount> updateAccountInfo({
    required UserAccount target,
    required String fullName,
    required String studentCode,
    required String role,
    required String department,
    String? newPassword,
    bool? requireDualFactor,
    bool? isLocked,
  }) async {
    final all = await getAllAccounts();
    final codeConflict = all.any(
      (u) =>
          u.username.toLowerCase() != target.username.toLowerCase() &&
          u.studentCode.toLowerCase() == studentCode.trim().toLowerCase(),
    );
    if (codeConflict) {
      throw Exception('Mã nhân sự "$studentCode" đã thuộc về tài khoản khác!');
    }

    final updated = target.copyWith(
      fullName: fullName.trim(),
      studentCode: studentCode.trim().toUpperCase(),
      role: isProtectedRootAdmin(target.username) ? UserAccount.roleAdmin : role,
      department: department.trim(),
      password: (newPassword != null && newPassword.trim().isNotEmpty)
          ? newPassword.trim()
          : target.password,
      requireDualFactor: requireDualFactor ?? target.requireDualFactor,
      isLocked: isProtectedRootAdmin(target.username)
          ? false
          : (isLocked ?? target.isLocked),
    );

    return saveUserProfile(updated);
  }

  /// Admin khóa hoặc mở khóa tài khoản.
  Future<UserAccount> setAccountLocked({
    required UserAccount user,
    required bool isLocked,
  }) async {
    if (isProtectedRootAdmin(user.username) && isLocked) {
      throw Exception('Không thể khóa tài khoản Admin gốc!');
    }
    final updated = user.copyWith(isLocked: isLocked);
    return saveUserProfile(updated);
  }

  /// Admin xóa tài khoản (không cho xóa tài khoản Admin gốc).
  Future<bool> deleteAccount(String username) async {
    final clean = username.trim().toLowerCase();
    if (isProtectedRootAdmin(clean)) return false;

    final prefs = await SharedPreferences.getInstance();
    if (isBuiltInAccount(clean)) {
      final deleted = _readDeletedBuiltIns(prefs)..add(clean);
      await prefs.setStringList(_keyDeletedBuiltIns, deleted.toList());
      await prefs.remove('$_keyUserPrefix$clean');
      return true;
    }

    final custom = _readCustomAccounts(prefs);
    final beforeLen = custom.length;
    custom.removeWhere((u) => u.username.toLowerCase() == clean);
    if (custom.length == beforeLen) return false;
    await _writeCustomAccounts(prefs, custom);
    await prefs.remove('$_keyUserPrefix$clean');
    return true;
  }

  Future<bool> deleteCustomAccount(String username) => deleteAccount(username);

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

  /// Cập nhật mã 4 số (đồng bộ cả hash SHA-256 lẫn mã hiển thị cho Quản lý).
  Future<UserAccount> updateUserPin({
    required UserAccount user,
    required String newPin,
  }) async {
    if (!PinAuthService.isValidPinFormat(newPin)) {
      throw Exception('Mã PIN phải gồm đúng 4 chữ số.');
    }
    final cleanPin = newPin.trim();
    final updated = user.copyWith(
      pinHash: PinAuthService.hashPin(user.username, cleanPin),
      managedPinCode: cleanPin,
    );
    return saveUserProfile(updated);
  }

  /// Quản lý tạo lại mã 4 số ngẫu nhiên mới cho tài khoản.
  Future<UserAccount> regenerateManagedPin(UserAccount user) async {
    final newPin = generateRandomPin4Digits();
    return updateUserPin(user: user, newPin: newPin);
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

  /// Tự động đề xuất loại chấm công tiếp theo trong ngày:
  /// Chưa vào hoặc lượt gần nhất là Ra ca → đề xuất Vào ca (`CHECK_IN`);
  /// Lượt gần nhất trong ngày là Vào ca → đề xuất Ra ca (`CHECK_OUT`).
  Future<String> getRecommendedCheckType(
    String username, {
    DateTime? now,
  }) async {
    final targetDay = now ?? DateTime.now();
    final userRecords = await getAttendanceRecords(username: username);
    final todayRecords = userRecords.where((r) {
      return r.timestamp.year == targetDay.year &&
          r.timestamp.month == targetDay.month &&
          r.timestamp.day == targetDay.day;
    }).toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

    if (todayRecords.isEmpty) return AttendanceRecord.checkTypeIn;
    return todayRecords.last.isCheckIn
        ? AttendanceRecord.checkTypeOut
        : AttendanceRecord.checkTypeIn;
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

  Future<bool> hasCheckedInSession(
    String username,
    String sessionId, {
    String? checkType,
  }) async {
    final records = await getAttendanceRecords(username: username);
    return records.any(
      (r) =>
          r.sessionId == sessionId &&
          (checkType == null || r.checkType == checkType),
    );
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
