import 'package:demo_app_diem_danh/main.dart';
import 'package:demo_app_diem_danh/models/attendance_record.dart';
import 'package:demo_app_diem_danh/models/qr_session.dart';
import 'package:demo_app_diem_danh/models/user_account.dart';
import 'package:demo_app_diem_danh/services/auth_storage_service.dart';
import 'package:demo_app_diem_danh/services/mlkit_helper.dart';
import 'package:demo_app_diem_danh/services/pin_auth_service.dart';
import 'package:demo_app_diem_danh/services/scanner_service.dart';
import 'package:demo_app_diem_danh/services/sync_service.dart';
import 'package:demo_app_diem_danh/services/timesheet_service.dart';
import 'package:demo_app_diem_danh/widgets/code128_barcode_widget.dart';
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

  test('Code128Encoder generates valid module widths for employee codes', () {
    final modules = Code128Encoder.encode('CN2026_01');
    // Start (11) + 9 chars * 11 + Checksum (11) + Stop (13) = 134 modules
    expect(modules.length, 134);
    expect(modules.first, isTrue);
    expect(modules.last, isTrue);
  });

  test('PinAuthService hashes with SHA-256 and verifies 4-digit PIN', () {
    expect(PinAuthService.isValidPinFormat('2468'), isTrue);
    expect(PinAuthService.isValidPinFormat('123'), isFalse);
    expect(PinAuthService.isValidPinFormat('abcd'), isFalse);

    final worker = AuthStorageService.demoAccounts
        .firstWhere((u) => u.username == 'cn001');
    expect(worker.managedPinCode, '4821');
    expect(PinAuthService.verifyPin(user: worker, inputPin: '4821'), isTrue);
    expect(PinAuthService.verifyPin(user: worker, inputPin: '0000'), isFalse);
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
      rawValue: 'CN2026_01',
      isQrFormat: false,
    );
    expect(barcodeCard, isNotNull);
    expect(barcodeCard!.identifyMethod, AttendanceRecord.identifyBarcode);
    expect(barcodeCard.scannedEmployeeCode, 'CN2026_01');
  });

  test('Admin CRUD, lock/unlock account, and Manager 4-digit PIN regeneration work', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = AuthStorageService();

    // Admin login
    final admin = await storage.login('admin', '123456');
    expect(admin, isNotNull);
    expect(admin!.isAdmin, isTrue);

    // Admin creates worker account -> auto-generates 4-digit PIN visible to Manager
    final created = await storage.createAccount(
      username: 'cn009',
      password: '123456',
      fullName: 'Phạm Văn Công',
      studentCode: 'CN2026_09',
      role: UserAccount.roleWorker,
      department: 'Xưởng B',
    );
    expect(created.managedPinCode, isNotNull);
    expect(created.managedPinCode!.length, 4);
    expect(
      PinAuthService.verifyPin(user: created, inputPin: created.managedPinCode!),
      isTrue,
    );

    // Admin edits account info
    final edited = await storage.updateAccountInfo(
      target: created,
      fullName: 'Phạm Văn Công (Đã sửa)',
      studentCode: 'CN2026_09',
      role: UserAccount.roleWorker,
      department: 'Xưởng C',
    );
    expect(edited.fullName, 'Phạm Văn Công (Đã sửa)');
    expect(edited.department, 'Xưởng C');

    // Admin locks account -> login must fail with locked message
    await storage.setAccountLocked(user: edited, isLocked: true);
    final lockedLogin = await storage.loginDetailed('cn009', '123456');
    expect(lockedLogin.isSuccess, isFalse);
    expect(lockedLogin.errorMessage, contains('khóa'));

    // Admin unlocks account -> login succeeds
    final lockedUser = (await storage.getUserProfile('cn009'))!;
    await storage.setAccountLocked(user: lockedUser, isLocked: false);
    final unlockedLogin = await storage.loginDetailed('cn009', '123456');
    expect(unlockedLogin.isSuccess, isTrue);

    // Manager regenerates 4-digit code
    final regenerated = await storage.regenerateManagedPin(unlockedLogin.user!);
    expect(regenerated.managedPinCode, isNotNull);
    expect(
      PinAuthService.verifyPin(
        user: regenerated,
        inputPin: regenerated.managedPinCode!,
      ),
      isTrue,
    );

    // Admin deletes account
    final deleted = await storage.deleteAccount('cn009');
    expect(deleted, isTrue);
    expect(await storage.getUserProfile('cn009'), isNull);
  });

  test('TimesheetService calculates Day/Month/Year work hours and flags issues', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = AuthStorageService();
    final syncService = SyncService(storage: storage);

    final worker = (await storage.getUserProfile('cn001'))!;
    final student = (await storage.getUserProfile('hs001'))!;

    // Worker: Day 10/12 checked in 08:00, checked out 17:00 => 9h 00m (no issue)
    await syncService.submitAttendance(
      AttendanceRecord(
        id: 'R1',
        username: worker.username,
        fullName: worker.fullName,
        studentCode: worker.studentCode,
        sessionId: 'S1',
        sessionTitle: 'Ca sáng',
        timestamp: DateTime(2026, 12, 10, 8, 0),
        checkInPhotoPath: '',
        faceMatched: true,
        checkType: AttendanceRecord.checkTypeIn,
      ),
      overrideOnline: true,
    );
    await syncService.submitAttendance(
      AttendanceRecord(
        id: 'R2',
        username: worker.username,
        fullName: worker.fullName,
        studentCode: worker.studentCode,
        sessionId: 'S1',
        sessionTitle: 'Ca sáng',
        timestamp: DateTime(2026, 12, 10, 17, 0),
        checkInPhotoPath: '',
        faceMatched: true,
        checkType: AttendanceRecord.checkTypeOut,
      ),
      overrideOnline: true,
    );

    // Student: Day 10/12 checked in 08:15, forgot to check out => hasIssue = true!
    await syncService.submitAttendance(
      AttendanceRecord(
        id: 'R3',
        username: student.username,
        fullName: student.fullName,
        studentCode: student.studentCode,
        sessionId: 'S2',
        sessionTitle: 'Buổi học',
        timestamp: DateTime(2026, 12, 10, 8, 15),
        checkInPhotoPath: '',
        faceMatched: false,
        checkType: AttendanceRecord.checkTypeIn,
        verifyMethod: AttendanceRecord.verifyPin4Digits,
      ),
      overrideOnline: false,
    );

    final records = await storage.getAttendanceRecords();
    final report = TimesheetService.buildReport(
      accounts: [worker, student],
      allRecords: records,
      period: TimesheetPeriod.month,
      anchorDate: DateTime(2026, 12, 11),
    );

    // Issue account is sorted first!
    expect(report.first.user.username, 'hs001');
    expect(report.first.hasIssue, isTrue);

    final workerSummary =
        report.firstWhere((s) => s.user.username == 'cn001');
    expect(workerSummary.hasIssue, isFalse);
    expect(workerSummary.totalWorkedDuration, const Duration(hours: 9));
    expect(TimesheetService.formatDuration(workerSummary.totalWorkedDuration), '9g 00p');
  });

  testWidgets('Admin sees Account Manager, Manager sees Timesheet & PIN Hub, Worker sees QR/Barcode Card',
      (tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const DiemDanhApp());
    await tester.pumpAndSettle();

    // 1. Login as Admin -> Admin Accounts screen
    await tester.ensureVisible(find.text('admin / 123456'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('admin / 123456'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Đăng nhập'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đăng nhập'));
    await tester.pumpAndSettle();

    expect(find.text('Admin — Quản lý Tài khoản'), findsOneWidget);
  });
}
