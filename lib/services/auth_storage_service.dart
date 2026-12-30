import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/attendance_record.dart';
import '../models/payroll_models.dart';
import '../models/user_account.dart';

class LoginResult {
  final UserAccount? user;
  final String? errorMessage;

  const LoginResult({this.user, this.errorMessage});
}

class ActionResult {
  final bool success;
  final String message;

  const ActionResult({required this.success, required this.message});
}

class _ApiResponse {
  final int statusCode;
  final String body;

  const _ApiResponse(this.statusCode, this.body);
}

class AuthStorageService {
  static const String _keyLoggedInUser = 'logged_in_username';
  static const String _keyServerBaseUrl = 'api_server_base_url_v1';

  static String get defaultBaseUrl =>
      Platform.isAndroid ? 'http://10.0.2.2:5000' : 'http://127.0.0.1:5000';

  static const List<UserAccount> defaultSeedAccounts = [
    UserAccount(
      username: 'sv001',
      password: '123456',
      fullName: 'Nguyễn Văn An',
      studentCode: 'SV2026001',
      role: 'Công nhân / Sinh viên',
      hourlyRate: 50000,
    ),
    UserAccount(
      username: 'sv002',
      password: '123456',
      fullName: 'Trần Thị Bình',
      studentCode: 'SV2026002',
      role: 'Công nhân / Sinh viên',
      hourlyRate: 55000,
    ),
    UserAccount(
      username: 'ql001',
      password: '123456',
      fullName: 'Phạm Quốc Hùng',
      studentCode: 'QL001',
      role: 'Quản lý',
      hourlyRate: 80000,
    ),
    UserAccount(
      username: 'admin',
      password: '123456',
      fullName: 'Lê Minh Tuấn',
      studentCode: 'AD001',
      role: 'Admin',
      hourlyRate: 100000,
    ),
  ];

  static List<UserAccount> get demoAccounts => defaultSeedAccounts;

