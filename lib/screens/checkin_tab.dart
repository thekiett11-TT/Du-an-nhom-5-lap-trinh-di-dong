import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/attendance_record.dart';
import '../models/qr_session.dart';
import '../models/user_account.dart';
import '../services/auth_storage_service.dart';
import 'attendance_failed_screen.dart';
import 'attendance_success_screen.dart';
import 'face_verify_screen.dart';
import 'qr_scanner_screen.dart';

class CheckinTab extends StatefulWidget {
  final UserAccount user;
  final VoidCallback onGoToProfile;
  final VoidCallback onGoToQrGenerator;

  const CheckinTab({
    super.key,
    required this.user,
    required this.onGoToProfile,
    required this.onGoToQrGenerator,
  });

  @override
  State<CheckinTab> createState() => _CheckinTabState();
}

class _CheckinTabState extends State<CheckinTab> {
  final _storage = AuthStorageService();
  bool _isBusy = false;

  Future<void> _startAttendanceFlow() async {
    final hasFace = widget.user.faceImagePath != null &&
        File(widget.user.faceImagePath!).existsSync();

    if (!hasFace) {
      final goProfile = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Chưa có ảnh khuôn mặt'),
          content: const Text(
            'Bạn cần lưu ảnh khuôn mặt trong phần Hồ sơ trước khi điểm danh để hệ thống đối chiếu.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Để sau'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Đi tới Hồ sơ'),
            ),
          ],
        ),
      );
      if (goProfile == true) {
        widget.onGoToProfile();
      }
      return;
    }

    setState(() => _isBusy = true);
    try {
      // Bước 1: Quét mã QR bằng Google ML Kit Barcode Scanning
      final session = await Navigator.of(context).push<QrSession>(
        MaterialPageRoute(builder: (_) => const QrScannerScreen()),
      );
      if (session == null || !mounted) return;

      // Kiểm tra xem tài khoản đã điểm danh phiên này chưa
      final alreadyCheckedIn = await _storage.hasCheckedInSession(
        widget.user.username,
        session.sessionId,
      );
      if (!mounted) return;
      if (alreadyCheckedIn) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Tài khoản ${widget.user.username} đã điểm danh phiên "${session.title}" trước đó rồi!',
            ),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      // Chờ camera QR giải phóng hoàn toàn trước khi mở camera trước
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!mounted) return;

      // Bước 2: Xác thực khuôn mặt bằng Google ML Kit Face Detection
      final faceResult = await Navigator.of(context).push<FaceVerifyResult>(
        MaterialPageRoute(
          builder: (_) => FaceVerifyScreen(
            isRegistration: false,
            title: 'Bước 2: Xác thực khuôn mặt',
            expectedSignature: widget.user.faceSignature,
          ),
        ),
      );
      if (faceResult == null || !mounted) return;

      if (!faceResult.matched) {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => AttendanceFailedScreen(
              user: widget.user,
              session: session,
              reason: faceResult.failureReason ??
                  'Khuôn mặt không khớp với ảnh hồ sơ đã đăng ký.',
              capturedPhotoPath: faceResult.photoPath,
            ),
          ),
        );
        return;
      }

      // Bước 3: Lưu ảnh điểm danh & ghi nhận kết quả
      final savedPhotoPath = await _storage.saveCheckInPhoto(
        widget.user.username,
        File(faceResult.photoPath),
      );

      final record = AttendanceRecord(
        id: 'ATT-${DateTime.now().millisecondsSinceEpoch}',
        username: widget.user.username,
        fullName: widget.user.fullName,
        studentCode: widget.user.studentCode,
        sessionId: session.sessionId,
        sessionTitle: session.title,
        timestamp: DateTime.now(),
        checkInPhotoPath: savedPhotoPath,
        faceMatched: true,
      );

      await _storage.addAttendanceRecord(record);
      if (!mounted) return;

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AttendanceSuccessScreen(
            user: widget.user,
            record: record,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasFace = widget.user.faceImagePath != null &&
        File(widget.user.faceImagePath!).existsSync();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Điểm danh QR & Face'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            elevation: 0,
            color: colorScheme.primaryContainer.withValues(alpha: 0.45),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: colorScheme.primary,
                    backgroundImage: hasFace
                        ? FileImage(File(widget.user.faceImagePath!))
                        : null,
                    child: hasFace
                        ? null
                        : const Icon(Icons.person, color: Colors.white, size: 30),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Xin chào, ${widget.user.fullName}',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${widget.user.role} • ${widget.user.studentCode} (@${widget.user.username})',
                          style: TextStyle(
                            color: colorScheme.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(
                              hasFace
                                  ? Icons.verified_user
                                  : Icons.warning_amber_rounded,
                              size: 16,
                              color: hasFace ? Colors.green : Colors.orange,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              hasFace
                                  ? 'Đã lưu ảnh khuôn mặt'
                                  : 'Chưa lưu ảnh khuôn mặt',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: hasFace ? Colors.green : Colors.orange,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Card(
            elevation: 0,
            color: colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: colorScheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.qr_code_2_rounded,
                    size: 72,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Quy trình điểm danh 2 bước',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _stepTile(
                    '1',
                    'Quét mã QR do app tạo (Google ML Kit Barcode)',
                  ),
                  const SizedBox(height: 8),
                  _stepTile(
                    '2',
                    'Xác thực khuôn mặt (Google ML Kit Face Detection)',
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: _isBusy ? null : _startAttendanceFlow,
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('Bắt đầu Điểm danh ngay'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      textStyle: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (!hasFace)
            OutlinedButton.icon(
              onPressed: widget.onGoToProfile,
              icon: const Icon(Icons.face_retouching_natural),
              label: const Text('Đăng ký ảnh khuôn mặt ngay'),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: widget.onGoToQrGenerator,
            icon: const Icon(Icons.qr_code),
            label: const Text('Mở trang Tự tạo mã QR để test'),
          ),
        ],
      ),
    );
  }

  Widget _stepTile(String num, String text) {
    return Row(
      children: [
        CircleAvatar(
          radius: 13,
          child: Text(num, style: const TextStyle(fontSize: 12)),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
      ],
    );
  }
}
