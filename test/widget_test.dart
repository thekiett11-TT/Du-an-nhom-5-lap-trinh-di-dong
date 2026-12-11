import 'package:demo_app_diem_danh/main.dart';
import 'package:demo_app_diem_danh/models/attendance_record.dart';
import 'package:demo_app_diem_danh/models/qr_session.dart';
import 'package:demo_app_diem_danh/services/auth_storage_service.dart';
import 'package:demo_app_diem_danh/services/mlkit_helper.dart';
import 'package:demo_app_diem_danh/services/pin_auth_service.dart';
import 'package:demo_app_diem_danh/services/scanner_service.dart';
import 'package:demo_app_diem_danh/services/sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('QrSession encodes and parses valid app QR payload', () {
    final now = DateTime.now();
    final session = QrSession(
      sessionId: 'SES-12345',
      title: 'Lớp Flutter Sáng',
      createdBy: 'admin',
      createdAt: now,
      expiresAt: now.add(const Duration(minutes: 30)),
    );

    final payload = session.toQrPayload();
    final parsed = QrSession.tryParse(payload);

    expect(parsed, isNotNull);
    expect(parsed!.sessionId, 'SES-12345');
    expect(parsed.title, 'Lớp Flutter Sáng');
    expect(parsed.isExpired, isFalse);
    expect(QrSession.tryParse('https://example.com'), isNull);
  });

  test('MlKitHelper face signature matching works within tolerance', () {
    final a = [0.6, 0.7, 0.7, 0.5, 0.9, 0.9];
    final close = [0.62, 0.72, 0.69, 0.51, 0.92, 0.89];
    final far = [1.2, 1.5, 0.3, 1.1, 1.8, 0.4];

    expect(MlKitHelper.isFaceSignatureMatch(a, close), isTrue);
    expect(MlKitHelper.isFaceSignatureMatch(a, far), isFalse);
  });

  test('PinAuthService hashes with SHA-256 and verifies 4-digit PIN', () {
    expect(PinAuthService.isValidPinFormat('2468'), isTrue);
    expect(PinAuthService.isValidPinFormat('123'), isFalse);
    expect(PinAuthService.isValidPinFormat('abcd'), isFalse);

    final hash1 = PinAuthService.hashPin('quanly', '2468');
    final hash2 = PinAuthService.hashPin('quanly', '2468');
    final hashOther = PinAuthService.hashPin('quanly', '9999');

    expect(hash1.length, 64);
    expect(hash1, equals(hash2));
    expect(hash1, isNot(equals(hashOther)));

    final manager = AuthStorageService.demoAccounts
        .firstWhere((u) => u.username == 'quanly');
    expect(PinAuthService.verifyPin(user: manager, inputPin: '2468'), isTrue);
    expect(PinAuthService.verifyPin(user: manager, inputPin: '0000'), isFalse);
  });

  test('ScannerService parses both session QR and employee QR/Barcode cards', () {
    final cardPayload = ScannerService.buildEmployeeCardPayload('NV2026_05');
    final qrCard = ScannerService.parseRawScan(
      rawValue: cardPayload,
      isQrFormat: true,
    );
    expect(qrCard, isNotNull);
    expect(qrCard!.isEmployeeCardScan, isTrue);
    expect(qrCard.scannedEmployeeCode, 'NV2026_05');
    expect(qrCard.identifyMethod, AttendanceRecord.identifyQrCode);

    final barcodeCard = ScannerService.parseRawScan(
      rawValue: 'NV2026_05',
      isQrFormat: false,
    );
    expect(barcodeCard, isNotNull);
    expect(barcodeCard!.identifyMethod, AttendanceRecord.identifyBarcode);
    expect(barcodeCard.scannedEmployeeCode, 'NV2026_05');
  });

  test('Manager account login, custom account creation, and Offline-First sync work', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = AuthStorageService();
    final syncService = SyncService(storage: storage);

    final manager = await storage.login('quanly', '123456');
    expect(manager, isNotNull);
    expect(manager!.isManager, isTrue);
    expect(manager.isSuperManager, isTrue);
    expect(manager.role, 'Quản lý');

    final created = await storage.createAccount(
      username: 'nv009',
      password: '123456',
      fullName: 'Phạm Thị Lan',
      studentCode: 'NV2026_09',
      role: 'Nhân viên',
      department: 'Kế toán',
      pin4Digits: '5678',
      requireDualFactor: true,
    );
    expect(created.requireDualFactor, isTrue);
    expect(PinAuthService.verifyPin(user: created, inputPin: '5678'), isTrue);

    final foundByCode = await storage.findUserByCodeOrUsername('NV2026_09');
    expect(foundByCode, isNotNull);
    expect(foundByCode!.username, 'nv009');

    // Submit 2 offline PIN records to verify Offline-First pending queue & anomaly detection
    final t1 = DateTime(2026, 12, 10, 8, 2, 15);
    final t2 = DateTime(2026, 12, 11, 8, 1, 10);

    final r1 = await syncService.submitAttendance(
      AttendanceRecord(
        id: 'ATT-1',
        username: 'nv009',
        fullName: 'Phạm Thị Lan',
        studentCode: 'NV2026_09',
        sessionId: 'SES-1',
        sessionTitle: 'Ca sáng 10/12',
        timestamp: t1,
        checkInPhotoPath: '',
        faceMatched: false,
        identifyMethod: AttendanceRecord.identifyBarcode,
        verifyMethod: AttendanceRecord.verifyPin4Digits,
        confidenceScore: 1.0,
        locationValid: true,
        deviceId: 'android_device_hash_test',
      ),
      overrideOnline: false,
    );
    expect(r1.isPendingSync, isTrue);

    await syncService.submitAttendance(
      AttendanceRecord(
        id: 'ATT-2',
        username: 'nv009',
        fullName: 'Phạm Thị Lan',
        studentCode: 'NV2026_09',
        sessionId: 'SES-2',
        sessionTitle: 'Ca sáng 11/12',
        timestamp: t2,
        checkInPhotoPath: '',
        faceMatched: false,
        identifyMethod: AttendanceRecord.identifyQrCode,
        verifyMethod: AttendanceRecord.verifyPin4Digits,
        confidenceScore: 1.0,
        locationValid: true,
        deviceId: 'android_device_hash_test',
      ),
      overrideOnline: false,
    );

    expect(await syncService.getPendingCount(), 2);

    final anomalies = await syncService.detectPinAnomalies(threshold: 2);
    expect(anomalies.length, 1);
    expect(anomalies.first.studentCode, 'NV2026_09');
    expect(anomalies.first.consecutivePinCount, 2);

    final syncRes = await syncService.syncPendingRecords(forceOnline: true);
    expect(syncRes.syncedCount, 2);
    expect(syncRes.remainingPending, 0);
    expect(await syncService.getPendingCount(), 0);
  });

  testWidgets('App shows login screen with manager account and navigates to Manager tab',
      (tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const DiemDanhApp());
    await tester.pumpAndSettle();

    expect(find.text('Điểm Danh QR & Face'), findsOneWidget);
    expect(find.text('quanly / 123456'), findsOneWidget);
    expect(find.text('sv001 / 123456'), findsOneWidget);

    // Quick-fill manager account & login
    await tester.ensureVisible(find.text('quanly / 123456'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('quanly / 123456'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Đăng nhập'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đăng nhập'));
    await tester.pumpAndSettle();

    // Manager sees the dedicated "Quản lý" navigation tab
    expect(find.text('Quản lý'), findsOneWidget);
    await tester.tap(find.text('Quản lý'));
    await tester.pumpAndSettle();

    expect(find.text('Bảng điều khiển Quản lý'), findsOneWidget);
  });
}