  Future<String> getBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_keyServerBaseUrl)?.trim();
    if (saved != null && saved.isNotEmpty) {
      return saved.endsWith('/') ? saved.substring(0, saved.length - 1) : saved;
    }
    return defaultBaseUrl;
  }

  Future<void> setBaseUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    var cleaned = url.trim();
    if (cleaned.isEmpty) {
      await prefs.remove(_keyServerBaseUrl);
      return;
    }
    if (!cleaned.startsWith('http://') && !cleaned.startsWith('https://')) {
      cleaned = 'http://$cleaned';
    }
    while (cleaned.endsWith('/')) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    await prefs.setString(_keyServerBaseUrl, cleaned);
  }

  Future<bool> checkServerConnection() async {
    try {
      final res = await _request('GET', '/api/payroll/config');
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<_ApiResponse> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
  }) async {
    final baseUrl = await getBaseUrl();
    final baseUri = Uri.parse('$baseUrl$path');
    final uri = (query != null && query.isNotEmpty)
        ? baseUri.replace(queryParameters: query)
        : baseUri;

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6);
    try {
      final req = await client
          .openUrl(method, uri)
          .timeout(const Duration(seconds: 10));
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(body)));
      }
      final resp = await req.close().timeout(const Duration(seconds: 10));
      final respBody = await utf8.decoder
          .bind(resp)
          .join()
          .timeout(const Duration(seconds: 10));
      return _ApiResponse(resp.statusCode, respBody);
    } finally {
      client.close(force: true);
    }
  }

  ActionResult _parseActionResult(
    _ApiResponse res, {
    String fallbackSuccess = 'Thao tác thành công.',
    String fallbackError = 'Thao tác thất bại.',
  }) {
    if (res.body.isNotEmpty) {
      try {
        final map = jsonDecode(res.body);
        if (map is Map<String, dynamic> && map.containsKey('success')) {
          return ActionResult(
            success: map['success'] == true,
            message: (map['message'] as String?) ??
                (map['success'] == true ? fallbackSuccess : fallbackError),
          );
        }
      } catch (_) {}
    }
    final ok = res.statusCode >= 200 && res.statusCode < 300;
    return ActionResult(
      success: ok,
      message: ok ? fallbackSuccess : '$fallbackError (HTTP ${res.statusCode})',
    );
  }

  Future<String> _connectionErrorMessage() async {
    final baseUrl = await getBaseUrl();
    return 'Không kết nối được Backend ($baseUrl). Hãy bật Visual Studio (F5) hoặc kiểm tra IP LAN.';
  }

  // ==================== ĐĂNG NHẬP & PHIÊN ====================

  Future<List<UserAccount>> getAllAccounts({bool includeDeleted = false}) async {
    try {
      final res = await _request(
        'GET',
        '/api/users',
        query: {'includeDeleted': includeDeleted.toString()},
      );
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as List<dynamic>;
        return decoded
            .map((e) => UserAccount.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<LoginResult> loginWithStatus(String username, String password) async {
    try {
      final res = await _request(
        'POST',
        '/api/auth/login',
        body: {
          'username': username.trim(),
          'password': password,
        },
      );
      if (res.statusCode == 200 && res.body.isNotEmpty) {
        final map = Map<String, dynamic>.from(jsonDecode(res.body) as Map);
        final rawUser = map['user'];
        final errorMsg = map['errorMessage'] as String?;
        if (rawUser is Map) {
          final user = UserAccount.fromJson(Map<String, dynamic>.from(rawUser));
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_keyLoggedInUser, user.username);
          return LoginResult(user: user);
        }
        return LoginResult(
          errorMessage: errorMsg ?? 'Sai tên đăng nhập hoặc mật khẩu!',
        );
      }
      return LoginResult(
        errorMessage: 'Lỗi máy chủ Backend (HTTP ${res.statusCode}).',
      );
    } catch (_) {
      return LoginResult(errorMessage: await _connectionErrorMessage());
    }
  }

  Future<UserAccount?> login(String username, String password) async {
    final res = await loginWithStatus(username, password);
    return res.user;
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyLoggedInUser);
  }

  Future<UserAccount?> getCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final username = prefs.getString(_keyLoggedInUser);
    if (username == null) return null;
    final profile = await getUserProfile(username);
    if (profile == null || profile.isLocked || profile.isDeleted) {
      if (profile != null) {
        await prefs.remove(_keyLoggedInUser);
      }
      return null;
    }
    return profile;
  }

  Future<UserAccount?> getUserProfile(String username) async {
    try {
      final encoded = Uri.encodeComponent(username.trim());
      final res = await _request('GET', '/api/users/$encoded');
      if (res.statusCode == 200 && res.body.isNotEmpty) {
        return UserAccount.fromJson(
          Map<String, dynamic>.from(jsonDecode(res.body) as Map),
        );
      }
    } catch (_) {}
    return null;
  }

  // ==================== FACE ID (CSDL KHUÔN MẶT) ====================

  Future<String> saveFacePhoto(String key, String sourcePath) async {
    final dir = await getApplicationDocumentsDirectory();
    final facesDir = Directory('${dir.path}/faces');
    if (!await facesDir.exists()) {
      await facesDir.create(recursive: true);
    }
    final safeKey = key.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final targetPath =
        '${facesDir.path}/${safeKey}_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await File(sourcePath).copy(targetPath);
    return targetPath;
  }

  Future<UserAccount?> updateUserFaceTemplates({
    required String username,
    required List<List<double>> embeddings,
    String? faceImagePath,
  }) async {
    String? persistedPhoto;
    if (faceImagePath != null && faceImagePath.isNotEmpty) {
      persistedPhoto = await saveFacePhoto('face_$username', faceImagePath);
    }

    try {
      final encoded = Uri.encodeComponent(username.trim());
      final res = await _request(
        'PUT',
        '/api/users/$encoded/face',
        body: {
          'faceEmbeddings': embeddings,
          'faceImagePath': persistedPhoto,
        },
      );
      if (res.statusCode == 200 && res.body.isNotEmpty) {
        return UserAccount.fromJson(
          Map<String, dynamic>.from(jsonDecode(res.body) as Map),
        );
      }
    } catch (_) {}
    return null;
  }

  Future<ActionResult> clearUserFaceTemplates(String username) async {
    try {
      final encoded = Uri.encodeComponent(username.trim());
      final res = await _request('DELETE', '/api/users/$encoded/face');
      return _parseActionResult(
        res,
        fallbackSuccess: 'Đã xóa dữ liệu khuôn mặt.',
        fallbackError: 'Không thể xóa dữ liệu khuôn mặt.',
      );
    } catch (_) {
      return ActionResult(
        success: false,
        message: await _connectionErrorMessage(),
      );
    }
  }

  Future<List<UserAccount>> getEnrolledFaceAccounts() async {
    try {
      final res = await _request('GET', '/api/users/enrolled');
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as List<dynamic>;
        return decoded
            .map((e) => UserAccount.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  // ==================== QUẢN LÝ TÀI KHOẢN ====================

  Future<ActionResult> addAccount(UserAccount newAccount) async {
    try {
      final res = await _request(
        'POST',
        '/api/users',
        body: newAccount.toJson(),
      );
      return _parseActionResult(
        res,
        fallbackSuccess: 'Đã thêm tài khoản mới thành công.',
        fallbackError: 'Không thể thêm tài khoản.',
      );
    } catch (_) {
      return ActionResult(
        success: false,
        message: await _connectionErrorMessage(),
      );
    }
  }

  Future<ActionResult> updateAccount(UserAccount updated) async {
    try {
      final encoded = Uri.encodeComponent(updated.username.trim());
      final res = await _request(
        'PUT',
        '/api/users/$encoded',
        body: updated.toJson(),
      );
      return _parseActionResult(
        res,
        fallbackSuccess: 'Đã cập nhật thông tin tài khoản.',
        fallbackError: 'Không thể cập nhật tài khoản.',
      );
    } catch (_) {
      return ActionResult(
        success: false,
        message: await _connectionErrorMessage(),
      );
    }
  }

  Future<ActionResult> setAccountLock({
    required String targetUsername,
    required String currentAdminUsername,
    required bool lock,
    String? reason,
  }) async {
    try {
      final encoded = Uri.encodeComponent(targetUsername.trim());
      final res = await _request(
        'PUT',
        '/api/users/$encoded/lock',
        body: {
          'lock': lock,
          'reason': reason?.trim(),
          'currentAdminUsername': currentAdminUsername,
        },
      );
      return _parseActionResult(
        res,
        fallbackSuccess: lock
            ? 'Đã khóa tài khoản $targetUsername.'
            : 'Đã mở khóa tài khoản $targetUsername.',
        fallbackError: 'Không thể thay đổi trạng thái khóa tài khoản.',
      );
    } catch (_) {
      return ActionResult(
        success: false,
        message: await _connectionErrorMessage(),
      );
    }
  }

  Future<ActionResult> deleteAccountSafely({
    required String targetUsername,
    required String currentAdminUsername,
  }) async {
    try {
      final encoded = Uri.encodeComponent(targetUsername.trim());
      final res = await _request(
        'DELETE',
        '/api/users/$encoded',
        query: {'currentAdminUsername': currentAdminUsername},
      );
      return _parseActionResult(
        res,
        fallbackSuccess: 'Đã xóa tài khoản.',
        fallbackError: 'Không thể xóa tài khoản.',
      );
    } catch (_) {
      return ActionResult(
        success: false,
        message: await _connectionErrorMessage(),
      );
    }
  }

  // ==================== CHẤM CÔNG (KIOSK CHECK-IN / CHECK-OUT) ====================

  Future<void> addAttendanceRecord(AttendanceRecord record) async {
    final res = await _request(
      'POST',
      '/api/attendance',
      body: record.toJson(),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Lưu chấm công thất bại (HTTP ${res.statusCode}).');
    }
  }

  Future<void> updateAttendanceRecord(AttendanceRecord updated) async {
    final encoded = Uri.encodeComponent(updated.id);
    final res = await _request(
      'PUT',
      '/api/attendance/$encoded',
      body: updated.toJson(),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Cập nhật chấm công thất bại (HTTP ${res.statusCode}).');
    }
  }

  Future<List<AttendanceRecord>> getAttendanceRecords({String? username}) async {
    try {
      final res = await _request(
        'GET',
        '/api/attendance',
        query: username != null ? {'username': username} : null,
      );
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as List<dynamic>;
        return decoded
            .map(
              (e) => AttendanceRecord.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList();
      }
    } catch (_) {}
    return [];
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// Tìm ca đang mở (đã Check-in hôm nay nhưng chưa Check-out) của nhân viên.
  Future<AttendanceRecord?> findOpenShiftToday(
    String username,
    DateTime now,
  ) async {
    final records = await getAttendanceRecords(username: username);
    for (final r in records) {
      if (_isSameDay(r.timestamp, now) && r.checkOutTime == null) {
        return r;
      }
    }
    return null;
  }

  /// Tìm lần chấm công gần nhất hôm nay (để chặn quét lặp ngoài ý muốn).
  Future<AttendanceRecord?> findLatestRecordToday(
    String username,
    DateTime now,
  ) async {
    final records = await getAttendanceRecords(username: username);
    for (final r in records) {
      if (_isSameDay(r.timestamp, now)) {
        return r;
      }
    }
    return null;
  }

  // ==================== KHÓA KỲ CÔNG, ĐƠN CHỈNH SỬA & CẤU HÌNH LƯƠNG ====================

  Future<Set<String>> getLockedPeriods() async {
    try {
      final res = await _request('GET', '/api/payroll/locks');
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as List<dynamic>;
        return decoded.map((e) => e.toString()).toSet();
      }
    } catch (_) {}
    return {};
  }

  Future<bool> isPeriodLocked(String periodKey) async {
    final locked = await getLockedPeriods();
    if (locked.contains(periodKey)) return true;
    if (periodKey.length >= 7 && locked.contains(periodKey.substring(0, 7))) {
      return true;
    }
    return false;
  }

  Future<void> setPeriodLocked(String periodKey, bool lock) async {
    await _request(
      'POST',
      '/api/payroll/locks',
      body: {'periodKey': periodKey, 'lock': lock},
    );
  }

  Future<PayrollConfig> getPayrollConfig() async {
    try {
      final res = await _request('GET', '/api/payroll/config');
      if (res.statusCode == 200 && res.body.isNotEmpty) {
        return PayrollConfig.fromJson(
          Map<String, dynamic>.from(jsonDecode(res.body) as Map),
        );
      }
    } catch (_) {}
    return const PayrollConfig();
  }

  Future<void> savePayrollConfig(PayrollConfig config) async {
    await _request(
      'PUT',
      '/api/payroll/config',
      body: config.toJson(),
    );
  }

  Future<List<AttendanceEditRequest>> getEditRequests() async {
    try {
      final res = await _request('GET', '/api/payroll/edit-requests');
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as List<dynamic>;
        return decoded
            .map(
              (e) => AttendanceEditRequest.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<void> submitEditRequest(AttendanceEditRequest request) async {
    final res = await _request(
      'POST',
      '/api/payroll/edit-requests',
      body: request.toJson(),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Gửi đơn chỉnh sửa thất bại (HTTP ${res.statusCode}).');
    }
  }

  Future<ActionResult> reviewEditRequest({
    required String requestId,
    required bool approve,
    String? adminNote,
  }) async {
    try {
      final encoded = Uri.encodeComponent(requestId);
      final res = await _request(
        'PUT',
        '/api/payroll/edit-requests/$encoded/review',
        body: {
          'approve': approve,
          'adminNote': adminNote?.trim(),
        },
      );
      return _parseActionResult(
        res,
        fallbackSuccess: approve
            ? 'Đã duyệt đơn và cập nhật thời gian chấm công!'
            : 'Đã từ chối đơn chỉnh sửa.',
        fallbackError: 'Không thể xử lý đơn chỉnh sửa.',
      );
    } catch (_) {
      return ActionResult(
        success: false,
        message: await _connectionErrorMessage(),
      );
    }
  }
}
