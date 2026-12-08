import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/attendance_record.dart';
import '../models/user_account.dart';

class AuthStorageService {
  static const String _keyLoggedInUser = 'logged_in_username';
  static const String _keyUserPrefix = 'user_profile_';
  static const String _keyAttendanceList = 'attendance_records';

  static const List<UserAccount> demoAccounts = [
    UserAccount(
      username: 'sv001',
      password: '123456',
      fullName: 'Nguyễn Văn An',
      studentCode: 'SV2026001',
      role: 'Sinh viên',
    ),
    UserAccount(
      username: 'sv002',
      password: '123456',
      fullName: 'Trần Thị Bình',
      studentCode: 'SV2026002',
      role: 'Sinh viên',
    ),
    UserAccount(
      username: 'admin',
      password: '123456',
      fullName: 'Lê Minh Tuấn',
      studentCode: 'GV001',
      role: 'Giảng viên',
    ),
  ];

  Future<UserAccount?> login(String username, String password) async {
    final normalized = username.trim().toLowerCase();
    final match = demoAccounts.where(
      (u) => u.username.toLowerCase() == normalized && u.password == password,
    );
    if (match.isEmpty) return null;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLoggedInUser, match.first.username);
    return getUserProfile(match.first.username);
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
    final baseMatch = demoAccounts.where((u) => u.username == username);
    if (baseMatch.isEmpty) return null;
    final base = baseMatch.first;

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_keyUserPrefix$username');
    if (raw == null) return base;

    try {
      final saved = UserAccount.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      final pathExists = saved.faceImagePath != null &&
          await File(saved.faceImagePath!).exists();
      return base.copyWith(
        faceImagePath: pathExists ? saved.faceImagePath : null,
        faceSignature: pathExists ? saved.faceSignature : null,
      );
    } catch (_) {
      return base;
    }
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

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_keyUserPrefix${user.username}',
      jsonEncode(updated.toJson()),
    );
    return updated;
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
    final prefs = await SharedPreferences.getInstance();
    final list = await getAttendanceRecords();
    list.insert(0, record);
    await prefs.setString(
      _keyAttendanceList,
      jsonEncode(list.map((e) => e.toJson()).toList()),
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
}
