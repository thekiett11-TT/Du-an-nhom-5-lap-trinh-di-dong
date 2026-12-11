import 'dart:io';

import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/user_account.dart';
import '../services/auth_storage_service.dart';
import '../services/face_recognition_service.dart';
import '../services/pin_auth_service.dart';
import '../services/scanner_service.dart';
import 'face_verify_screen.dart';

class ProfileScreen extends StatefulWidget {
  final UserAccount user;
  final ValueChanged<UserAccount> onUserUpdated;
  final VoidCallback onLogout;

  const ProfileScreen({
    super.key,
    required this.user,
    required this.onUserUpdated,
    required this.onLogout,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _storage = AuthStorageService();
  final _picker = ImagePicker();
  bool _isProcessing = false;

  Future<void> _captureFaceWithCamera() async {
    final result = await Navigator.of(context).push<FaceVerifyResult>(
      MaterialPageRoute(
        builder: (_) => const FaceVerifyScreen(
          isRegistration: true,
          title: 'Đăng ký ảnh khuôn mặt',
        ),
      ),
    );

    if (result == null || !mounted) return;

    setState(() => _isProcessing = true);
    try {
      final updated = await _storage.saveUserFacePhoto(
        user: widget.user,
        sourceFile: File(result.photoPath),
        faceSignature: result.faceSignature,
      );
      if (!mounted) return;
      widget.onUserUpdated(updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã lưu vector khuôn mặt MobileFaceNet thành công!'),
          backgroundColor: Colors.green,
        ),
      );
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _pickFaceFromGallery() async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;

    setState(() => _isProcessing = true);
    final detector = FaceDetector(
      options: FaceDetectorOptions(
        enableLandmarks: true,
        enableClassification: true,
        performanceMode: FaceDetectorMode.accurate,
      ),
    );

    try {
      final inputImage = InputImage.fromFilePath(picked.path);
      final faces = await detector.processImage(inputImage);

      if (!mounted) return;

      if (faces.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không phát hiện khuôn mặt trong ảnh đã chọn!'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      if (faces.length > 1) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Ảnh có nhiều hơn 1 khuôn mặt, vui lòng chọn ảnh chân dung 1 người.',
            ),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      final sig = await FaceRecognitionService.instance.extractEmbedding(
        File(picked.path),
        faces.first,
      );
      final updated = await _storage.saveUserFacePhoto(
        user: widget.user,
        sourceFile: File(picked.path),
        faceSignature: sig,
      );

      if (!mounted) return;
      widget.onUserUpdated(updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã lưu ảnh khuôn mặt từ thư viện!'),
          backgroundColor: Colors.green,
        ),
      );
    } finally {
      await detector.close();
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _showChangePinDialog() async {
    final newPinCtrl = TextEditingController();
    final confirmPinCtrl = TextEditingController();
    String? errorMsg;

    final updatedUser = await showDialog<UserAccount>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Cài đặt / Đổi mã PIN 4 số'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Mã PIN được mã hóa SHA-256 và dùng khi xác thực dự phòng hoặc chế độ bảo mật kép.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: newPinCtrl,
                keyboardType: TextInputType.number,
                maxLength: 4,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Mã PIN mới (4 chữ số)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: confirmPinCtrl,
                keyboardType: TextInputType.number,
                maxLength: 4,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Nhập lại mã PIN mới',
                  border: OutlineInputBorder(),
                ),
              ),
              if (errorMsg != null)
                Text(
                  errorMsg!,
                  style: TextStyle(
                    color: Theme.of(ctx).colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () async {
                final pin = newPinCtrl.text.trim();
                final confirm = confirmPinCtrl.text.trim();
                if (!PinAuthService.isValidPinFormat(pin)) {
                  setDialogState(() {
                    errorMsg = 'Mã PIN phải gồm đúng 4 chữ số (0-9).';
                  });
                  return;
                }
                if (pin != confirm) {
                  setDialogState(() {
                    errorMsg = 'Mã PIN nhập lại không khớp!';
                  });
                  return;
                }
                final saved = await _storage.updateUserPin(
                  user: widget.user,
                  newPin: pin,
                );
                if (ctx.mounted) Navigator.pop(ctx, saved);
              },
              child: const Text('Lưu mã PIN'),
            ),
          ],
        ),
      ),
    );

    newPinCtrl.dispose();
    confirmPinCtrl.dispose();

    if (updatedUser != null && mounted) {
      widget.onUserUpdated(updatedUser);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã cập nhật mã PIN 4 số (SHA-256) thành công!'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  void _showMyEmployeeQr() {
    final payload = ScannerService.buildEmployeeCardPayload(
      widget.user.studentCode,
    );
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mã QR Thẻ Định Danh Cá Nhân'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QrImageView(
              data: payload,
              size: 220,
              backgroundColor: Colors.white,
            ),
            const SizedBox(height: 10),
            Text(
              '${widget.user.fullName} (${widget.user.studentCode})',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Mã thẻ: $payload',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng'),
          ),
        ],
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
        title: const Text('Hồ sơ & Bảo mật'),
        actions: [
          IconButton(
            tooltip: 'Mã QR thẻ cá nhân',
            icon: const Icon(Icons.qr_code_2),
            onPressed: _showMyEmployeeQr,
          ),
          IconButton(
            tooltip: 'Đăng xuất',
            icon: const Icon(Icons.logout),
            onPressed: widget.onLogout,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: Stack(
              alignment: Alignment.bottomRight,
              children: [
                CircleAvatar(
                  radius: 64,
                  backgroundColor: colorScheme.primaryContainer,
                  backgroundImage: hasFace
                      ? FileImage(File(widget.user.faceImagePath!))
                      : null,
                  child: hasFace
                      ? null
                      : Icon(
                          widget.user.isManager
                              ? Icons.admin_panel_settings
                              : Icons.person,
                          size: 64,
                          color: colorScheme.onPrimaryContainer,
                        ),
                ),
                CircleAvatar(
                  radius: 19,
                  backgroundColor: hasFace ? Colors.green : Colors.orange,
                  child: Icon(
                    hasFace ? Icons.verified : Icons.camera_alt,
                    color: Colors.white,
                    size: 19,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            widget.user.fullName,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            '${widget.user.role} • ${widget.user.studentCode} • ${widget.user.department}',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: hasFace
                  ? Colors.green.withValues(alpha: 0.1)
                  : Colors.orange.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: hasFace ? Colors.green : Colors.orange,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  hasFace ? Icons.check_circle : Icons.info_outline,
                  color: hasFace ? Colors.green : Colors.orange,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    hasFace
                        ? 'Đã đăng ký vector khuôn mặt AI. Tầng 2 sẽ ưu tiên xác thực khuôn mặt và dự phòng bằng PIN 4 số.'
                        : 'Chưa đăng ký ảnh khuôn mặt. Khi điểm danh, Tầng 2 sẽ tự động chuyển sang nhập Mã PIN 4 số.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _isProcessing ? null : _captureFaceWithCamera,
            icon: _isProcessing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.face_retouching_natural),
            label: Text(
              hasFace
                  ? 'Chụp lại ảnh khuôn mặt (MobileFaceNet)'
                  : 'Đăng ký ảnh khuôn mặt (MobileFaceNet)',
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _isProcessing ? null : _pickFaceFromGallery,
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('Chọn ảnh khuôn mặt từ thư viện'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _showChangePinDialog,
                  icon: const Icon(Icons.pin_outlined),
                  label: const Text('Đổi mã PIN 4 số'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _showMyEmployeeQr,
                  icon: const Icon(Icons.qr_code_2),
                  label: const Text('QR Thẻ cá nhân'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Card(
            elevation: 0,
            color: colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: colorScheme.outlineVariant),
            ),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.badge_outlined),
                  title: const Text('Tài khoản'),
                  subtitle: Text(widget.user.username),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.numbers),
                  title: const Text('Mã nhân sự / sinh viên'),
                  subtitle: Text(widget.user.studentCode),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.security_outlined),
                  title: const Text('Bảo mật kép (Face + PIN)'),
                  subtitle: Text(
                    widget.user.requireDualFactor
                        ? 'Đang BẬT (yêu cầu cả 2 bước)'
                        : 'Tiêu chuẩn (Face AI ưu tiên, PIN dự phòng)',
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Trạng thái mã PIN 4 số'),
                  subtitle: Text(
                    widget.user.hasPin
                        ? 'Đã mã hóa SHA-256 an toàn'
                        : 'Chưa thiết lập',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextButton.icon(
            onPressed: widget.onLogout,
            icon: Icon(Icons.logout, color: colorScheme.error),
            label: Text(
              'Đăng xuất tài khoản',
              style: TextStyle(color: colorScheme.error),
            ),
          ),
        ],
      ),
    );
  }
}
