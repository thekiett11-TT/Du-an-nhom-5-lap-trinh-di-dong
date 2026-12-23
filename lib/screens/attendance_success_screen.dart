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
    final isCheckOut = record.checkOutTime != null;
    final photoPath = record.checkInPhotoPath.isNotEmpty
        ? record.checkInPhotoPath
        : (user.faceImagePath ?? '');
    final hasPhoto = photoPath.isNotEmpty && File(photoPath).existsSync();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kết quả điểm danh'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: Stack(
              alignment: Alignment.bottomRight,
              children: [
                CircleAvatar(
                  radius: 52,
                  backgroundColor: Colors.green.withValues(alpha: 0.14),
                  backgroundImage:
                      hasPhoto ? FileImage(File(photoPath)) : null,
                  child: !hasPhoto
                      ? const Icon(
                          Icons.check_circle_rounded,
                          size: 64,
                          color: Colors.green,
                        )
                      : null,
                ),
                const CircleAvatar(
                  radius: 18,
                  backgroundColor: Colors.green,
                  child: Icon(Icons.check, color: Colors.white, size: 22),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            isCheckOut
                ? 'ĐÃ ĐIỂM DANH • RA CA THÀNH CÔNG!'
                : 'ĐÃ ĐIỂM DANH • VÀO CA THÀNH CÔNG!',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Colors.green.shade700,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            '${record.fullName} — Mã NV/SV: ${record.studentCode}',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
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
                  _infoRow(
                    'Trạng thái',
                    isCheckOut ? 'Đã điểm danh (Ra ca)' : 'Đã điểm danh (Vào ca)',
                    valueColor: Colors.green.shade700,
                  ),
                  const Divider(),
                  _infoRow('Họ và tên', record.fullName),
                  const Divider(),
                  _infoRow('MSNV / MSSV', record.studentCode),
                  const Divider(),
                  _infoRow('Vai trò', user.role),
                  const Divider(),
                  _infoRow('Xác thực', record.methodDisplayLabel),
                  const Divider(),
                  _infoRow('Giờ vào ca', timeStr),
                  const Divider(),
                  _infoRow(
                    'Vị trí vào ca (GPS)',
                    record.checkInLocationLabel ?? 'Chưa lấy được vị trí GPS',
                  ),
                  if (record.checkOutTime != null) ...[
                    const Divider(),
                    _infoRow(
                      'Giờ ra ca',
                      DateFormat('HH:mm:ss - dd/MM/yyyy')
                          .format(record.checkOutTime!),
                    ),
                    const Divider(),
                    _infoRow(
                      'Vị trí ra ca (GPS)',
                      record.checkOutLocationLabel ??
                          'Chưa lấy được vị trí GPS',
                    ),
                    const Divider(),
                    _infoRow(
                      'Tổng giờ làm',
                      '${record.workedHours.toStringAsFixed(2)} giờ',
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 22),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.face_retouching_natural_rounded),
            label: const Text('Chấm công người tiếp theo'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pop(false),
            icon: const Icon(Icons.home_outlined),
            label: const Text('Quay về màn hình chính'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
