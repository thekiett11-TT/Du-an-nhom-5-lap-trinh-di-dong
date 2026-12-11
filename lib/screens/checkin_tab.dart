import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/user_account.dart';
import '../services/sync_service.dart';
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
        title: const Text('Điểm danh Đa lớp'),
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
                    backgroundColor: widget.user.isSuperManager
                        ? Colors.deepPurple
                        : colorScheme.primary,
                    backgroundImage: hasFace
                        ? FileImage(File(widget.user.faceImagePath!))
                        : null,
                    child: hasFace
                        ? null
                        : Icon(
                            widget.user.isManager
                                ? Icons.admin_panel_settings
                                : Icons.person,
                            color: Colors.white,
                            size: 30,
                          ),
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
                        Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  hasFace
                                      ? Icons.verified_user
                                      : Icons.face_retouching_off,
                                  size: 15,
                                  color: hasFace ? Colors.green : Colors.orange,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  hasFace
                                      ? 'Face AI sẵn sàng'
                                      : 'Chưa có Face (dùng PIN)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color:
                                        hasFace ? Colors.green : Colors.orange,
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.pin_outlined,
                                  size: 15,
                                  color: Colors.indigo,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  widget.user.hasPin
                                      ? 'PIN SHA-256 sẵn sàng'
                                      : 'Chưa cài PIN',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.indigo,
                                  ),
                                ),
                              ],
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
            const SizedBox(height: 12),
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
          const SizedBox(height: 20),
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
                    Icons.layers_rounded,
                    size: 64,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Xác thực Đa lớp Liên kết (3 Tầng)',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _stepTile(
                    '1',
                    'Tầng 1 — Định danh & Bối cảnh: Kiểm tra GPS/Wi-Fi + Quét QR/Barcode',
                  ),
                  const SizedBox(height: 8),
                  _stepTile(
                    '2',
                    'Tầng 2 — Xác thực động: Ưu tiên Khuôn mặt AI, tự chuyển PIN 4 số khi lỗi/tối hoặc Bảo mật kép',
                  ),
                  const SizedBox(height: 8),
                  _stepTile(
                    '3',
                    'Tầng 3 — Đồng bộ Offline-First: Lưu cục bộ khi mất mạng & tự đẩy lên server',
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: _openUnifiedPipeline,
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('Mở Màn hình Điểm danh 3 Tầng'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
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
          const SizedBox(height: 14),
          if (widget.onGoToManager != null) ...[
            FilledButton.tonalIcon(
              onPressed: widget.onGoToManager,
              icon: const Icon(Icons.admin_panel_settings),
              label: const Text('Mở Bảng điều khiển Quản lý & Thống kê'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (!hasFace)
            OutlinedButton.icon(
              onPressed: widget.onGoToProfile,
              icon: const Icon(Icons.face_retouching_natural),
              label: const Text('Đăng ký ảnh khuôn mặt để bật Face AI'),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: widget.onGoToQrGenerator,
            icon: const Icon(Icons.qr_code),
            label: const Text('Tạo mã QR phiên hoặc Thẻ NV để quét'),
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
          radius: 12,
          child: Text(num, style: const TextStyle(fontSize: 12)),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
      ],
    );
  }
}
