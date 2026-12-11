import 'dart:convert';
import 'dart:io';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/attendance_record.dart';
import '../models/user_account.dart';

class AttendanceSuccessScreen extends StatelessWidget {
  final UserAccount user;
  final AttendanceRecord record;

  const AttendanceSuccessScreen({
    super.key,
    required this.user,
    required this.record,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final timeStr = DateFormat('HH:mm:ss - dd/MM/yyyy').format(record.timestamp);
    final hasRegisteredPhoto = user.faceImagePath != null &&
        File(user.faceImagePath!).existsSync();
    final hasCheckInPhoto = record.checkInPhotoPath.isNotEmpty &&
        File(record.checkInPhotoPath).existsSync();
    final prettyJson = const JsonEncoder.withIndent('  ').convert(
      record.toApiJson(),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kết quả chấm công (Tầng 3)'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Icon(
            record.isPendingSync
                ? Icons.cloud_done_outlined
                : Icons.check_circle_rounded,
            size: 84,
            color: record.isPendingSync ? Colors.orange : Colors.green,
          ),
          const SizedBox(height: 12),
          Text(
            record.isPendingSync
                ? 'ĐÃ LƯU CỤC BỘ (${record.checkTypeLabel.toUpperCase()})!'
                : 'CHẤM CÔNG ${record.checkTypeLabel.toUpperCase()} THÀNH CÔNG!',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: record.isPendingSync
                      ? Colors.orange.shade800
                      : Colors.green.shade700,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            record.isPendingSync
                ? 'Thiết bị đang ngoại tuyến. Bản ghi đã lưu ở hàng đợi pending và sẽ tự đồng bộ khi có mạng.'
                : 'Tài khoản ${record.fullName} (${record.studentCode}) đã hoàn tất xác thực ${record.checkTypeLabel}.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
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
                  _infoRow('Họ và tên', record.fullName),
                  const Divider(),
                  _infoRow('Mã thẻ', record.studentCode),
                  const Divider(),
                  _infoRow('Loại chấm công', record.checkTypeLabel),
                  const Divider(),
                  _infoRow('Buổi / Ca', record.sessionTitle),
                  const Divider(),
                  _infoRow('Tầng 1 (Định danh)', record.identifyMethodLabel),
                  const Divider(),
                  _infoRow('Tầng 2 (Xác thực)', record.verifyMethodLabel),
                  const Divider(),
                  _infoRow(
                    'Độ tin cậy',
                    '${(record.confidenceScore * 100).toStringAsFixed(1)}%',
                  ),
                  const Divider(),
                  _infoRow(
                    'Vị trí / Wi-Fi VP',
                    record.locationValid ? 'Hợp lệ' : 'Ngoài văn phòng',
                  ),
                  const Divider(),
                  _infoRow(
                    'Tầng 3 (Đồng bộ)',
                    record.isPendingSync
                        ? 'pending (Lưu tạm Offline)'
                        : 'synced (Đã đồng bộ)',
                  ),
                  const Divider(),
                  _infoRow('Thời gian', timeStr),
                ],
              ),
            ),
          ),
          if (hasRegisteredPhoto || hasCheckInPhoto) ...[
            const SizedBox(height: 18),
            Row(
              children: [
                if (hasRegisteredPhoto)
                  Expanded(
                    child: _photoBox(
                      context,
                      'Ảnh hồ sơ đã lưu',
                      user.faceImagePath!,
                    ),
                  ),
                if (hasRegisteredPhoto && hasCheckInPhoto)
                  const SizedBox(width: 12),
                if (hasCheckInPhoto)
                  Expanded(
                    child: _photoBox(
                      context,
                      'Ảnh lúc chấm công',
                      record.checkInPhotoPath,
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 18),
          ExpansionTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: colorScheme.outlineVariant),
            ),
            collapsedShape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: colorScheme.outlineVariant),
            ),
            leading: const Icon(Icons.data_object),
            title: const Text(
              'Gói JSON Context Binding (Điểm nối 3)',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
            children: [
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade900,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SelectableText(
                  prettyJson,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    color: Colors.greenAccent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.home),
            label: const Text('Quay về màn hình chính'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _photoBox(BuildContext context, String label, String path) {
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.file(
            File(path),
            height: 150,
            width: double.infinity,
            fit: BoxFit.cover,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
