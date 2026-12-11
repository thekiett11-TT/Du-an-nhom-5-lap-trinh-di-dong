import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/qr_session.dart';
import '../models/user_account.dart';
import '../services/scanner_service.dart';

class QrGeneratorScreen extends StatefulWidget {
  final UserAccount currentUser;

  const QrGeneratorScreen({super.key, required this.currentUser});

  @override
  State<QrGeneratorScreen> createState() => _QrGeneratorScreenState();
}

class _QrGeneratorScreenState extends State<QrGeneratorScreen> {
  final _titleController = TextEditingController(
    text: 'Điểm danh chấm công hôm nay',
  );
  int _validMinutes = 60;
  bool _isEmployeeCardMode = false;
  late QrSession _currentSession;

  @override
  void initState() {
    super.initState();
    _generateNewQr();
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  void _generateNewQr() {
    final now = DateTime.now();
    final title = _titleController.text.trim().isEmpty
        ? 'Buổi điểm danh ${DateFormat('dd/MM HH:mm').format(now)}'
        : _titleController.text.trim();

    setState(() {
      _currentSession = QrSession(
        sessionId: 'SES-${now.millisecondsSinceEpoch.toString().substring(6)}',
        title: title,
        createdBy: widget.currentUser.username,
        createdAt: now,
        expiresAt: now.add(Duration(minutes: _validMinutes)),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final payload = _isEmployeeCardMode
        ? ScannerService.buildEmployeeCardPayload(widget.currentUser.studentCode)
        : _currentSession.toQrPayload();
    final timeFormat = DateFormat('HH:mm dd/MM/yyyy');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tạo mã QR Điểm danh'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment<bool>(
                value: false,
                icon: Icon(Icons.event_available),
                label: Text('QR Phiên điểm danh'),
              ),
              ButtonSegment<bool>(
                value: true,
                icon: Icon(Icons.badge_outlined),
                label: Text('QR Thẻ NV / SV'),
              ),
            ],
            selected: {_isEmployeeCardMode},
            onSelectionChanged: (s) {
              setState(() => _isEmployeeCardMode = s.first);
            },
          ),
          const SizedBox(height: 14),
          if (!_isEmployeeCardMode) ...[
            Text(
              'Dùng cho Quản lý/Giảng viên phát mã phiên điểm danh. Có thể quét trực tiếp từ máy khác hoặc lưu ảnh quét từ thư viện.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Tên buổi / ca điểm danh',
                prefixIcon: Icon(Icons.class_outlined),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Hiệu lực: '),
                ChoiceChip(
                  label: const Text('15 phút'),
                  selected: _validMinutes == 15,
                  onSelected: (_) {
                    setState(() => _validMinutes = 15);
                    _generateNewQr();
                  },
                ),
                ChoiceChip(
                  label: const Text('60 phút'),
                  selected: _validMinutes == 60,
                  onSelected: (_) {
                    setState(() => _validMinutes = 60);
                    _generateNewQr();
                  },
                ),
                ChoiceChip(
                  label: const Text('24 giờ'),
                  selected: _validMinutes == 1440,
                  onSelected: (_) {
                    setState(() => _validMinutes = 1440);
                    _generateNewQr();
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _generateNewQr,
              icon: const Icon(Icons.refresh),
              label: const Text('Tạo mã QR phiên mới'),
            ),
          ] else ...[
            Text(
              'Mã QR thẻ định danh cá nhân (Điểm nối 1). Khi máy chấm công quét mã này, hệ thống sẽ tự tra cứu Local Cache để mở Face AI hoặc PIN 4 số.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
          const SizedBox(height: 20),
          Card(
            elevation: 2,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Text(
                    _isEmployeeCardMode
                        ? widget.currentUser.fullName
                        : _currentSession.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _isEmployeeCardMode
                        ? 'Mã thẻ: ${widget.currentUser.studentCode} • ${widget.currentUser.role}'
                        : 'Mã phiên: ${_currentSession.sessionId}',
                    style: const TextStyle(
                      color: Colors.black54,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 16),
                  QrImageView(
                    data: payload,
                    version: QrVersions.auto,
                    size: 240,
                    backgroundColor: Colors.white,
                    errorCorrectionLevel: QrErrorCorrectLevel.M,
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _isEmployeeCardMode
                          ? 'Payload: $payload'
                          : 'Hết hạn: ${timeFormat.format(_currentSession.expiresAt)}',
                      style: const TextStyle(
                        color: Colors.green,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
