import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/user_account.dart';
import '../services/sync_service.dart';
import '../widgets/employee_id_card_widget.dart';
import 'unified_attendance_screen.dart';

class CheckinTab extends StatefulWidget {
  final UserAccount user;
  final VoidCallback onGoToProfile;
  final VoidCallback onGoToQrGenerator;
  final VoidCallback? onGoToManager;

  const CheckinTab({
    super.key,
    required this.user,
    required this.onGoToProfile,
    required this.onGoToQrGenerator,
    this.onGoToManager,
  });

  @override
  State<CheckinTab> createState() => _CheckinTabState();
}

class _CheckinTabState extends State<CheckinTab> {
  final _syncService = SyncService();
  int _pendingSyncCount = 0;

  @override
  void initState() {
    super.initState();
    _refreshPendingCount();
  }

  Future<void> _refreshPendingCount() async {
    final count = await _syncService.getPendingCount();
    if (!mounted) return;
    setState(() => _pendingSyncCount = count);
  }

  Future<void> _openUnifiedPipeline() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => UnifiedAttendanceScreen(
          currentUser: widget.user,
          onGoToProfile: widget.onGoToProfile,
        ),
      ),
    );
    await _refreshPendingCount();
  }

  Future<void> _syncPendingNow() async {
    final result = await _syncService.syncPendingRecords();
    await _refreshPendingCount();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.message),
        backgroundColor: result.isOnline ? Colors.green : Colors.orange,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasFace = widget.user.faceImagePath != null &&
        File(widget.user.faceImagePath!).existsSync();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Điểm danh & Thẻ cá nhân'),
        actions: [
          if (_pendingSyncCount > 0)
            TextButton.icon(
              onPressed: _syncPendingNow,
              icon: const Icon(Icons.cloud_upload_outlined),
              label: Text('Đồng bộ ($_pendingSyncCount)'),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            elevation: 0,
            color: colorScheme.primaryContainer.withValues(alpha: 0.45),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: widget.user.isAdmin
                        ? Colors.deepPurple
                        : colorScheme.primary,
                    backgroundImage: hasFace
                        ? FileImage(File(widget.user.faceImagePath!))
                        : null,
                    child: hasFace
                        ? null
                        : Icon(
                            widget.user.isAdmin
                                ? Icons.shield
                                : (widget.user.isManager
                                    ? Icons.manage_accounts
                                    : Icons.person),
                            color: Colors.white,
                            size: 28,
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Xin chào, ${widget.user.fullName}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${widget.user.role} • ${widget.user.studentCode} • ${widget.user.department}',
                          style: TextStyle(
                            color: colorScheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            Icon(
                              hasFace
                                  ? Icons.verified_user
                                  : Icons.face_retouching_off,
                              size: 15,
                              color: hasFace ? Colors.green : Colors.orange,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                hasFace
                                    ? 'Face AI sẵn sàng (dự phòng mã 4 số từ Quản lý)'
                                    : 'Chưa có Face AI — liên hệ Quản lý lấy mã 4 số',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: hasFace ? Colors.green : Colors.orange,
                                ),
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
          if (_pendingSyncCount > 0) ...[
            const SizedBox(height: 10),
            Card(
              elevation: 0,
              color: Colors.orange.withValues(alpha: 0.14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: Colors.orange),
              ),
              child: ListTile(
                leading: const Icon(Icons.cloud_off, color: Colors.deepOrange),
                title: Text(
                  '$_pendingSyncCount bản ghi đang chờ đồng bộ Offline',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                trailing: TextButton(
                  onPressed: _syncPendingNow,
                  child: const Text('Đồng bộ'),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          // Hiển thị ngay Thẻ QR & Barcode cá nhân cho Nhân viên / Công nhân / Học sinh / Sinh viên
          EmployeeIdCardWidget(user: widget.user),
          const SizedBox(height: 14),
          Card(
            elevation: 0,
            color: colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: colorScheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Chấm công Vào / Ra (Xác thực Đa lớp)',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _stepTile(
                    '1',
                    'Quét mã QR / Barcode thẻ để hiển thị thông tin tài khoản',
                  ),
                  const SizedBox(height: 6),
                  _stepTile(
                    '2',
                    'Xác thực Khuôn mặt AI hoặc nhập mã 4 số nhận từ Quản lý',
                  ),
                  const SizedBox(height: 6),
                  _stepTile(
                    '3',
                    'Ghi nhận giờ Vào / Ra ca & đồng bộ lên bảng công Quản lý',
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _openUnifiedPipeline,
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('Bắt đầu Quét & Chấm công ngay'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (!hasFace)
            OutlinedButton.icon(
              onPressed: widget.onGoToProfile,
              icon: const Icon(Icons.face_retouching_natural),
              label: const Text('Đăng ký ảnh khuôn mặt trong Hồ sơ'),
            ),
        ],
      ),
    );
  }

  Widget _stepTile(String num, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 11,
          child: Text(num, style: const TextStyle(fontSize: 11)),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
      ],
    );
  }
}
