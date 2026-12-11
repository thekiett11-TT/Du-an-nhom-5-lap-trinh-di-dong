import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/user_account.dart';
import '../services/scanner_service.dart';
import 'code128_barcode_widget.dart';

/// Thẻ định danh QR & Barcode (Code 128) hiển thị trực tiếp trong tài khoản
/// Nhân viên / Công nhân / Học sinh / Sinh viên để quét xác định thông tin trước khi xác thực.
class EmployeeIdCardWidget extends StatefulWidget {
  final UserAccount user;
  final bool initiallyShowBarcode;

  const EmployeeIdCardWidget({
    super.key,
    required this.user,
    this.initiallyShowBarcode = false,
  });

  @override
  State<EmployeeIdCardWidget> createState() => _EmployeeIdCardWidgetState();
}

class _EmployeeIdCardWidgetState extends State<EmployeeIdCardWidget> {
  late bool _showBarcode;

  @override
  void initState() {
    super.initState();
    _showBarcode = widget.initiallyShowBarcode;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final qrPayload = ScannerService.buildEmployeeCardPayload(
      widget.user.studentCode,
    );

    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.badge_rounded, color: colorScheme.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Thẻ định danh QR & Barcode cá nhân',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
                Chip(
                  label: Text(
                    widget.user.role,
                    style: const TextStyle(fontSize: 11),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Đưa mã QR hoặc Barcode bên dưới cho máy chấm công quét để nhận diện thông tin tài khoản, sau đó xác thực khuôn mặt hoặc mã 4 số (nhận từ Quản lý).',
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment<bool>(
                  value: false,
                  icon: Icon(Icons.qr_code_2),
                  label: Text('Mã QR'),
                ),
                ButtonSegment<bool>(
                  value: true,
                  icon: Icon(Icons.view_week_rounded),
                  label: Text('Barcode 1D'),
                ),
              ],
              selected: {_showBarcode},
              onSelectionChanged: (sel) {
                setState(() => _showBarcode = sel.first);
              },
            ),
            const SizedBox(height: 14),
            if (!_showBarcode)
              Center(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: Column(
                    children: [
                      QrImageView(
                        data: qrPayload,
                        size: 176,
                        backgroundColor: Colors.white,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.user.studentCode,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              Code128BarcodeWidget(
                data: widget.user.studentCode,
                height: 82,
              ),
            const SizedBox(height: 10),
            Text(
              '${widget.user.fullName} • ${widget.user.department}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}
