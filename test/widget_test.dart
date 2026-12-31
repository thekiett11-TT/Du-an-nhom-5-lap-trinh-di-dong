import 'package:demo_app_diem_danh/main.dart';
import 'package:demo_app_diem_danh/models/user_account.dart';
import 'package:demo_app_diem_danh/services/face_recognition_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('UserAccount returns tiered default hourly rates by role', () {
    expect(UserAccount.defaultHourlyRateForRole('Công nhân / Sinh viên'), 50000);
    expect(UserAccount.defaultHourlyRateForRole('Quản lý'), 80000);
    expect(UserAccount.defaultHourlyRateForRole('Admin'), 100000);
  });

  test('FaceRecognitionService 1:N matches enrolled user and rejects stranger', () {
    final vecA = List<double>.generate(192, (i) => i == 0 ? 1.0 : 0.0);
    final vecB = List<double>.generate(192, (i) => i == 1 ? 1.0 : 0.0);
    final stranger = List<double>.generate(192, (i) => i == 2 ? 1.0 : 0.0);

    final users = [
      UserAccount(
        username: 'sv001',
        password: '123',
        fullName: 'Nguyễn Văn An',
        studentCode: 'NV001',
        role: 'Công nhân / Sinh viên',
        faceEmbeddings: [vecA],
      ),
      UserAccount(
        username: 'sv002',
        password: '123',
        fullName: 'Trần Thị Bình',
        studentCode: 'NV002',
        role: 'Công nhân / Sinh viên',
        faceEmbeddings: [vecB],
      ),
    ];

    final matchA = FaceRecognitionService.instance.findBestMatch(vecA, users);
    expect(matchA.isMatched, isTrue);
    expect(matchA.matchedUser!.studentCode, 'NV001');

    final matchB = FaceRecognitionService.instance.findBestMatch(vecB, users);
    expect(matchB.isMatched, isTrue);
    expect(matchB.matchedUser!.studentCode, 'NV002');

    final noMatch =
        FaceRecognitionService.instance.findBestMatch(stranger, users);
    expect(noMatch.isMatched, isFalse);
    expect(noMatch.matchedUser, isNull);
  });

  testWidgets('App shows Face ID Kiosk login screen with demo accounts',
      (tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const DiemDanhApp());
    await tester.pumpAndSettle();

    expect(find.text('Máy Chấm Công Face ID'), findsOneWidget);
    expect(find.text('Đăng nhập'), findsOneWidget);
    expect(find.text('admin / 123456'), findsOneWidget);
  });

  testWidgets('Server config dialog closes cleanly without framework assertion',
      (tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const DiemDanhApp());
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Backend:'));
    await tester.pumpAndSettle();

    final dialogField = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.tap(dialogField);
    await tester.enterText(dialogField, 'http://192.168.10.114:5000');
    await tester.pump();

    await tester.tap(find.text('Lưu & kiểm tra'));
    await tester.pumpAndSettle();

    expect(find.textContaining('192.168.10.114'), findsOneWidget);
  });
}
