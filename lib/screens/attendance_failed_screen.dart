import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/qr_session.dart';
import '../models/user_account.dart';

class AttendanceFailedScreen extends StatelessWidget {
  final UserAccount user;
  final QrSession session;
  final String reason;
  final String? capturedPhotoPath;
  final VoidCallback? onSwitchToPin;

  const AttendanceFailedScreen({
    super.key,
    required this.user,
    required this.session,
    required this.reason,
    this.capturedPhotoPath,
    this.onSwitchToPin,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasCaptured =
        capturedPhotoPath != null && File(capturedPhotoPath!).existsSync();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kết quả điểm danh'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Icon(
            Icons.cancel_rounded,
            size: 88,
            color: Colors.red,
          ),
          const SizedBox(height: 14),
          Text(
            'XÁC THỰC KHUÔN MẶT THẤT BẠI!',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Colors.red.shade700,
                ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.red.shade200),
            ),
            child: Text(
              reason,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.red.shade900,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Card(
            elevation: 0,
            color: colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: colorScheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _infoRow('Tài khoản', '${user.fullName} (${user.username})'),
                  const Divider(),
                  _infoRow('Buổi điểm danh', session.title),
                  const Divider(),
                  _infoRow('Mã phiên QR', session.sessionId),
                  const Divider(),
                  _infoRow('Trạng thái', 'Chưa ghi nhận điểm danh'),
                ],
              ),
            ),
          ),
          if (hasCaptured) ...[
            const SizedBox(height: 18),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.file(
                File(capturedPhotoPath!),
                height: 180,
                fit: BoxFit.cover,
              ),
            ),
          ],
          const SizedBox(height: 24),
          if (onSwitchToPin != null) ...[
            FilledButton.icon(
              onPressed: onSwitchToPin,
              icon: const Icon(Icons.dialpad_rounded),
              label: const Text('Chuyển sang xác thực Mã PIN 4 số'),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.amber.shade800,
                padding: const EdgeInsets.symmetric(vertical: 15),
              ),
            ),
            const SizedBox(height: 10),
          ],
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.home_outlined),
            label: const Text('Quay về trang chủ'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(color: Colors.black54),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
